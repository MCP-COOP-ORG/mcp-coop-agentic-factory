//
//  WorkspaceSafeFileWalker.swift
//  MCP Coop: Agentic Factory
//  Core/Sandbox/Boundary
//  Унифицированный безопасный обходчик файлов и каталогов рабочей области: защита от симлинков (CVE-2026-48124), секретов ProtectedPathPolicy, системных директорий и .gitignore (100% DRY / Clean Architecture / Sendable / Zero Magic)
//

import Foundation

// MARK: - Модель проиндексированного элемента рабочей области (Zero Magic / Sendable)

/// Иммутабельное описание безопасного файла или каталога, обнаруженного внутри рабочей области.
nonisolated public struct WorkspaceIndexedEntry: Identifiable, Sendable, Equatable, Hashable {
    public var id: String { relativePath }
    /// Канонический URL элемента на диске.
    public let url: URL
    /// Относительный путь от корня рабочей области (без ведущего слэша).
    public let relativePath: String
    /// Является ли элемент каталогом.
    public let isDirectory: Bool
    /// Размер файла в байтах (`0` для каталогов).
    public let byteCount: Int

    public init(
        url: URL,
        relativePath: String,
        isDirectory: Bool,
        byteCount: Int = 0
    ) {
        self.url = url
        self.relativePath = relativePath
        self.isDirectory = isDirectory
        self.byteCount = max(0, byteCount)
    }
}

// MARK: - Унифицированный безопасный обходчик рабочей области (Single Source of Truth / 100% DRY)

/// Потокобезопасный компонент сбора файлов и каталогов рабочей области с принудительной Zero-Trust валидацией (`AC-7`).
/// Используется в `SearchCodebaseToolExecutor`, `AtMentionCatalogService` и генераторах паспортов `[DIR]`.
nonisolated public enum WorkspaceSafeFileWalker: Sendable {
    private enum Constants {
        static let gitignoreFileName = ".gitignore"
        static let commentPrefix = "#"
        static let slashCharacter: Character = "/"
    }

    /// Проверяет, является ли конкретный путь безопасным для чтения внутри рабочей области.
    public static func isSafeWorkspacePath(
        url: URL,
        workspaceRootPath: String,
        relativePath: String
    ) -> Bool {
        // 1. Проверка нахождения строго внутри границ рабочей области
        let canonicalURL = url.resolvingSymlinksInPath().standardizedFileURL
        guard SandboxTokens.isSubpath(canonicalURL.path, withinRoot: workspaceRootPath) else {
            return false
        }

        // 2. Отклонение символических ссылок
        if let values = try? url.resourceValues(forKeys: [.isSymbolicLinkKey]), values.isSymbolicLink == true {
            return false
        }

        // 3. Отклонение секретов и защищённых путей (Trust Handoff Protection)
        if ProtectedPathPolicy.isSecretOrProtectedAttachment(url: canonicalURL, relativePath: relativePath) {
            return false
        }

        return true
    }

    /// Считывает безопасные плоские файлы рабочей области с опциональной фильтрацией по подкаталогу и паттерну (100% DRY для `search_codebase`).
    public static func walkFiles(
        in authority: WorkspaceAuthority,
        subpath: String? = nil,
        filePattern: String? = nil,
        maxFiles: Int? = nil
    ) -> [WorkspaceIndexedEntry] {
        let entries = walk(
            in: authority,
            subpath: subpath,
            includeFiles: true,
            includeDirectories: false,
            filePattern: filePattern,
            maxEntries: maxFiles
        )
        return entries
    }

    /// Считывает безопасные файлы и папки рабочей области для формирования каталога `@`-меншенов (`AC-1`).
    public static func walkFilesAndDirectories(
        in authority: WorkspaceAuthority,
        maxEntries: Int? = nil
    ) -> [WorkspaceIndexedEntry] {
        walk(
            in: authority,
            subpath: nil,
            includeFiles: true,
            includeDirectories: true,
            filePattern: nil,
            maxEntries: maxEntries
        )
    }

    /// Возвращает непосредственные безопасные дочерние элементы конкретного каталога для структурного паспорта `[DIR]` (`AC-4`).
    public static func childEntries(
        in directoryURL: URL,
        workspaceAuthority: WorkspaceAuthority,
        maxEntries: Int = AtMentionTokens.maxDirectoryPassportEntries
    ) -> [WorkspaceIndexedEntry] {
        let fileManager = FileManager.default
        let canonicalDirectory = directoryURL.resolvingSymlinksInPath().standardizedFileURL
        let canonicalRoot = workspaceAuthority.rootDirectoryURL.resolvingSymlinksInPath().standardizedFileURL.path

        guard SandboxTokens.isSubpath(canonicalDirectory.path, withinRoot: canonicalRoot) else {
            return []
        }

        guard let contents = try? fileManager.contentsOfDirectory(
            at: canonicalDirectory,
            includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var results: [WorkspaceIndexedEntry] = []

        for itemURL in contents.sorted(by: { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }) {
            if results.count >= maxEntries { break }

            let name = itemURL.lastPathComponent
            if AgentToolTokens.ignoredSearchDirectories.contains(name) {
                continue
            }

            guard let values = try? itemURL.resourceValues(forKeys: [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey]) else {
                continue
            }
            if values.isSymbolicLink == true { continue }

            let isDir = values.isDirectory == true
            let isFile = values.isRegularFile == true
            guard isDir || isFile else { continue }

            let canonicalItem = itemURL.resolvingSymlinksInPath().standardizedFileURL
            let relPath = makeRelativePath(from: canonicalRoot, to: canonicalItem.path)
            guard !relPath.isEmpty else { continue }

            if ProtectedPathPolicy.isSecretOrProtectedAttachment(url: canonicalItem, relativePath: relPath) {
                continue
            }

            results.append(
                WorkspaceIndexedEntry(
                    url: canonicalItem,
                    relativePath: relPath,
                    isDirectory: isDir,
                    byteCount: isFile ? (values.fileSize ?? 0) : 0
                )
            )
        }

        return results
    }

    // MARK: - Приватный единый движок обхода файловой системы

    private static func walk(
        in authority: WorkspaceAuthority,
        subpath: String?,
        includeFiles: Bool,
        includeDirectories: Bool,
        filePattern: String?,
        maxEntries: Int?
    ) -> [WorkspaceIndexedEntry] {
        let fileManager = FileManager.default
        let canonicalRootURL = authority.rootDirectoryURL.resolvingSymlinksInPath().standardizedFileURL
        let workspaceRootPath = canonicalRootURL.path

        let searchURL: URL
        if let subpath, !subpath.isEmpty, subpath != AgentToolTokens.currentDirectoryDot {
            let candidate = canonicalRootURL.appendingPathComponent(subpath).standardizedFileURL
            guard SandboxTokens.isSubpath(candidate.path, withinRoot: workspaceRootPath) else {
                return []
            }
            searchURL = candidate
        } else {
            searchURL = canonicalRootURL
        }

        var isDir: ObjCBool = false
        guard fileManager.fileExists(atPath: searchURL.path, isDirectory: &isDir) else {
            return []
        }

        if !isDir.boolValue {
            let rel = makeRelativePath(from: workspaceRootPath, to: searchURL.path)
            let entry = WorkspaceIndexedEntry(url: searchURL, relativePath: rel, isDirectory: false)
            return [entry]
        }

        // Загружаем базовые паттерны .gitignore в корне проекта
        let ignoredGitignoreNames = loadGitignorePatterns(from: canonicalRootURL)

        guard let enumerator = fileManager.enumerator(
            at: searchURL,
            includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey],
            options: [.skipsPackageDescendants]
        ) else {
            return []
        }

        var results: [WorkspaceIndexedEntry] = []
        let normalizedFilter = normalizeFilePattern(filePattern)

        while let itemURL = enumerator.nextObject() as? URL {
            if let maxEntries, results.count >= maxEntries {
                break
            }

            let name = itemURL.lastPathComponent

            // Пропуск известных шумных и тяжелых папок
            if AgentToolTokens.ignoredSearchDirectories.contains(name) || ignoredGitignoreNames.contains(name) {
                enumerator.skipDescendants()
                continue
            }

            guard let values = try? itemURL.resourceValues(forKeys: [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey]) else {
                continue
            }

            // Исключаем симлинки (Symlink Escape Protection)
            if values.isSymbolicLink == true {
                continue
            }

            let isDirectory = values.isDirectory == true
            let isFile = values.isRegularFile == true

            if isDirectory && !includeDirectories { continue }
            if isFile && !includeFiles { continue }
            if !isDirectory && !isFile { continue }

            let canonicalItem = itemURL.resolvingSymlinksInPath().standardizedFileURL
            guard SandboxTokens.isSubpath(canonicalItem.path, withinRoot: workspaceRootPath) else {
                continue
            }

            let relPath = makeRelativePath(from: workspaceRootPath, to: canonicalItem.path)
            guard !relPath.isEmpty else { continue }

            // Защита от утечки секретов и критических файлов
            if ProtectedPathPolicy.isSecretOrProtectedAttachment(url: canonicalItem, relativePath: relPath) {
                if isDirectory {
                    enumerator.skipDescendants()
                }
                continue
            }

            // Фильтрация по паттерну имени/расширения
            if let filter = normalizedFilter, !filter.isEmpty {
                guard relPath.localizedCaseInsensitiveContains(filter)
                    || canonicalItem.lastPathComponent.localizedCaseInsensitiveContains(filter) else {
                    continue
                }
            }

            results.append(
                WorkspaceIndexedEntry(
                    url: canonicalItem,
                    relativePath: relPath,
                    isDirectory: isDirectory,
                    byteCount: isFile ? (values.fileSize ?? 0) : 0
                )
            )
        }

        return results.sorted { $0.relativePath.localizedStandardCompare($1.relativePath) == .orderedAscending }
    }

    private static func loadGitignorePatterns(from rootURL: URL) -> Set<String> {
        let gitignoreURL = rootURL.appendingPathComponent(Constants.gitignoreFileName)
        guard let content = try? String(contentsOf: gitignoreURL, encoding: .utf8) else {
            return []
        }
        var patterns: Set<String> = []
        for line in content.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty || trimmed.hasPrefix(Constants.commentPrefix) {
                continue
            }
            let cleaned = trimmed.trimmingCharacters(in: CharacterSet(charactersIn: String(Constants.slashCharacter)))
            if !cleaned.contains(Constants.slashCharacter) && !cleaned.isEmpty {
                patterns.insert(cleaned)
            }
        }
        return patterns
    }

    private static func normalizeFilePattern(_ rawPattern: String?) -> String? {
        guard let rawPattern else { return nil }
        let cleaned = rawPattern
            .replacingOccurrences(of: "**/*", with: "")
            .replacingOccurrences(of: "**/", with: "")
            .replacingOccurrences(of: "*", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? nil : cleaned
    }

    private static func makeRelativePath(from rootPath: String, to itemPath: String) -> String {
        let root = rootPath.hasSuffix("/") ? rootPath : "\(rootPath)/"
        if itemPath.hasPrefix(root) {
            return String(itemPath.dropFirst(root.count))
        }
        if itemPath == rootPath {
            return ""
        }
        return itemPath
    }
}
