// ABOUTME: EngineRuntime/Harness/WorkspaceHarnessCatalogAssembler.swift
// ROLE: Сборка, каноническая дедупликация, резолвинг манифестов плагинов и детерминированная сортировка каталога харнеса.
// BOUNDARIES: Чистый nonisolated-сборщик; запрещены обход иерархии папок проекта, запуск процессов, UI-зависимости и магические константы.
// CONTEXT: Преобразует сырые находки WorkspaceHarnessScanner в стабильный WorkspaceHarnessCatalog, сохраняющий детерминизм префикса KV-кеша.

package import Domain
package import Foundation
import EngineSandbox

/// Общие синтаксические константы и ключи форматов Markdown, YAML frontmatter и JSON харнеса.
enum HarnessParserTokens {
    static let emptyString = ""
    static let tildeSlashPrefix = "~/"
    static let markdownCodeFence = "```"
    static let markdownH1Prefix = "# "
    static let markdownH2Prefix = "## "
    static let markdownHeadingChar = "#"
    static let minimumSectionCount: Int = 1
    static let minimumQuotedLength: Int = 2

    static let yamlFrontmatterDelimiter = "---"
    static let yamlCommentPrefix = "#"
    static let yamlKeyValueSeparator = ":"
    static let yamlListItemPrefix = "- "
    static let yamlKeyName = "name"
    static let yamlKeyDescription = "description"
    static let yamlKeyCompatibility = "compatibility"
    static let yamlKeyAllowedTools = "allowed-tools"
    static let yamlKeyAllowedToolsSnake = "allowed_tools"
    static let yamlKeyUserInvocable = "user-invocable"
    static let yamlKeyUserInvocableSnake = "user_invocable"
    static let yamlKeyDisableModelInvocation = "disable-model-invocation"
    static let yamlKeyDisableModelInvocationSnake = "disable_model_invocation"
    static let yamlKeyArgumentHint = "argument-hint"
    static let yamlKeyArgumentHintSnake = "argument_hint"

    static let yamlTrueLiteral = "true"
    static let yamlYesLiteral = "yes"
    static let yamlFalseLiteral = "false"
    static let yamlNoLiteral = "no"
    static let yamlBlockScalarIndicators: Set<String> = [">", ">-", "|", "|-"]
    static let yamlBracketChars = "[]"
    static let spaceIndentation = "  "
    static let tabIndentation = "\t"
    static let doubleQuote = "\""
    static let singleQuote = "'"
    static let commaChar: Character = ","
    static let spaceChar: Character = " "

    static let jsonKeyName = "name"
    static let jsonKeyTitle = "title"
    static let jsonKeyID = "id"
    static let jsonKeyEnabled = "enabled"
    static let jsonKeyDisabled = "disabled"
    static let jsonKeyHooks = "hooks"
    static let jsonKeyMatcher = "matcher"
    static let jsonKeyCommand = "command"
    static let jsonKeyTimeout = "timeout"
    static let jsonKeyMCPServers = "mcpServers"
    static let jsonKeyServers = "servers"
    static let jsonKeyURL = "url"
    static let jsonKeyServerURL = "serverUrl"
    static let jsonKeyArgs = "args"
    static let jsonKeyEnv = "env"

    static let envPlaceholderPrefix = "${"
    static let envPlaceholderSuffix = "}"
    static let dotExtensionSeparator = "."
}

/// Аккумулятор обнаруженных сущностей харнеса с дедупликацией канонических путей по категориям и детерминированной
/// сборкой снимка.
package struct WorkspaceHarnessCatalogAssembler: Sendable {
    package private(set) var collectedItems: [HarnessEntityDescriptor] = []
    private var seenCanonicalPathsByKind: [HarnessEntityKind: Set<String>] = [:]

    package init() {}

    /// Проверяет, что файл регулярен и читаем, вычисляет его канонический путь (с раскрытием симлинков)
    /// и регистрирует его в реестре дедупликации указанной категории. Возвращает `nil` при повторе или недоступности.
    package mutating func claimUniqueReadableFile(
        at fileURL: URL,
        kind: HarnessEntityKind,
        fileManager: FileManager = .default
    ) -> String? {
        guard Self.isRegularReadableFile(at: fileURL, fileManager: fileManager) else {
            return nil
        }
        let canonicalPath = fileURL.resolvingSymlinksInPath().standardizedFileURL.path
        var bucket = seenCanonicalPathsByKind[kind, default: []]
        guard bucket.insert(canonicalPath).inserted else {
            return nil
        }
        seenCanonicalPathsByKind[kind] = bucket
        return canonicalPath
    }

    package mutating func append(_ descriptor: HarnessEntityDescriptor) {
        collectedItems.append(descriptor)
    }

    package mutating func append(contentsOf descriptors: [HarnessEntityDescriptor]) {
        collectedItems.append(contentsOf: descriptors)
    }

    /// Возвращает финальный детерминированно отсортированный снимок каталога харнеса (`Local` перед `Global`),
    /// предварительно объединяя дубликаты MCP-серверов внутри каждого `scope` по доменному приоритету источников.
    package func buildSnapshot() -> HarnessCatalogSnapshot {
        let nonMCPItems = collectedItems.filter { $0.kind != .mcpServer }
        let mergedMCPItems = HarnessCatalogSnapshot.mergeMCPServers(collectedItems)
        return HarnessCatalogSnapshot(
            items: Self.sortDescriptorsDeterministically(nonMCPItems + mergedMCPItems)
        )
    }

    // MARK: - Детерминированная сортировка и метаданные плагинов

    /// Сортирует сущности по приоритету `Scope -> Kind -> LifecycleStage -> Title -> ID`.
    package static func sortDescriptorsDeterministically(
        _ items: [HarnessEntityDescriptor]
    ) -> [HarnessEntityDescriptor] {
        items.sorted { lhs, rhs in
            if lhs.scope.sortPriority != rhs.scope.sortPriority {
                return lhs.scope.sortPriority < rhs.scope.sortPriority
            }
            if lhs.kind.sortPriority != rhs.kind.sortPriority {
                return lhs.kind.sortPriority < rhs.kind.sortPriority
            }
            if case let (.hookEvent(lhsEvent, _, _, _, _), .hookEvent(rhsEvent, _, _, _, _)) = (
                   lhs.payload,
                   rhs.payload
               ),
               lhsEvent.lifecycleSortOrder != rhsEvent.lifecycleSortOrder {
                return lhsEvent.lifecycleSortOrder < rhsEvent.lifecycleSortOrder
            }
            let titleComparison = lhs.title.localizedStandardCompare(rhs.title)
            if titleComparison != .orderedSame {
                return titleComparison == .orderedAscending
            }
            return lhs.id < rhs.id
        }
    }

    /// Извлекает имя активного плагина из `plugin.json` или `.claude-plugin/plugin.json`.
    /// Возвращает `nil`, если плагин явно помечен отключённым (`"disabled": true` или `"enabled": false`).
    package static func resolveActivePluginName(
        at pluginDirURL: URL,
        fileManager: FileManager = .default
    ) -> String? {
        let candidateManifestURLs = [
            pluginDirURL.appendingPathComponent(SandboxTokens.pluginManifestFileName, isDirectory: false),
            pluginDirURL
                .appendingPathComponent(SandboxTokens.claudePluginFolderName, isDirectory: true)
                .appendingPathComponent(SandboxTokens.pluginManifestFileName, isDirectory: false)
        ]

        var resolvedManifestName: String?
        for manifestURL in candidateManifestURLs where fileManager.fileExists(atPath: manifestURL.path) {
            guard let data = try? Data(contentsOf: manifestURL),
                  let jsonObject = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
                continue
            }
            if isJSONEntryDisabled(jsonObject) {
                return nil
            }
            if let name = (jsonObject[HarnessParserTokens.jsonKeyName] as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines),
               !name.isEmpty {
                resolvedManifestName = name
            }
        }

        if let resolvedManifestName {
            return resolvedManifestName
        }

        let fallbackName = pluginDirURL.lastPathComponent
        if fallbackName == SandboxTokens.claudePluginFolderName {
            return pluginDirURL.deletingLastPathComponent().lastPathComponent
        }
        return fallbackName
    }

    /// Формирует человекочитаемый путь источника относительно базовой директории контура.
    package static func formatSourceDisplayPath(
        for fileURL: URL,
        baseURL: URL,
        prefix: String
    ) -> String {
        let standardizedFile = fileURL.standardizedFileURL.path
        let standardizedBase = baseURL.standardizedFileURL.path
        let basePrefix = standardizedBase.hasSuffix(SandboxTokens.pathSeparator)
            ? standardizedBase
            : "\(standardizedBase)\(SandboxTokens.pathSeparator)"

        let relativePart: String
        if standardizedFile.hasPrefix(basePrefix) {
            relativePart = String(standardizedFile.dropFirst(basePrefix.count))
        } else {
            let resolvedFile = fileURL.resolvingSymlinksInPath().standardizedFileURL.path
            let resolvedBase = baseURL.resolvingSymlinksInPath().standardizedFileURL.path
            let resolvedBasePrefix = resolvedBase.hasSuffix(SandboxTokens.pathSeparator)
                ? resolvedBase
                : "\(resolvedBase)\(SandboxTokens.pathSeparator)"
            if resolvedFile.hasPrefix(resolvedBasePrefix) {
                relativePart = String(resolvedFile.dropFirst(resolvedBasePrefix.count))
            } else {
                relativePart = fileURL.lastPathComponent
            }
        }

        if prefix.isEmpty {
            return relativePart
        }
        return "\(prefix)\(SandboxTokens.pathSeparator)\(relativePart)"
    }

    // MARK: - Файловые и синтаксические примитивы

    package static func isRegularReadableFile(
        at fileURL: URL,
        fileManager: FileManager = .default
    ) -> Bool {
        var isDirectory: ObjCBool = false
        // Безопасность: передаём указатель на локальную переменную ObjCBool в синхронный вызов FileManager.
        let exists = unsafe fileManager.fileExists(atPath: fileURL.path, isDirectory: &isDirectory)
        guard exists,
              !isDirectory.boolValue else {
            return false
        }
        return fileManager.isReadableFile(atPath: fileURL.path)
    }

    package static func listChildDirectories(
        in directoryURL: URL,
        fileManager: FileManager = .default
    ) -> [URL] {
        var isDirectory: ObjCBool = false
        // Безопасность: передаём указатель на локальную переменную ObjCBool в синхронный вызов FileManager.
        let exists = unsafe fileManager.fileExists(atPath: directoryURL.path, isDirectory: &isDirectory)
        guard exists,
              isDirectory.boolValue,
              let contents = try? fileManager.contentsOfDirectory(
                  at: directoryURL,
                  includingPropertiesForKeys: [.isDirectoryKey],
                  options: [.skipsHiddenFiles]
              ) else {
            return []
        }

        return contents
            .filter { url in
                var childIsDir: ObjCBool = false
                // Безопасность: передаём указатель на локальную переменную ObjCBool в синхронный вызов FileManager.
                return unsafe fileManager.fileExists(atPath: url.path, isDirectory: &childIsDir)
                    && childIsDir.boolValue
            }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    package static func listChildFiles(
        in directoryURL: URL,
        matchingExtension fileExtension: String?,
        fileManager: FileManager = .default
    ) -> [URL] {
        var isDirectory: ObjCBool = false
        // Безопасность: передаём указатель на локальную переменную ObjCBool в синхронный вызов FileManager.
        let exists = unsafe fileManager.fileExists(atPath: directoryURL.path, isDirectory: &isDirectory)
        guard exists,
              isDirectory.boolValue,
              let contents = try? fileManager.contentsOfDirectory(
                  at: directoryURL,
                  includingPropertiesForKeys: [.isRegularFileKey],
                  options: [.skipsHiddenFiles]
              ) else {
            return []
        }

        return contents
            .filter { url in
                guard isRegularReadableFile(at: url, fileManager: fileManager) else {
                    return false
                }
                if let fileExtension {
                    return url.pathExtension.lowercased() == fileExtension.lowercased()
                }
                return true
            }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    static func isJSONEntryDisabled(_ dictionary: [String: Any]) -> Bool {
        if let disabled = dictionary[HarnessParserTokens.jsonKeyDisabled] as? Bool, disabled {
            return true
        }
        if let enabled = dictionary[HarnessParserTokens.jsonKeyEnabled] as? Bool, !enabled {
            return true
        }
        return false
    }

    static func parseIntegerValue(_ rawValue: Any?) -> Int? {
        if let numberValue = rawValue as? NSNumber {
            if CFGetTypeID(numberValue) == CFBooleanGetTypeID() {
                return nil
            }
            return numberValue.intValue
        }
        if let intValue = rawValue as? Int {
            return intValue
        }
        if let stringValue = rawValue as? String,
           let parsed = Int(stringValue.trimmingCharacters(in: .whitespacesAndNewlines)) {
            return parsed
        }
        return nil
    }

    static func stripSurroundingQuotes(from text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= HarnessParserTokens.minimumQuotedLength else {
            return trimmed
        }
        if (trimmed.hasPrefix(HarnessParserTokens.doubleQuote) && trimmed.hasSuffix(HarnessParserTokens.doubleQuote))
            ||
            (trimmed.hasPrefix(HarnessParserTokens.singleQuote) && trimmed
                .hasSuffix(HarnessParserTokens.singleQuote)) {
            return String(trimmed.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return trimmed
    }
}
