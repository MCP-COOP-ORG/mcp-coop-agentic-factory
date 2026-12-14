// ABOUTME: EngineRuntime/MCP/MCPProgressiveDisclosureCompiler.swift
// ROLE: Компилятор прогрессивного раскрытия MCP-инструментов (Eager vs Lazy) с когнитивной изоляцией узлов Think и Decide.
// BOUNDARIES: Чистая nonisolated-структура на доменных моделях без импорта SDK MCP, сетевого/файлового I/O и SwiftUI.
// CONTEXT: Взаимодействует с MCPToolSchemaAdapter и раннерами выполнения для сборки активных деклараций и поиска через search_mcp_tools.

package import Domain
import EngineSandbox
import Foundation

/// Результат компиляции набора MCP-инструментов в контекст хода LLM-агента.
package struct MCPProgressiveDisclosureResult: Sendable, Equatable {
    package let tools: [AgentToolDefinition]
    package let availableToolsXML: String?
    package let isLazyMode: Bool

    package init(
        tools: [AgentToolDefinition],
        availableToolsXML: String? = nil,
        isLazyMode: Bool = false
    ) {
        self.tools = tools
        self.availableToolsXML = availableToolsXML
        self.isLazyMode = isLazyMode
    }

    package static let empty = MCPProgressiveDisclosureResult(
        tools: [],
        availableToolsXML: nil,
        isLazyMode: false
    )
}

/// Компилятор набора инструментов с поддержкой Progressive Disclosure и правил когнитивного графа.
package struct MCPProgressiveDisclosureCompiler: Sendable {
    private enum Tokens {
        static let indent = "  "
        static let toolTagOpen = "<tool"
        static let toolTagClose = "</tool>"
        static let serverIDAttr = "server_id"
        static let toolNameAttr = "tool_name"
        static let readOnlyAttr = "read_only"
        static let emptyJSONArray = "[]"
        static let xmlOpenPrefix = "<"
        static let xmlClosePrefix = "</"
        static let xmlTagSuffix = ">"
        static let attrEqualsQuote = "=\""
        static let attrClosingQuote = "\""
    }

    private let schemaAdapter: MCPToolSchemaAdapter
    private let eagerToolsLimit: Int

    package init(
        schemaAdapter: MCPToolSchemaAdapter = MCPToolSchemaAdapter(),
        eagerToolsLimit: Int = SandboxTokens.mcpEagerToolsLimit
    ) {
        self.schemaAdapter = schemaAdapter
        self.eagerToolsLimit = eagerToolsLimit
    }

    /// Компилирует активные инструменты подключённых MCP-серверов в зависимости от когнитивного узла и лимита Eager.
    package func compileTools(
        from snapshots: [MCPServerSessionSnapshot],
        boundServerNames: [String],
        moduleKind: AgentModelModuleKind?,
        isExecutionModuleActive: Bool
    ) -> MCPProgressiveDisclosureResult {
        if moduleKind == .decision {
            return .empty
        }

        guard !boundServerNames.isEmpty else {
            return .empty
        }

        let boundSet = Set(boundServerNames.map { $0.lowercased() })
        let matchedSnapshots = snapshots.filter { snapshot in
            boundSet.contains(snapshot.serverID.lowercased())
                || boundSet.contains(snapshot.serverTitle.lowercased())
        }
        let activeSnapshots = HarnessCatalogSnapshot.resolveLocalOverridesGlobal(
            matchedSnapshots,
            scope: \.scope,
            title: \.serverTitle
        )

        let allDiscoveredTools = activeSnapshots.flatMap(\.discoveredTools)
        guard !allDiscoveredTools.isEmpty else {
            return .empty
        }

        let candidateTools: [MCPDiscoveredToolDescriptor] = if moduleKind == .thinking, isExecutionModuleActive {
            allDiscoveredTools.filter {
                MCPToolSchemaAdapter.isAllowedInThinkingWhenExecutionActive($0.annotations)
            }
        } else {
            allDiscoveredTools
        }

        guard !candidateTools.isEmpty else {
            return .empty
        }

        if candidateTools.count <= eagerToolsLimit {
            let directTools = candidateTools.map { schemaAdapter.convert(descriptor: $0) }
            return MCPProgressiveDisclosureResult(
                tools: directTools,
                availableToolsXML: nil,
                isLazyMode: false
            )
        }

        let bridgeTool = schemaAdapter.makeLazyBridgeToolDefinition()
        let searchTool = schemaAdapter.makeSearchMCPToolsDefinition()
        let xml = formatAvailableToolsXML(from: candidateTools)
        return MCPProgressiveDisclosureResult(
            tools: [bridgeTool, searchTool],
            availableToolsXML: xml,
            isLazyMode: true
        )
    }

    /// Выполняет локальный поиск дескрипторов инструментов по ключевому слову и опциональному серверу.
    package func executeSearchMCPTools(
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

    /// Выполняет поиск инструментов и возвращает сериализованный JSON-массив `AgentToolDefinition`.
    package func executeSearchMCPToolsJSON(
        query: String,
        serverID: String? = nil,
        in snapshots: [MCPServerSessionSnapshot]
    ) -> String {
        let matched = executeSearchMCPTools(query: query, serverID: serverID, in: snapshots)
        let definitions = matched.map { schemaAdapter.convert(descriptor: $0) }
        guard let data = try? JSONEncoder().encode(definitions),
              let json = String(data: data, encoding: .utf8) else {
            return Tokens.emptyJSONArray
        }
        return json
    }

    private func formatAvailableToolsXML(from tools: [MCPDiscoveredToolDescriptor]) -> String {
        var lines = [
            "\(Tokens.xmlOpenPrefix)\(MCPDomainTokens.availableMCPToolsXMLTag)\(Tokens.xmlTagSuffix)"
        ]

        for tool in tools {
            let readOnly = tool.annotations.readOnlyHint
                ? SandboxTokens.booleanTrueLiteral
                : SandboxTokens.booleanFalseLiteral
            let escapedServerID = HarnessTokens.escapeXML(tool.serverID)
            let escapedToolName = HarnessTokens.escapeXML(tool.toolName)
            let sanitizedDescription = MCPToolSchemaAdapter.sanitizeDescription(
                tool.description,
                maxLength: AgentToolTokens.mcpMaxToolDescriptionCharacters
            )
            let escapedDesc = HarnessTokens.escapeXML(sanitizedDescription)

            let toolLine = "\(Tokens.indent)\(Tokens.toolTagOpen) "
                + "\(Tokens.serverIDAttr)\(Tokens.attrEqualsQuote)\(escapedServerID)\(Tokens.attrClosingQuote) "
                + "\(Tokens.toolNameAttr)\(Tokens.attrEqualsQuote)\(escapedToolName)\(Tokens.attrClosingQuote) "
                + "\(Tokens.readOnlyAttr)\(Tokens.attrEqualsQuote)\(readOnly)\(Tokens.attrClosingQuote)"
                + "\(Tokens.xmlTagSuffix)\(escapedDesc)\(Tokens.toolTagClose)"
            lines.append(toolLine)
        }

        lines.append("\(Tokens.xmlClosePrefix)\(MCPDomainTokens.availableMCPToolsXMLTag)\(Tokens.xmlTagSuffix)")
        return lines.joined(separator: AgentToolTokens.newlineString)
    }
}
