//
//  MCPProgressiveDisclosureCompiler.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/MCP/Adapters
//  Компилятор прогрессивного раскрытия MCP-инструментов: Eager (<=20) vs Lazy (>20) и когнитивная изоляция узлов [THK] и [DEC] (SDD AC-5, AC-6 / SRP / Sendable / Zero Magic)
//

import Foundation

/// Результат компиляции MCP-инструментов в контекст LLM-агента.
nonisolated public struct MCPProgressiveDisclosureResult: Sendable, Equatable {
    public let tools: [AgentToolDefinition]
    public let availableToolsXML: String?
    public let isLazyMode: Bool

    /// Алиас для аппендикса системного промпта со списком инструментов (`<available_mcp_tools>`).
    public var systemPromptCatalogAppendix: String? {
        availableToolsXML
    }

    public init(
        tools: [AgentToolDefinition],
        availableToolsXML: String? = nil,
        isLazyMode: Bool = false
    ) {
        self.tools = tools
        self.availableToolsXML = availableToolsXML
        self.isLazyMode = isLazyMode
    }

    public static let empty = MCPProgressiveDisclosureResult(tools: [], availableToolsXML: nil, isLazyMode: false)
}

/// Компилятор набора инструментов с поддержкой прогрессивного раскрытия и правил безопасности когнитивного графа (`AC-5`, `AC-6`).
nonisolated public struct MCPProgressiveDisclosureCompiler: Sendable {
    private enum Tokens {
        static let indent = "  "
        static let toolTagOpen = "<tool"
        static let toolTagClose = "</tool>"
        static let serverIDAttr = "server_id"
        static let toolNameAttr = "tool_name"
        static let readOnlyAttr = "read_only"
        static let trueValue = "true"
        static let falseValue = "false"
        static let amp = "&amp;"
        static let lt = "&lt;"
        static let gt = "&gt;"
    }

    private let schemaAdapter: MCPToolSchemaAdapter

    public init(schemaAdapter: MCPToolSchemaAdapter = MCPToolSchemaAdapter()) {
        self.schemaAdapter = schemaAdapter
    }

    /// Компилирует активные инструменты подключённых MCP-серверов в зависимости от когнитивного узла и порога `SandboxTokens.mcpEagerToolsLimit`.
    public func compileTools(
        from snapshots: [MCPServerSessionSnapshot],
        boundServerNames: [String],
        moduleKind: AgentModelModuleKind?,
        isExecutionModuleActive: Bool
    ) -> MCPProgressiveDisclosureResult {
        // [DEC] узел полностью изолирован от инструментов MCP (AC-5)
        if moduleKind == .decision {
            return .empty
        }

        guard !boundServerNames.isEmpty else {
            return .empty
        }

        let boundSet = Set(boundServerNames.map { $0.lowercased() })
        let activeSnapshots = snapshots.filter { snapshot in
            boundSet.contains(snapshot.serverID.lowercased())
                || boundSet.contains(snapshot.serverTitle.lowercased())
        }

        let allDiscoveredTools = activeSnapshots.flatMap(\.discoveredTools)
        guard !allDiscoveredTools.isEmpty else {
            return .empty
        }

        // Фильтрация для узла [THK] при активном модуле [EXC] (AC-5)
        let candidateTools: [MCPDiscoveredToolDescriptor]
        if moduleKind == .thinking && isExecutionModuleActive {
            candidateTools = allDiscoveredTools.filter(\.annotations.isAllowedInThinkingWhenExecutionActive)
        } else {
            candidateTools = allDiscoveredTools
        }

        guard !candidateTools.isEmpty else {
            return .empty
        }

        // Прогрессивное раскрытие: Eager (<= 20) vs Lazy (> 20) (AC-6)
        if candidateTools.count <= SandboxTokens.mcpEagerToolsLimit {
            let directTools = candidateTools.map { schemaAdapter.convert(descriptor: $0) }
            return MCPProgressiveDisclosureResult(
                tools: directTools,
                availableToolsXML: nil,
                isLazyMode: false
            )
        } else {
            let bridgeTool = schemaAdapter.makeLazyBridgeToolDefinition()
            let searchTool = schemaAdapter.makeSearchMCPToolsDefinition()
            let xml = formatAvailableToolsXML(from: candidateTools)
            return MCPProgressiveDisclosureResult(
                tools: [bridgeTool, searchTool],
                availableToolsXML: xml,
                isLazyMode: true
            )
        }
    }

    /// Удобный вызов с именованным параметром `isExecutionNodeActive`.
    public func compileTools(
        from snapshots: [MCPServerSessionSnapshot],
        boundServerNames: [String],
        moduleKind: AgentModelModuleKind?,
        isExecutionNodeActive: Bool
    ) -> MCPProgressiveDisclosureResult {
        compileTools(
            from: snapshots,
            boundServerNames: boundServerNames,
            moduleKind: moduleKind,
            isExecutionModuleActive: isExecutionNodeActive
        )
    }

    /// Выполняет локальный поиск дескрипторов инструментов по ключевому слову и опциональному фильтру сервера (`search_mcp_tools` — `AC-6`).
    public func executeSearchMCPTools(
        query: String,
        serverID: String? = nil,
        in snapshots: [MCPServerSessionSnapshot]
    ) -> [MCPDiscoveredToolDescriptor] {
        let allTools = snapshots.flatMap(\.discoveredTools)
        let normalizedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        return allTools.filter { tool in
            if let serverID, !serverID.isEmpty,
               tool.serverID.caseInsensitiveCompare(serverID) != .orderedSame {
                return false
            }
            if normalizedQuery.isEmpty {
                return true
            }
            return tool.toolName.lowercased().contains(normalizedQuery)
                || tool.description.lowercased().contains(normalizedQuery)
        }
    }

    /// Выполняет поиск инструментов и возвращает сериализованный JSON-список определений.
    public func executeSearchMCPToolsJSON(
        query: String,
        serverID: String? = nil,
        in snapshots: [MCPServerSessionSnapshot]
    ) -> String {
        let matched = executeSearchMCPTools(query: query, serverID: serverID, in: snapshots)
        let definitions = matched.map { schemaAdapter.convert(descriptor: $0) }
        guard let data = try? JSONEncoder().encode(definitions),
              let json = String(data: data, encoding: .utf8) else {
            return "[]"
        }
        return json
    }

    // MARK: - Форматирование компактного XML для системного промпта

    private func formatAvailableToolsXML(from tools: [MCPDiscoveredToolDescriptor]) -> String {
        var lines: [String] = []
        lines.append("<\(MCPDomainTokens.availableMCPToolsXMLTag)>")

        for tool in tools {
            let readOnly = tool.annotations.readOnlyHint ? Tokens.trueValue : Tokens.falseValue
            let escapedDesc = tool.description
                .replacingOccurrences(of: "&", with: Tokens.amp)
                .replacingOccurrences(of: "<", with: Tokens.lt)
                .replacingOccurrences(of: ">", with: Tokens.gt)
                .trimmingCharacters(in: .whitespacesAndNewlines)

            let toolLine = "\(Tokens.indent)\(Tokens.toolTagOpen) \(Tokens.serverIDAttr)=\"\(tool.serverID)\" \(Tokens.toolNameAttr)=\"\(tool.toolName)\" \(Tokens.readOnlyAttr)=\"\(readOnly)\">\(escapedDesc)\(Tokens.toolTagClose)"
            lines.append(toolLine)
        }

        lines.append("</\(MCPDomainTokens.availableMCPToolsXMLTag)>")
        return lines.joined(separator: "\n")
    }
}
