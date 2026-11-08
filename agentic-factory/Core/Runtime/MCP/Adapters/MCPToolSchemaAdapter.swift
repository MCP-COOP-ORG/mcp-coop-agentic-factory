//
//  MCPToolSchemaAdapter.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/MCP/Adapters
//  Адаптер трансляции схем MCP-инструментов (modelcontextprotocol/swift-sdk) в формат AgentToolDefinition и генерация описания call_mcp_tool (SDD AC-5, AC-6 / SRP / Sendable / Zero Magic)
//

import Foundation
import MCP

/// Профиль безопасности и мутаций MCP-инструмента по стандарту AAIF ToolAnnotations (`AC-5`).
nonisolated public enum MCPToolSafetyProfile: String, Codable, Sendable, Equatable, Hashable {
    case readOnlySafe, destructive, writeMutating
}

/// Транслятор схем MCP-инструментов в формат деклараций рантайма кодинг-агента (`AC-5`, `AC-6`).
nonisolated public struct MCPToolSchemaAdapter: Sendable {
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

    public init() {}

    /// Формирует полное имя инструмента с префиксом `mcp__<serverID>__<toolName>` (`AC-6`).
    public static func namespacedToolName(serverID: String, toolName: String) -> String {
        MCPDomainTokens.makeNamespacedToolName(serverSlug: serverID, toolName: toolName)
    }

    /// Разбирает полное имя инструмента вида `mcp__<serverID>__<toolName>` на компоненты.
    public static func parseNamespacedToolName(_ namespacedName: String) -> (serverID: String, toolName: String)? {
        guard namespacedName.hasPrefix(MCPDomainTokens.toolNamePrefix) else { return nil }
        let stripped = String(namespacedName.dropFirst(MCPDomainTokens.toolNamePrefix.count))
        let parts = stripped.components(separatedBy: MCPDomainTokens.toolNameSeparator)
        guard parts.count >= 2 else { return nil }
        return (parts[0], parts.dropFirst().joined(separator: MCPDomainTokens.toolNameSeparator))
    }

    /// Классифицирует профиль безопасности инструмента по аннотациям (`AC-5`).
    public static func classifySafetyProfile(annotations: MCPToolAnnotationHints) -> MCPToolSafetyProfile {
        if annotations.destructiveHint { return .destructive }
        if annotations.readOnlyHint { return .readOnlySafe }
        return .writeMutating
    }

    /// Классифицирует профиль безопасности по отдельным флагам аннотаций.
    public static func classifySafetyProfile(
        readOnlyHint: Bool? = nil,
        destructiveHint: Bool? = nil
    ) -> MCPToolSafetyProfile {
        classifySafetyProfile(annotations: MCPToolAnnotationHints(
            readOnlyHint: readOnlyHint ?? false,
            destructiveHint: destructiveHint ?? false
        ))
    }

    /// Конвертирует обнаруженный дескриптор MCP-инструмента в исполняемую декларацию `AgentToolDefinition`.
    public func convert(descriptor: MCPDiscoveredToolDescriptor) -> AgentToolDefinition {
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
            requiredParameters: required
        )
    }

    /// Конвертирует SDK-структуру `MCP.Tool` в нормализованный дескриптор `MCPDiscoveredToolDescriptor`.
    public func makeDiscoveredDescriptor(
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
            serverID: serverID, serverTitle: serverTitle, toolName: tool.name,
            description: tool.description ?? tool.name, inputSchemaJSON: schemaJSON, annotations: hints
        )
    }

    /// Создаёт декларацию ленивого мостового инструмента `call_mcp_tool` (`AC-6`).
    public func makeLazyBridgeToolDefinition() -> AgentToolDefinition {
        AgentToolDefinition(
            name: MCPDomainTokens.lazyBridgeToolName,
            description: Tokens.lazyBridgeDescription,
            properties: [
                AgentToolParameterProperty(name: MCPDomainTokens.lazyBridgeServerIDParam, type: AgentToolTokens.stringSchemaType, description: Tokens.paramServerIDDesc),
                AgentToolParameterProperty(name: MCPDomainTokens.lazyBridgeToolNameParam, type: AgentToolTokens.stringSchemaType, description: Tokens.paramToolNameDesc),
                AgentToolParameterProperty(name: MCPDomainTokens.lazyBridgeArgumentsJSONParam, type: AgentToolTokens.stringSchemaType, description: Tokens.paramArgumentsJSONDesc)
            ],
            requiredParameters: [
                MCPDomainTokens.lazyBridgeServerIDParam,
                MCPDomainTokens.lazyBridgeToolNameParam,
                MCPDomainTokens.lazyBridgeArgumentsJSONParam
            ]
        )
    }

    /// Создаёт декларацию инструмента поиска MCP-инструментов `search_mcp_tools` (`AC-6`).
    public func makeSearchMCPToolsDefinition() -> AgentToolDefinition {
        AgentToolDefinition(
            name: MCPDomainTokens.searchToolsName,
            description: Tokens.searchToolsDescription,
            properties: [
                AgentToolParameterProperty(name: MCPDomainTokens.searchQueryParam, type: AgentToolTokens.stringSchemaType, description: Tokens.paramQueryDesc),
                AgentToolParameterProperty(name: MCPDomainTokens.lazyBridgeServerIDParam, type: AgentToolTokens.stringSchemaType, description: Tokens.paramServerIDDesc)
            ],
            requiredParameters: [MCPDomainTokens.searchQueryParam]
        )
    }

    // MARK: - Приватные методы парсинга схем

    private func formatToolDescription(baseDescription: String, fallbackName: String, annotations: MCPToolAnnotationHints) -> String {
        let trimmed = baseDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolved = trimmed.isEmpty ? fallbackName : trimmed
        if annotations.destructiveHint { return "\(Tokens.destructiveBadgePrefix)\(resolved)" }
        if annotations.readOnlyHint { return "\(Tokens.readOnlyBadgePrefix)\(resolved)" }
        return resolved
    }

    private func parseSchemaParameters(from schemaJSON: String) -> (properties: [AgentToolParameterProperty], required: [String]) {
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
            properties.append(AgentToolParameterProperty(name: propName, type: type, description: description))
        }
        return (properties, required)
    }
}
