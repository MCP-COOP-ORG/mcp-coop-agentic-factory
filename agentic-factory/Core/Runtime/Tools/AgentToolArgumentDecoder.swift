//
//  AgentToolArgumentDecoder.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Tools
//  Единый DRY-декодер JSON-аргументов вызовов инструментов и резолвер канонических путей с проверкой границ WorkspaceAuthority и разрешённых директорий активных навыков (SDD AC-1, AC-4 / SRP / DRY / Sendable / Zero Magic)
//

import Foundation

/// Типизированная ошибка декодирования аргументов или проверки пути инструмента.
nonisolated public struct AgentToolValidationError: Error, Sendable, Equatable {
    public let message: String

    public init(_ message: String) {
        self.message = message
    }
}

/// Переиспользуемый декодер JSON-параметров и валидатор путей для всех исполнителей `AgentToolExecuting` (`100% DRY`).
nonisolated public enum AgentToolArgumentDecoder: Sendable {
    private enum Messages {
        static let invalidJSONPrefix = "Invalid JSON arguments: "
        static let missingParameterPrefix = "Missing or empty required parameter: '"
        static let missingParameterSuffix = "'."
        static let outsideWorkspacePrefix = "Access denied by sandbox boundary: "
        static let protectedPathPrefix = "Write blocked on protected path: "
        static let availableTopDirsPrefix = " Available top-level directories in workspace: "
        static let dotPrefix = "."
        static let commaSeparator = ", "
    }

    /// Декодирует JSON-строку аргументов вызова инструмента в словарь `[String: Any]`.
    public static func decodeObject(
        from argumentsJSON: String
    ) throws(AgentToolValidationError) -> [String: Any] {
        let trimmed = argumentsJSON.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return [:]
        }
        guard let data = trimmed.data(using: .utf8),
              let dict = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw AgentToolValidationError("\(Messages.invalidJSONPrefix)\(argumentsJSON)")
        }
        return dict
    }

    /// Извлекает обязательный строковый параметр (с сохранением пробелов для `target`/`replacement`/`content` при `allowWhitespaceOnly = true`).
    public static func requireString(
        _ key: String,
        in dict: [String: Any],
        allowEmpty: Bool = false
    ) throws(AgentToolValidationError) -> String {
        guard let value = dict[key] as? String else {
            throw AgentToolValidationError("\(Messages.missingParameterPrefix)\(key)\(Messages.missingParameterSuffix)")
        }
        if !allowEmpty && value.isEmpty {
            throw AgentToolValidationError("\(Messages.missingParameterPrefix)\(key)\(Messages.missingParameterSuffix)")
        }
        return value
    }

    public static func optionalString(_ key: String, in dict: [String: Any]) -> String? {
        guard let value = dict[key] as? String, !value.isEmpty else { return nil }
        return value
    }

    public static func optionalInt(_ key: String, in dict: [String: Any]) -> Int? {
        if let intVal = dict[key] as? Int {
            return intVal
        }
        if let numVal = dict[key] as? NSNumber {
            return numVal.intValue
        }
        if let strVal = dict[key] as? String, let parsed = Int(strVal) {
            return parsed
        }
        return nil
    }

    public static func optionalBool(_ key: String, in dict: [String: Any], default defaultValue: Bool) -> Bool {
        if let boolVal = dict[key] as? Bool {
            return boolVal
        }
        if let numVal = dict[key] as? NSNumber {
            return numVal.boolValue
        }
        return defaultValue
    }

    /// Разрешает относительный или абсолютный путь внутри `WorkspaceAuthority` через `WorkspaceBoundaryValidating` (`AC-4`).
    /// Для `.read` также разрешает чтение файлов внутри `context.allowedReadOnlySkillDirectoryPaths` (`AC-2`).
    public static func resolveValidatedURL(
        rawPath: String,
        intent: WorkspaceAccessIntent,
        context: AgentToolExecutionContext,
        boundaryValidator: any WorkspaceBoundaryValidating
    ) throws(AgentToolValidationError) -> (canonicalURL: URL, relativeWorkspacePath: String?) {
        let trimmed = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw AgentToolValidationError("\(Messages.missingParameterPrefix)\(AgentToolTokens.pathParam)\(Messages.missingParameterSuffix)")
        }

        let rootURL = context.workspaceAuthority.rootDirectoryURL.resolvingSymlinksInPath().standardizedFileURL
        let candidateURL: URL
        if trimmed.hasPrefix(SandboxTokens.pathSeparator) {
            candidateURL = URL(fileURLWithPath: trimmed)
        } else {
            candidateURL = rootURL.appendingPathComponent(trimmed)
        }

        do {
            let validated = try boundaryValidator.validatePath(
                candidateURL,
                intent: intent,
                authority: context.workspaceAuthority
            )
            if !trimmed.hasPrefix(SandboxTokens.pathSeparator),
               !FileManager.default.fileExists(atPath: validated.path) {
                if let fallbackURL = resolveSingleSubdirectoryFallback(
                    relativeSubpath: trimmed,
                    intent: intent,
                    rootURL: rootURL,
                    authority: context.workspaceAuthority,
                    boundaryValidator: boundaryValidator
                ) {
                    let fallbackRelPath = makeRelativePath(from: rootURL.path, to: fallbackURL.path)
                    return (fallbackURL, fallbackRelPath)
                }
                if intent == .write,
                   !FileManager.default.fileExists(atPath: validated.deletingLastPathComponent().path),
                   let parentFallbackURL = resolveSingleSubdirectoryParentFallback(
                       relativeSubpath: trimmed,
                       rootURL: rootURL,
                       authority: context.workspaceAuthority,
                       boundaryValidator: boundaryValidator
                   ) {
                    let fallbackRelPath = makeRelativePath(from: rootURL.path, to: parentFallbackURL.path)
                    return (parentFallbackURL, fallbackRelPath)
                }
            }
            let relPath = makeRelativePath(from: rootURL.path, to: validated.path)
            return (validated, relPath)
        } catch {
            // Для чтения проверяем список разрешённых директорий активных навыков (Progressive Skill Disclosure — AC-2)
            if intent == .read,
               let skillURL = resolveAllowedReadOnlySkillURL(
                   candidateURL: candidateURL,
                   allowedDirectories: context.allowedReadOnlySkillDirectoryPaths
               ) {
                return (skillURL, nil)
            }
            throw mapBoundaryError(error)
        }
    }

    /// Формирует подсказку со списком видимых папок верхнего уровня рабочей области для Actionable ACI Error Feedback.
    public static func availableTopLevelDirectoriesHint(in workspaceRootURL: URL) -> String {
        let dirNames = visibleTopLevelDirectoryURLs(in: workspaceRootURL)
            .map(\.lastPathComponent)
            .sorted()
        guard !dirNames.isEmpty else { return "" }
        return "\(Messages.availableTopDirsPrefix)\(dirNames.joined(separator: Messages.commaSeparator))."
    }

    /// Единый DRY-форматтер ошибки отсутствующего пути с подсказкой доступных папок верхнего уровня.
    public static func formatMissingPathError(
        prefix: String,
        rawPath: String,
        in workspaceRootURL: URL
    ) -> String {
        let topDirsHint = availableTopLevelDirectoriesHint(in: workspaceRootURL)
        return "\(prefix)\(rawPath).\(topDirsHint)"
    }

    /// Обрезает слишком длинный текстовый вывод инструмента до `AgentToolTokens.maxOutputBytes` (`AC-4`, `AC-5`).
    public static func truncateOutputIfNeeded(_ text: String, maxBytes: Int = AgentToolTokens.maxOutputBytes) -> String {
        let utf8 = text.utf8
        guard utf8.count > maxBytes else { return text }
        let prefixBytes = utf8.prefix(maxBytes)
        let decoded = String(decoding: prefixBytes, as: UTF8.self)
        return decoded + AgentToolTokens.truncationNoticeSuffix
    }

    // MARK: - Private Helpers

    private static func visibleTopLevelDirectoryURLs(in workspaceRootURL: URL) -> [URL] {
        let rootURL = workspaceRootURL.resolvingSymlinksInPath().standardizedFileURL
        guard let items = try? FileManager.default.contentsOfDirectory(
            at: rootURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        return items.filter { url in
            let name = url.lastPathComponent
            guard !name.hasPrefix(Messages.dotPrefix),
                  !AgentToolTokens.ignoredSearchDirectories.contains(name),
                  (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else {
                return false
            }
            return true
        }
    }

    /// Если модель передала путь без корневой папки таргета (например, `Core/Theme/...` или `Domain` вместо `agentic-factory/Domain`),
    /// проверяет единственное совпадение внутри видимых подпапок первого уровня рабочей области (`Anthropic ACI Smart Subpath Resolution`).
    private static func resolveSingleSubdirectoryFallback(
        relativeSubpath: String,
        intent: WorkspaceAccessIntent,
        rootURL: URL,
        authority: WorkspaceAuthority,
        boundaryValidator: any WorkspaceBoundaryValidating
    ) -> URL? {
        var matchedURLs: [URL] = []
        for dirURL in visibleTopLevelDirectoryURLs(in: rootURL) {
            let nestedCandidate = dirURL.appendingPathComponent(relativeSubpath)
            guard FileManager.default.fileExists(atPath: nestedCandidate.path),
                  let validated = try? boundaryValidator.validatePath(
                      nestedCandidate,
                      intent: intent,
                      authority: authority
                  ) else {
                continue
            }
            matchedURLs.append(validated)
        }

        return matchedURLs.count == 1 ? matchedURLs[0] : nil
    }

    /// Для `write_file` при создании нового файла: если родительская папка (например, `Domain/Models/Runtime`) не существует в корне,
    /// но существует ровно в одной подпапке верхнего уровня (`agentic-factory/Domain/Models/Runtime`), разрешает путь внутри неё,
    /// предотвращая создание фантомных дублирующих папок в корне рабочей области.
    private static func resolveSingleSubdirectoryParentFallback(
        relativeSubpath: String,
        rootURL: URL,
        authority: WorkspaceAuthority,
        boundaryValidator: any WorkspaceBoundaryValidating
    ) -> URL? {
        let nsSubpath = relativeSubpath as NSString
        let parentSubpath = nsSubpath.deletingLastPathComponent
        guard !parentSubpath.isEmpty, parentSubpath != AgentToolTokens.currentDirectoryDot else {
            return nil
        }

        var matchedFileURLs: [URL] = []
        var isDir: ObjCBool = false
        for dirURL in visibleTopLevelDirectoryURLs(in: rootURL) {
            let nestedParentURL = dirURL.appendingPathComponent(parentSubpath)
            guard FileManager.default.fileExists(atPath: nestedParentURL.path, isDirectory: &isDir),
                  isDir.boolValue else {
                continue
            }
            let nestedFileURL = dirURL.appendingPathComponent(relativeSubpath)
            guard let validated = try? boundaryValidator.validatePath(
                nestedFileURL,
                intent: .write,
                authority: authority
            ) else {
                continue
            }
            matchedFileURLs.append(validated)
        }

        return matchedFileURLs.count == 1 ? matchedFileURLs[0] : nil
    }

    private static func resolveAllowedReadOnlySkillURL(
        candidateURL: URL,
        allowedDirectories: [String]
    ) -> URL? {
        guard !allowedDirectories.isEmpty else { return nil }
        let resolvedCandidate = candidateURL.resolvingSymlinksInPath().standardizedFileURL
        guard FileManager.default.fileExists(atPath: resolvedCandidate.path) else {
            return nil
        }
        for rawDir in allowedDirectories {
            let canonicalDir = URL(fileURLWithPath: rawDir).resolvingSymlinksInPath().standardizedFileURL.path
            if SandboxTokens.isSubpath(resolvedCandidate.path, withinRoot: canonicalDir) {
                return resolvedCandidate
            }
        }
        return nil
    }

    public static func makeRelativePath(from rootPath: String, to targetPath: String) -> String {
        if targetPath == rootPath { return "" }
        let prefix = rootPath.hasSuffix(SandboxTokens.pathSeparator) ? rootPath : rootPath + SandboxTokens.pathSeparator
        if targetPath.hasPrefix(prefix) {
            return String(targetPath.dropFirst(prefix.count))
        }
        return targetPath
    }

    private static func mapBoundaryError(_ error: SandboxExecutionError) -> AgentToolValidationError {
        switch error {
        case let .protectedPathMutationAttempt(relativePath):
            return AgentToolValidationError("\(Messages.protectedPathPrefix)\(relativePath)")
        case let .pathOutsideBoundary(path, _):
            return AgentToolValidationError("\(Messages.outsideWorkspacePrefix)\(path)")
        case let .symlinkEscapeDetected(symlinkPath, _):
            return AgentToolValidationError("\(Messages.outsideWorkspacePrefix)\(symlinkPath)")
        default:
            return AgentToolValidationError("\(Messages.outsideWorkspacePrefix)\(error)")
        }
    }
}
