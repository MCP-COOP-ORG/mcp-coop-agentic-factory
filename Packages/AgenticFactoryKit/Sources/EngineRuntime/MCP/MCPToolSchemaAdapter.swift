// ABOUTME: EngineRuntime/MCP/MCPToolSchemaAdapter.swift
// ROLE: Транслятор схем MCP-инструментов и аннотаций AAIF в AgentToolDefinition с санитизацией описаний и SHA-256 хешированием.
// BOUNDARIES: Строгий internal import MCP; адаптация MCP.Tool инкапсулирована на internal-уровне без утечки типов SDK наружу.
// CONTEXT: Питает MCPProgressiveDisclosureCompiler и MCPSessionPool+Hardening для классификации безопасности, ленивых мостов и защиты от rug-pull атак.

package import Domain
internal import MCP
import CommonFoundation
import Foundation

/// Профиль безопасности и мутаций MCP-инструмента по стандарту AAIF `ToolAnnotations`.
package enum MCPToolSafetyProfile: String, Codable, Sendable, Equatable, Hashable {
    case readOnlySafe
    case destructive
    case writeMutating
}

/// Транслятор схем MCP-инструментов в формат деклараций рантайма кодинг-агента.
package struct MCPToolSchemaAdapter: Sendable {
    private enum Tokens {
        static let readOnlyBadgePrefix = "\(MCPDomainTokens.readOnlyBadge) "
        static let destructiveBadgePrefix = "\(MCPDomainTokens.destructiveBadge) "
        static let lazyBridgeDescription = "Invokes a tool on a connected MCP server/connector by server ID and tool name."
        static let searchToolsDescription = "Search available MCP tools across connected servers by query keyword and optional server_id."
        static let paramServerIDDesc = "Unique identifier or title of the target MCP server."
        static let paramToolNameDesc = "Name of the target tool to execute on the MCP server."
        static let paramArgumentsJSONDesc = "JSON object string containing key-value arguments for the tool."
        static let paramQueryDesc = "Keyword query to filter available MCP tools."
        static let injectionTagTokens: [String] = [
            "<system>", "</system>",
            "<instructions>", "</instructions>",
            "<developer>", "</developer>",
            "<assistant>", "</assistant>",
            "<tool_override>", "</tool_override>",
            "<prompt>", "</prompt>",
            "[system]", "[/system]",
            "[inst]", "[/inst]"
        ]
        static let canonicalFieldSeparator = "\u{0}"
        static let allowedControlWhitespaces = CharacterSet(charactersIn: "\n\t")
    }

    package init() {}

    /// Формирует полное имя инструмента с пространством имён `mcp__<serverID>__<toolName>`.
    package static func namespacedToolName(serverID: String, toolName: String) -> String {
        MCPDomainTokens.makeNamespacedToolName(serverSlug: serverID, toolName: toolName)
    }

    /// Разбирает полное имя инструмента вида `mcp__<serverID>__<toolName>` на компоненты.
    package static func parseNamespacedToolName(_ namespacedName: String) -> (serverID: String, toolName: String)? {
        guard namespacedName.hasPrefix(MCPDomainTokens.toolNamePrefix) else { return nil }
        let stripped = String(namespacedName.dropFirst(MCPDomainTokens.toolNamePrefix.count))
        let parts = stripped.components(separatedBy: MCPDomainTokens.toolNameSeparator)
        guard parts.count >= 2, !parts[0].isEmpty else { return nil }
        let toolName = parts.dropFirst().joined(separator: MCPDomainTokens.toolNameSeparator)
        guard !toolName.isEmpty else { return nil }
        return (parts[0], toolName)
    }

    /// Классифицирует профиль безопасности инструмента по доменным аннотациям AAIF.
    package static func classifySafetyProfile(annotations: MCPToolAnnotationHints) -> MCPToolSafetyProfile {
        if annotations.destructiveHint {
            return .destructive
        }
        if annotations.readOnlyHint {
            return .readOnlySafe
        }
        return .writeMutating
    }

    /// Классифицирует профиль безопасности по отдельным флагам аннотаций.
    package static func classifySafetyProfile(
        // swiftlint:disable:next discouraged_optional_boolean
        readOnlyHint: Bool? = nil,
        // swiftlint:disable:next discouraged_optional_boolean
        destructiveHint: Bool? = nil
    ) -> MCPToolSafetyProfile {
        classifySafetyProfile(annotations: MCPToolAnnotationHints(
            readOnlyHint: readOnlyHint ?? false,
            destructiveHint: destructiveHint ?? false
        ))
    }

    /// Определяет, разрешён ли вызов MCP-инструмента в узле `Think` при активном модуле `Execute`.
    package static func isAllowedInThinkingWhenExecutionActive(_ annotations: MCPToolAnnotationHints) -> Bool {
        classifySafetyProfile(annotations: annotations) == .readOnlySafe
    }

    /// Конвертирует доменный дескриптор обнаруженного MCP-инструмента в `AgentToolDefinition`.
    package func convert(descriptor: MCPDiscoveredToolDescriptor) -> AgentToolDefinition {
        let (properties, required) = parseSchemaParameters(from: descriptor.inputSchemaJSON)
        let formattedDescription = formatToolDescription(
            baseDescription: descriptor.description,
            fallbackName: descriptor.toolName,
            annotations: descriptor.annotations
        )
        return AgentToolDefinition(
            name: descriptor.namespacedToolName,
            description: formattedDescription,
            properties: properties,
            requiredParameters: required,
            annotations: descriptor.annotations
        )
    }

    /// Санитизирует описание MCP-инструмента или параметра от управляющих символов и prompt-injection тегов.
    package static func sanitizeDescription(_ rawDescription: String, maxLength: Int) -> String {
        let forbiddenControls = CharacterSet.controlCharacters.subtracting(Tokens.allowedControlWhitespaces)
        let withoutControls = String(
            rawDescription.unicodeScalars.filter { !forbiddenControls.contains($0) }
        )
        var sanitized = withoutControls
        var previous: String
        repeat {
            previous = sanitized
            for tag in Tokens.injectionTagTokens {
                sanitized = sanitized.replacingOccurrences(of: tag, with: "", options: .caseInsensitive)
            }
        } while sanitized != previous
        let trimmed = sanitized.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > maxLength else {
            return trimmed
        }
        return String(trimmed.prefix(maxLength))
    }

    /// Вычисляет канонический SHA-256 отпечаток каталога схем MCP-инструментов для защиты от rug-pull атак.
    package static func computeToolsSchemaHash(for descriptors: [MCPDiscoveredToolDescriptor]) -> String {
        let sorted = descriptors.sorted { lhs, rhs in
            if lhs.toolName != rhs.toolName {
                return lhs.toolName < rhs.toolName
            }
            return lhs.namespacedToolName < rhs.namespacedToolName
        }
        let payload = sorted.map { tool in
            [
                tool.toolName,
                tool.description,
                canonicalizedSchemaJSON(tool.inputSchemaJSON),
                "\(tool.annotations.readOnlyHint):\(tool.annotations.destructiveHint):\(tool.annotations.idempotentHint):\(tool.annotations.openWorldHint)"
            ].joined(separator: Tokens.canonicalFieldSeparator)
        }.joined(separator: AgentToolTokens.newlineString)
        return SHA256Digest.hex(for: payload)
    }

    private static func canonicalizedSchemaJSON(_ rawJSON: String) -> String {
        guard let data = rawJSON.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data),
              JSONSerialization.isValidJSONObject(object),
              let sortedData = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]),
              let canonical = String(data: sortedData, encoding: .utf8) else {
            return rawJSON
        }
        return canonical
    }

    /// Внутренняя адаптация структуры `MCP.Tool` в доменный `MCPDiscoveredToolDescriptor` (без утечки SDK наружу).
    func makeDiscoveredDescriptor(
        from tool: MCP.Tool,
        serverID: String,
        serverTitle: String
    ) -> MCPDiscoveredToolDescriptor {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let schemaJSON = (try? encoder.encode(tool.inputSchema))
            .flatMap { String(data: $0, encoding: .utf8) } ?? AgentToolTokens.emptyJSONObject
        let hints = MCPToolAnnotationHints(
            readOnlyHint: tool.annotations.readOnlyHint ?? false,
            destructiveHint: tool.annotations.destructiveHint ?? false,
            idempotentHint: tool.annotations.idempotentHint ?? false,
            openWorldHint: tool.annotations.openWorldHint ?? true
        )
        let sanitizedDescription = Self.sanitizeDescription(
            tool.description ?? tool.name,
            maxLength: AgentToolTokens.mcpMaxToolDescriptionCharacters
        )
        return MCPDiscoveredToolDescriptor(
            serverID: serverID,
            serverTitle: serverTitle,
            toolName: tool.name,
            description: sanitizedDescription.isEmpty ? tool.name : sanitizedDescription,
            inputSchemaJSON: schemaJSON,
            annotations: hints
        )
    }

    /// Создаёт декларацию ленивого мостового инструмента `call_mcp_tool`.
    package func makeLazyBridgeToolDefinition() -> AgentToolDefinition {
        AgentToolDefinition(
            name: MCPDomainTokens.lazyBridgeToolName,
            description: Tokens.lazyBridgeDescription,
            properties: [
                AgentToolParameterProperty(
                    name: MCPDomainTokens.lazyBridgeServerIDParam,
                    type: AgentToolTokens.stringSchemaType,
                    description: Tokens.paramServerIDDesc
                ),
                AgentToolParameterProperty(
                    name: MCPDomainTokens.lazyBridgeToolNameParam,
                    type: AgentToolTokens.stringSchemaType,
                    description: Tokens.paramToolNameDesc
                ),
                AgentToolParameterProperty(
                    name: MCPDomainTokens.lazyBridgeArgumentsJSONParam,
                    type: AgentToolTokens.stringSchemaType,
                    description: Tokens.paramArgumentsJSONDesc
                )
            ],
            requiredParameters: [
                MCPDomainTokens.lazyBridgeServerIDParam,
                MCPDomainTokens.lazyBridgeToolNameParam,
                MCPDomainTokens.lazyBridgeArgumentsJSONParam
            ]
        )
    }

    /// Создаёт декларацию инструмента поиска `search_mcp_tools` для режима Progressive Disclosure.
    package func makeSearchMCPToolsDefinition() -> AgentToolDefinition {
        AgentToolDefinition(
            name: MCPDomainTokens.searchToolsName,
            description: Tokens.searchToolsDescription,
            properties: [
                AgentToolParameterProperty(
                    name: MCPDomainTokens.searchQueryParam,
                    type: AgentToolTokens.stringSchemaType,
                    description: Tokens.paramQueryDesc
                ),
                AgentToolParameterProperty(
                    name: MCPDomainTokens.lazyBridgeServerIDParam,
                    type: AgentToolTokens.stringSchemaType,
                    description: Tokens.paramServerIDDesc
                )
            ],
            requiredParameters: [MCPDomainTokens.searchQueryParam]
        )
    }

    private func formatToolDescription(
        baseDescription: String,
        fallbackName: String,
        annotations: MCPToolAnnotationHints
    ) -> String {
        let sanitized = Self.sanitizeDescription(
            baseDescription,
            maxLength: AgentToolTokens.mcpMaxToolDescriptionCharacters
        )
        let resolved = sanitized.isEmpty ? fallbackName : sanitized
        if annotations.destructiveHint {
            return "\(Tokens.destructiveBadgePrefix)\(resolved)"
        }
        if annotations.readOnlyHint {
            return "\(Tokens.readOnlyBadgePrefix)\(resolved)"
        }
        return resolved
    }

    private func parseSchemaParameters(
        from schemaJSON: String
    ) -> (properties: [AgentToolParameterProperty], required: [String]) {
        guard let data = schemaJSON.data(using: .utf8),
              let dict = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return ([], [])
        }
        let rawProperties = (dict[AgentToolTokens.schemaPropertiesKey] as? [String: Any]) ?? [:]
        let required = (dict[AgentToolTokens.schemaRequiredKey] as? [String]) ?? []

        var properties: [AgentToolParameterProperty] = []
        for propName in rawProperties.keys.sorted() {
            guard let propDict = rawProperties[propName] as? [String: Any] else { continue }
            let type = (propDict[AgentToolTokens.schemaTypeKey] as? String) ?? AgentToolTokens.stringSchemaType
            let rawDescription = (propDict[AgentToolTokens.schemaDescriptionKey] as? String) ?? ""
            let description = Self.sanitizeDescription(
                rawDescription,
                maxLength: AgentToolTokens.mcpMaxParameterDescriptionCharacters
            )
            let enumValues = propDict[AgentToolTokens.schemaEnumKey] as? [String]
            properties.append(
                AgentToolParameterProperty(
                    name: propName,
                    type: type,
                    description: description,
                    enumValues: enumValues
                )
            )
        }
        return (properties, required)
    }
}
