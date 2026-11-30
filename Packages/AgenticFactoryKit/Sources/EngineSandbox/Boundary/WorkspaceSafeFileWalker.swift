// ABOUTME: EngineSandbox/Boundary/WorkspaceSafeFileWalker.swift
// ROLE: Безопасный рекурсивный обходчик файлов и каталогов рабочей области с фильтрацией симлинков, секретов ProtectedPathPolicy и .gitignore.
// BOUNDARIES: nonisolated; запрещены чтение содержимого целевых файлов в память, запуск процессов и импорты UI-фреймворков.
// CONTEXT: Индексирует безопасный список файлов проекта для инструментов EngineRuntime, сканера стека и теневых прогонов.

package import Domain
package import Foundation

/// Синтаксические константы безопасного обходчика файлов рабочей области.
enum WorkspaceFileWalkerTokens: Sendable {
    static let gitignoreFileName = ".gitignore"
    static let commentPrefix = "#"
    static let slashCharacter: Character = "/"
    static let globRecursiveAll = "**/*"
    static let globRecursivePrefix = "**/"
    static let globStar = "*"
}

/// Неизменяемое описание безопасного файла или каталога, обнаруженного внутри рабочей области.
package struct WorkspaceIndexedEntry: Identifiable, Sendable, Equatable, Hashable {
    package var id: String {
        relativePath
    }

    package let url: URL
    package let relativePath: String
    package let isDirectory: Bool
    package let byteCount: Int

    package init(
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

/// Потокобезопасный компонент сбора файлов и каталогов рабочей области с принудительной Zero-Trust валидацией.
package enum WorkspaceSafeFileWalker: Sendable {
    /// Проверяет, является ли конкретный путь безопасным для чтения внутри рабочей области.
    package static func isSafeWorkspacePath(
        url: URL,
        workspaceRootPath: String,
        relativePath: String
    ) -> Bool {
        let canonicalURL = url.resolvingSymlinksInPath().standardizedFileURL
        guard SandboxTokens.isSubpath(canonicalURL.path, withinRoot: workspaceRootPath) else {
            return false
        }

        if let values = try? url.resourceValues(forKeys: [.isSymbolicLinkKey]), values.isSymbolicLink == true {
            return false
        }

        if ProtectedPathPolicy.isSecretOrProtectedAttachment(url: canonicalURL, relativePath: relativePath) {
            return false
        }

        return true
    }

    /// Считывает безопасные плоские файлы рабочей области с опциональной фильтрацией по подкаталогу и паттерну.
    package static func walkFiles(
        in authority: WorkspaceAuthority,
        subpath: String? = nil,
        filePattern: String? = nil,
        maxFiles: Int? = nil
    ) -> [WorkspaceIndexedEntry] {
        walk(
            in: authority,
            subpath: subpath,
            includeFiles: true,
            includeDirectories: false,
            filePattern: filePattern,
            maxEntries: maxFiles
        )
    }

    /// Считывает безопасные файлы и папки рабочей области для формирования каталога `@`-меншенов.
    package static func walkFilesAndDirectories(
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

    /// Возвращает непосредственные безопасные дочерние элементы конкретного каталога для структурного паспорта `[DIR]`.
    package static func childEntries(
        in directoryURL: URL,
        workspaceAuthority: WorkspaceAuthority,
        maxEntries: Int = AtMentionTokens.maxDirectoryPassportEntries
    ) -> [WorkspaceIndexedEntry] {
        let fileManager = FileManager.default
        let canonicalDirectory = directoryURL.resolvingSymlinksInPath().standardizedFileURL
        let canonicalRoot = workspaceAuthority.rootDirectoryURL.resolvingSymlinksInPath().standardizedFileURL.path

        guard SandboxTokens.isSubpath(canonicalDirectory.path, withinRoot: canonicalRoot),
              let contents = try? fileManager.contentsOfDirectory(
                  at: canonicalDirectory,
                  includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey],
                  options: [.skipsHiddenFiles]
              ) else {
            return []
        }

        var results: [WorkspaceIndexedEntry] = []
        let sortedContents = contents.sorted {
            $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending
        }

        for itemURL in sortedContents {
            if results.count >= maxEntries {
                break
            }

            let name = itemURL.lastPathComponent
            if AgentToolTokens.ignoredSearchDirectories.contains(name) {
                continue
            }

            guard let values = try? itemURL.resourceValues(
                forKeys: [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey]
            ) else {
                continue
            }
            if values.isSymbolicLink == true {
                continue
            }

            let isDir = values.isDirectory == true
            let isFile = values.isRegularFile == true
            guard isDir || isFile else { continue }

            let canonicalItem = itemURL.resolvingSymlinksInPath().standardizedFileURL
            let relPath = PathCanonicalizer.relativePath(fromRootPath: canonicalRoot, toTargetPath: canonicalItem.path)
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

        guard let searchURL = resolveSearchURL(
            canonicalRootURL: canonicalRootURL,
            workspaceRootPath: workspaceRootPath,
            subpath: subpath
        ) else {
            return []
        }

        var isDir: ObjCBool = false
        // Передача локального ObjCBool по адресу валидна на время синхронного вызова fileExists.
        guard unsafe fileManager.fileExists(atPath: searchURL.path, isDirectory: &isDir) else {
            return []
        }

        if !isDir.boolValue {
            let rel = PathCanonicalizer.relativePath(fromRootPath: workspaceRootPath, toTargetPath: searchURL.path)
            guard !rel.isEmpty,
                  isSafeWorkspacePath(url: searchURL, workspaceRootPath: workspaceRootPath, relativePath: rel) else {
                return []
            }
            let size = (try? searchURL.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
            return [WorkspaceIndexedEntry(url: searchURL, relativePath: rel, isDirectory: false, byteCount: size)]
        }

        let ignoredGitignoreNames = loadGitignorePatterns(from: canonicalRootURL)
        guard let enumerator = fileManager.enumerator(
            at: searchURL,
            includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey],
            options: [.skipsPackageDescendants]
        ) else {
            return []
        }

        let options = WalkFilterOptions(
            workspaceRootPath: workspaceRootPath,
            includeFiles: includeFiles,
            includeDirectories: includeDirectories,
            normalizedFilter: normalizeFilePattern(filePattern),
            ignoredGitignoreNames: ignoredGitignoreNames,
            maxEntries: maxEntries
        )
        return collectWalkEntries(enumerator: enumerator, options: options)
    }

    private struct WalkFilterOptions {
        let workspaceRootPath: String
        let includeFiles: Bool
        let includeDirectories: Bool
        let normalizedFilter: String?
        let ignoredGitignoreNames: Set<String>
        let maxEntries: Int?
    }

    private static func resolveSearchURL(
        canonicalRootURL: URL,
        workspaceRootPath: String,
        subpath: String?
    ) -> URL? {
        guard let subpath, !subpath.isEmpty, subpath != AgentToolTokens.currentDirectoryDot else {
            return canonicalRootURL
        }
        let candidate = canonicalRootURL.appendingPathComponent(subpath).standardizedFileURL
        guard SandboxTokens.isSubpath(candidate.path, withinRoot: workspaceRootPath) else {
            return nil
        }
        return candidate
    }

    private static func collectWalkEntries(
        enumerator: FileManager.DirectoryEnumerator,
        options: WalkFilterOptions
    ) -> [WorkspaceIndexedEntry] {
        var results: [WorkspaceIndexedEntry] = []

        while let itemURL = enumerator.nextObject() as? URL {
            if let maxEntries = options.maxEntries, results.count >= maxEntries {
                break
            }
            if let entry = evaluateWalkItem(itemURL: itemURL, enumerator: enumerator, options: options) {
                results.append(entry)
            }
        }

        return results.sorted { $0.relativePath.localizedStandardCompare($1.relativePath) == .orderedAscending }
    }

    private static func evaluateWalkItem(
        itemURL: URL,
        enumerator: FileManager.DirectoryEnumerator,
        options: WalkFilterOptions
    ) -> WorkspaceIndexedEntry? {
        let name = itemURL.lastPathComponent
        if AgentToolTokens.ignoredSearchDirectories.contains(name) || options.ignoredGitignoreNames.contains(name) {
            enumerator.skipDescendants()
            return nil
        }

        guard let values = try? itemURL.resourceValues(
                  forKeys: [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey]
              ),
              values.isSymbolicLink != true else {
            return nil
        }

        let isDirectory = values.isDirectory == true
        let isFile = values.isRegularFile == true
        guard (isDirectory && options.includeDirectories) || (isFile && options.includeFiles) else {
            return nil
        }

        let canonicalItem = itemURL.resolvingSymlinksInPath().standardizedFileURL
        guard SandboxTokens.isSubpath(canonicalItem.path, withinRoot: options.workspaceRootPath) else {
            return nil
        }

        let relPath = PathCanonicalizer.relativePath(
            fromRootPath: options.workspaceRootPath,
            toTargetPath: canonicalItem.path
        )
        guard !relPath.isEmpty else { return nil }

        if ProtectedPathPolicy.isSecretOrProtectedAttachment(url: canonicalItem, relativePath: relPath) {
            if isDirectory {
                enumerator.skipDescendants()
            }
            return nil
        }

        if let filter = options.normalizedFilter, !filter.isEmpty {
            guard relPath.localizedCaseInsensitiveContains(filter)
                || canonicalItem.lastPathComponent.localizedCaseInsensitiveContains(filter) else {
                return nil
            }
        }

        return WorkspaceIndexedEntry(
            url: canonicalItem,
            relativePath: relPath,
            isDirectory: isDirectory,
            byteCount: isFile ? (values.fileSize ?? 0) : 0
        )
    }

    private static func loadGitignorePatterns(from rootURL: URL) -> Set<String> {
        let gitignoreURL = rootURL.appendingPathComponent(WorkspaceFileWalkerTokens.gitignoreFileName)
        guard let content = try? String(contentsOf: gitignoreURL, encoding: .utf8) else {
            return []
        }
        var patterns: Set<String> = []
        let slashSet = CharacterSet(charactersIn: String(WorkspaceFileWalkerTokens.slashCharacter))
        for line in content.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty || trimmed.hasPrefix(WorkspaceFileWalkerTokens.commentPrefix) {
                continue
            }
            let cleaned = trimmed.trimmingCharacters(in: slashSet)
            if !cleaned.contains(WorkspaceFileWalkerTokens.slashCharacter), !cleaned.isEmpty {
                patterns.insert(cleaned)
            }
        }
        return patterns
    }

    private static func normalizeFilePattern(_ rawPattern: String?) -> String? {
        guard let rawPattern else { return nil }
        let cleaned = rawPattern
            .replacingOccurrences(of: WorkspaceFileWalkerTokens.globRecursiveAll, with: "")
            .replacingOccurrences(of: WorkspaceFileWalkerTokens.globRecursivePrefix, with: "")
            .replacingOccurrences(of: WorkspaceFileWalkerTokens.globStar, with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? nil : cleaned
    }
}
