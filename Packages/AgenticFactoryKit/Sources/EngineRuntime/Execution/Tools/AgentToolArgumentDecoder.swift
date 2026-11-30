// ABOUTME: EngineRuntime/Execution/Tools/AgentToolArgumentDecoder.swift
// ROLE: Единый декодер JSON-аргументов инструментов (с поддержкой алиасов) и резолвер канонических путей в границах WorkspaceAuthority.
// BOUNDARIES: Чистый nonisolated-декодер; запрещены дублирование AgentToolValidationError из Domain, обход PathCanonicalizer и магические строки.
// CONTEXT: Используется всеми исполнителями инструментов в Execution/Tools для валидации входных параметров и защиты от выхода за границы песочницы.

package import Domain
package import EngineSandbox
package import Foundation

private enum ToolArgumentDecoderTokens {
    static let emptyString = ""
    static let invalidJSONPrefix = "Invalid JSON arguments: "
    static let missingParameterPrefix = "Missing or empty required parameter: '"
    static let missingParameterSuffix = "'."
    static let outsideWorkspacePrefix = "Access denied by sandbox boundary: "
    static let protectedPathPrefix = "Write blocked on protected path: "
    static let availableTopDirsPrefix = " Available top-level directories in workspace: "
    static let dotPrefix = "."
    static let periodSuffix = "."
    static let commaSeparator = ", "
    static let booleanTrueLiteral = "true"
    static let booleanFalseLiteral = "false"
    static let maxUTF8ContinuationBacktrackBytes: Int = 3
}

/// Переиспользуемый декодер JSON-аргументов и валидатор канонических путей для всех исполнителей `AgentToolExecuting`.
package enum AgentToolArgumentDecoder: Sendable {
    /// Декодирует JSON-строку аргументов вызова инструмента в словарь `[String: Any]`.
    package static func decodeObject(
        from argumentsJSON: String
    ) throws(AgentToolValidationError) -> [String: Any] {
        let trimmed = argumentsJSON.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return [:]
        }
        guard let data = trimmed.data(using: .utf8),
              let dict = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw AgentToolValidationError("\(ToolArgumentDecoderTokens.invalidJSONPrefix)\(argumentsJSON)")
        }
        return dict
    }

    /// Извлекает обязательный строковый параметр по основному ключу или списку алиасов (с сохранением пробелов при
    /// `allowEmpty == true`).
    package static func requireString(
        _ key: String,
        aliases: [String] = [],
        in dict: [String: Any],
        allowEmpty: Bool = false
    ) throws(AgentToolValidationError) -> String {
        guard let value = resolveRawValue(for: key, aliases: aliases, in: dict) as? String else {
            throw missingRequiredParameterError(for: key)
        }
        if !allowEmpty, value.isEmpty {
            throw missingRequiredParameterError(for: key)
        }
        return value
    }

    /// Извлекает опциональный непустой строковый параметр по ключу или списку алиасов.
    package static func optionalString(
        _ key: String,
        aliases: [String] = [],
        in dict: [String: Any]
    ) -> String? {
        for candidateKey in [key] + aliases {
            if let value = dict[candidateKey] as? String, !value.isEmpty {
                return value
            }
        }
        return nil
    }

    /// Извлекает опциональный целочисленный параметр (`Int`, числовой `NSNumber` без смешения с `Bool`, либо строку с
    /// целым числом).
    package static func optionalInt(
        _ key: String,
        aliases: [String] = [],
        in dict: [String: Any]
    ) -> Int? {
        guard let rawValue = resolveRawValue(for: key, aliases: aliases, in: dict) else {
            return nil
        }
        if let numValue = rawValue as? NSNumber {
            if CFGetTypeID(numValue) == CFBooleanGetTypeID() {
                return nil
            }
            return numValue.intValue
        }
        if let intValue = rawValue as? Int {
            return intValue
        }
        if let strValue = rawValue as? String,
           let parsed = Int(strValue.trimmingCharacters(in: .whitespacesAndNewlines)) {
            return parsed
        }
        return nil
    }

    /// Извлекает опциональный булев флаг по ключу или алиасам с фолбэком на `defaultValue`.
    package static func optionalBool(
        _ key: String,
        aliases: [String] = [],
        in dict: [String: Any],
        default defaultValue: Bool
    ) -> Bool {
        guard let rawValue = resolveRawValue(for: key, aliases: aliases, in: dict) else {
            return defaultValue
        }
        if let boolValue = rawValue as? Bool {
            return boolValue
        }
        if let numValue = rawValue as? NSNumber {
            return numValue.boolValue
        }
        if let strValue = rawValue as? String {
            let normalized = strValue.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if normalized == ToolArgumentDecoderTokens.booleanTrueLiteral {
                return true
            }
            if normalized == ToolArgumentDecoderTokens.booleanFalseLiteral {
                return false
            }
        }
        return defaultValue
    }

    /// Извлекает опциональный массив непустых строк (`[String]` или гетерогенный `[Any]`) по ключу или алиасам.
    package static func optionalStringArray(
        _ key: String,
        aliases: [String] = [],
        in dict: [String: Any]
    ) -> [String]? {
        guard let rawValue = resolveRawValue(for: key, aliases: aliases, in: dict) else {
            return nil
        }
        if let stringArray = rawValue as? [String] {
            return stringArray
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
        }
        if let rawArray = rawValue as? [Any] {
            return rawArray
                .compactMap { ($0 as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
        }
        return nil
    }

    // MARK: - Канонический резолвинг путей и проверка границ песочницы

    /// Извлекает обязательный параметр `path` и канонически проверяет его в границах `WorkspaceAuthority`.
    package static func resolveValidatedPathParameter(
        in args: [String: Any],
        intent: WorkspaceAccessIntent,
        context: AgentToolExecutionContext,
        boundaryValidator: PathCanonicalizer = PathCanonicalizer()
    ) throws(AgentToolValidationError) -> (rawPath: String, canonicalURL: URL, relativeWorkspacePath: String?) {
        let rawPath = try requireString(AgentToolTokens.pathParam, in: args)
        let resolved = try resolveValidatedURL(
            rawPath: rawPath,
            intent: intent,
            context: context,
            boundaryValidator: boundaryValidator
        )
        return (rawPath, resolved.canonicalURL, resolved.relativeWorkspacePath)
    }

    /// Разрешает относительный или абсолютный путь внутри `WorkspaceAuthority` через `PathCanonicalizer`.
    /// Для `intent == .read` также разрешает чтение файлов внутри `context.allowedReadOnlySkillDirectoryPaths`.
    package static func resolveValidatedURL(
        rawPath: String,
        intent: WorkspaceAccessIntent,
        context: AgentToolExecutionContext,
        boundaryValidator: PathCanonicalizer = PathCanonicalizer()
    ) throws(AgentToolValidationError) -> (canonicalURL: URL, relativeWorkspacePath: String?) {
        let trimmed = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw missingRequiredParameterError(for: AgentToolTokens.pathParam)
        }

        let rootURL = context.workspaceAuthority.rootDirectoryURL.resolvingSymlinksInPath().standardizedFileURL
        let candidateURL: URL = if trimmed.hasPrefix(SandboxTokens.pathSeparator) {
            URL(fileURLWithPath: trimmed)
        } else {
            rootURL.appendingPathComponent(trimmed)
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

    /// Формирует подсказку со списком видимых директорий верхнего уровня рабочей области для информативной обратной
    /// связи агенту.
    package static func availableTopLevelDirectoriesHint(in workspaceRootURL: URL) -> String {
        let dirNames = visibleTopLevelDirectoryURLs(in: workspaceRootURL)
            .map(\.lastPathComponent)
            .sorted()
        guard !dirNames.isEmpty else {
            return ToolArgumentDecoderTokens.emptyString
        }
        return "\(ToolArgumentDecoderTokens.availableTopDirsPrefix)\(dirNames.joined(separator: ToolArgumentDecoderTokens.commaSeparator))\(ToolArgumentDecoderTokens.periodSuffix)"
    }

    /// Форматирует сообщение об отсутствующем пути с подсказкой доступных директорий верхнего уровня.
    package static func formatMissingPathError(
        prefix: String,
        rawPath: String,
        in workspaceRootURL: URL
    ) -> String {
        let topDirsHint = availableTopLevelDirectoriesHint(in: workspaceRootURL)
        return "\(prefix)\(rawPath)\(ToolArgumentDecoderTokens.periodSuffix)\(topDirsHint)"
    }

    /// Обрезает слишком длинный текстовый вывод инструмента по валидной границе UTF-8 скаляра не более `maxBytes`.
    package static func truncateOutputIfNeeded(
        _ text: String,
        maxBytes: Int = AgentToolTokens.maxOutputBytes
    ) -> String {
        guard maxBytes > 0 else {
            return AgentToolTokens.truncationNoticeSuffix
        }
        let utf8 = text.utf8
        guard utf8.count > maxBytes else {
            return text
        }

        var cutIndex = utf8.index(utf8.startIndex, offsetBy: maxBytes)
        var backtracked = 0
        while cutIndex > utf8.startIndex,
              cutIndex.samePosition(in: text) == nil,
              backtracked < ToolArgumentDecoderTokens.maxUTF8ContinuationBacktrackBytes {
            cutIndex = utf8.index(before: cutIndex)
            backtracked += 1
        }

        if let scalarBoundary = cutIndex.samePosition(in: text) {
            return String(text[..<scalarBoundary]) + AgentToolTokens.truncationNoticeSuffix
        }
        return String(decoding: utf8.prefix(maxBytes), as: UTF8.self) + AgentToolTokens.truncationNoticeSuffix
    }

    /// Вычисляет относительный путь внутри канонического корня рабочей области.
    package static func makeRelativePath(from rootPath: String, to targetPath: String) -> String {
        if targetPath == rootPath {
            return ToolArgumentDecoderTokens.emptyString
        }
        let prefix = rootPath.hasSuffix(SandboxTokens.pathSeparator)
            ? rootPath
            : rootPath + SandboxTokens.pathSeparator
        if targetPath.hasPrefix(prefix) {
            return String(targetPath.dropFirst(prefix.count))
        }
        return targetPath
    }

    // MARK: - Приватные хелперы Smart Subpath Resolution и маппинга ошибок

    private static func resolveRawValue(
        for key: String,
        aliases: [String],
        in dict: [String: Any]
    ) -> Any? {
        if let primary = dict[key], !(primary is NSNull) {
            return primary
        }
        for alias in aliases {
            if let value = dict[alias], !(value is NSNull) {
                return value
            }
        }
        return nil
    }

    private static func missingRequiredParameterError(for key: String) -> AgentToolValidationError {
        AgentToolValidationError(
            "\(ToolArgumentDecoderTokens.missingParameterPrefix)\(key)\(ToolArgumentDecoderTokens.missingParameterSuffix)"
        )
    }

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
            guard !name.hasPrefix(ToolArgumentDecoderTokens.dotPrefix),
                  !AgentToolTokens.ignoredSearchDirectories.contains(name),
                  (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else {
                return false
            }
            return true
        }
    }

    /// Если модель опустила единственную верхнеуровневую папку таргета (например, `Domain/Entity.swift` вместо
    /// `MyApp/Domain/Entity.swift`),
    /// находит однозначное совпадение среди видимых поддиректорий первого уровня.
    private static func resolveSingleSubdirectoryFallback(
        relativeSubpath: String,
        intent: WorkspaceAccessIntent,
        rootURL: URL,
        authority: WorkspaceAuthority,
        boundaryValidator: PathCanonicalizer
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

    /// При создании нового файла (`intent == .write`), если родительская папка отсутствует в корне,
    /// но однозначно существует ровно в одной видимой подпапке верхнего уровня, разрешает путь внутри неё.
    private static func resolveSingleSubdirectoryParentFallback(
        relativeSubpath: String,
        rootURL: URL,
        authority: WorkspaceAuthority,
        boundaryValidator: PathCanonicalizer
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
            // Безопасно: локальный стековый указатель на ObjCBool используется только в синхронном вызове FileManager.
            guard unsafe FileManager.default.fileExists(atPath: nestedParentURL.path, isDirectory: &isDir),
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
        guard !allowedDirectories.isEmpty else {
            return nil
        }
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

    private static func mapBoundaryError(_ error: SandboxExecutionError) -> AgentToolValidationError {
        switch error {
        case let .protectedPathMutationAttempt(relativePath):
            AgentToolValidationError("\(ToolArgumentDecoderTokens.protectedPathPrefix)\(relativePath)")
        case let .pathOutsideBoundary(path, _):
            AgentToolValidationError("\(ToolArgumentDecoderTokens.outsideWorkspacePrefix)\(path)")
        case let .symlinkEscapeDetected(symlinkPath, _):
            AgentToolValidationError("\(ToolArgumentDecoderTokens.outsideWorkspacePrefix)\(symlinkPath)")
        default:
            AgentToolValidationError("\(ToolArgumentDecoderTokens.outsideWorkspacePrefix)\(error)")
        }
    }
}
