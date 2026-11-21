// ABOUTME: EngineSandbox/Boundary/WorkspaceSafeFileWalker.swift
// ROLE: Безопасный рекурсивный обходчик файлов и каталогов рабочей области с фильтрацией симлинков, секретов ProtectedPathPolicy и .gitignore.
// BOUNDARIES: Запрещены чтение содержимого целевых файлов в память, запуск процессов и импорты UI-фреймворков.
// CONTEXT: .context/entities/modules/mod-core-sandbox.md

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

        var results: [WorkspaceIndexedEntry] = []
        let normalizedFilter = normalizeFilePattern(filePattern)

        while let itemURL = enumerator.nextObject() as? URL {
            if let maxEntries, results.count >= maxEntries {
                break
            }

            let name = itemURL.lastPathComponent
            if AgentToolTokens.ignoredSearchDirectories.contains(name) || ignoredGitignoreNames.contains(name) {
                enumerator.skipDescendants()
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

            let isDirectory = values.isDirectory == true
            let isFile = values.isRegularFile == true

            if isDirectory && !includeDirectories {
                continue
            }
            if isFile && !includeFiles {
                continue
            }
            if !isDirectory && !isFile {
                continue
            }

            let canonicalItem = itemURL.resolvingSymlinksInPath().standardizedFileURL
            guard SandboxTokens.isSubpath(canonicalItem.path, withinRoot: workspaceRootPath) else {
                continue
            }

            let relPath = PathCanonicalizer.relativePath(
                fromRootPath: workspaceRootPath,
                toTargetPath: canonicalItem.path
            )
            guard !relPath.isEmpty else { continue }

            if ProtectedPathPolicy.isSecretOrProtectedAttachment(url: canonicalItem, relativePath: relPath) {
                if isDirectory {
                    enumerator.skipDescendants()
                }
                continue
            }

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
