// ABOUTME: EngineRuntime/MCP/MCPToolSchemaAdapter.swift
// ROLE: Транслятор схем MCP-инструментов и аннотаций AAIF в формат AgentToolDefinition.
// BOUNDARIES: Строгий internal import MCP; метод конвертации из MCP.Tool имеет только internal-видимость.
// CONTEXT: Модуль EngineRuntime (MCP) пакета AgenticFactoryKit.

package import Domain
internal import MCP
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
    }

    package init() {}

    /// Формирует полное имя инструмента с пространством имён `mcp__<serverID>__<toolName>`.
    // periphery:ignore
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
    // periphery:ignore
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

    /// Определяет, разрешён ли вызов MCP-инструмента в узле `[THK]` при активном модуле `[EXC]`.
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

    /// Внутренняя адаптация структуры `MCP.Tool` в доменный `MCPDiscoveredToolDescriptor` (без утечки SDK наружу).
    func makeDiscoveredDescriptor(
        from tool: MCP.Tool,
        serverID: String,
        serverTitle: String
    ) -> MCPDiscoveredToolDescriptor {
        let schemaJSON = (try? JSONEncoder().encode(tool.inputSchema))
            .flatMap { String(data: $0, encoding: .utf8) } ?? AgentToolTokens.emptyJSONObject
        let hints = MCPToolAnnotationHints(
            readOnlyHint: tool.annotations.readOnlyHint ?? false,
            destructiveHint: tool.annotations.destructiveHint ?? false,
            idempotentHint: tool.annotations.idempotentHint ?? false,
            openWorldHint: tool.annotations.openWorldHint ?? true
        )
        return MCPDiscoveredToolDescriptor(
            serverID: serverID,
            serverTitle: serverTitle,
            toolName: tool.name,
            description: tool.description ?? tool.name,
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
        let trimmed = baseDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolved = trimmed.isEmpty ? fallbackName : trimmed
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
            let description = (propDict[AgentToolTokens.schemaDescriptionKey] as? String) ?? ""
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
