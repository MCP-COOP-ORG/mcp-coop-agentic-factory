//
//  MCPToolCallExecutor.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Tools/Executors
//  Исполнитель прямых и ленивых MCP-инструментов через MCPSessionPooling с гейтом когнитивного графа [THK] -> [EXC] (SDD AC-1, AC-5, AC-6 / SRP / Sendable / Zero Magic)
//

import Foundation

/// Исполнитель вызовов MCP-инструментов (прямых `mcp__<server>__<tool>`, ленивых `call_mcp_tool` и поиска `search_mcp_tools`) (`AC-1`, `AC-5`, `AC-6`).
nonisolated public struct MCPToolCallExecutor: Sendable {
    private enum Tokens {
        static let invalidBridgeArgumentsError = "Invalid arguments for call_mcp_tool: required 'server_id', 'tool_name', 'arguments_json'."
        static let invalidNamespacedToolNameError = "Invalid MCP namespaced tool name format. Expected 'mcp__<server>__<tool>'."
        static let mcpToolPrefix = "MCP tool '"
        static let onServerInfix = "' on server '"
        static let thinkingGateBlockedSuffix = "' is mutating or external and is blocked in [THK] while [EXC] is active. Delegate execution to [EXC] via 'delegate_execution'."
        static let mcpPolicyNoneBlockedError = "External MCP tools are disabled for this agent role (mcpAccessPolicy: none)."
        static let mcpPolicyReadOnlyBlockedSuffix = "' is blocked for this read-only subagent role (mcpAccessPolicy: read_only). Only MCP tools annotated with readOnlyHint == true are permitted."

        static func thinkingGateBlockedError(toolName: String, serverID: String) -> String {
            "\(mcpToolPrefix)\(toolName)\(onServerInfix)\(serverID)\(thinkingGateBlockedSuffix)"
        }

        static func mcpPolicyReadOnlyBlockedError(toolName: String, serverID: String) -> String {
            "\(mcpToolPrefix)\(toolName)\(onServerInfix)\(serverID)\(mcpPolicyReadOnlyBlockedSuffix)"
        }
    }

    private let sessionPool: any MCPSessionPooling
    private let disclosureCompiler: MCPProgressiveDisclosureCompiler
    private let mcpAccessPolicy: SubagentMCPAccessPolicy

    public init(
        sessionPool: any MCPSessionPooling,
        disclosureCompiler: MCPProgressiveDisclosureCompiler = MCPProgressiveDisclosureCompiler(),
        mcpAccessPolicy: SubagentMCPAccessPolicy = .inherited
    ) {
        self.sessionPool = sessionPool
        self.disclosureCompiler = disclosureCompiler
        self.mcpAccessPolicy = mcpAccessPolicy
    }

    /// Проверяет, относится ли данный инструмент к контуру MCP (прямой `mcp__...`, ленивый `call_mcp_tool` или `search_mcp_tools`).
    public func canHandle(toolName: String) -> Bool {
        guard mcpAccessPolicy.allowsMCPAccess else { return false }
        return toolName == MCPDomainTokens.lazyBridgeToolName
            || toolName == MCPDomainTokens.searchToolsName
            || toolName.hasPrefix(MCPDomainTokens.toolNamePrefix)
    }

    /// Выполняет вызов инструмента через `MCPSessionPooling` с проверкой гейта безопасности `[THK]` (`AC-5`) и политики `mcpAccessPolicy` (`AC-9`).
    public func execute(
        toolName: String,
        argumentsJSON: String,
        moduleKind: AgentModelModuleKind?,
        isExecutionModuleActive: Bool,
        workspaceAuthority: WorkspaceAuthority?
    ) async -> AgentToolExecutionOutput {
        guard mcpAccessPolicy.allowsMCPAccess else {
            return AgentToolExecutionOutput(content: Tokens.mcpPolicyNoneBlockedError, isError: true)
        }
        if toolName == MCPDomainTokens.searchToolsName {
            return await executeSearchTool(from: argumentsJSON)
        }

        let requiresSnapshotInspection = (mcpAccessPolicy == .readOnly)
            || (moduleKind == .thinking && isExecutionModuleActive)
            || (toolName != MCPDomainTokens.lazyBridgeToolName)

        let cachedSnapshots: [MCPServerSessionSnapshot]
        if toolName == MCPDomainTokens.lazyBridgeToolName {
            guard let target = parseLazyBridgeCall(from: argumentsJSON) else {
                return AgentToolExecutionOutput(content: Tokens.invalidBridgeArgumentsError, isError: true)
            }
            cachedSnapshots = requiresSnapshotInspection ? Array(await sessionPool.currentSnapshots().values) : []
            return await executeResolvedTarget(
                target: target,
                snapshots: cachedSnapshots,
                moduleKind: moduleKind,
                isExecutionModuleActive: isExecutionModuleActive,
                workspaceAuthority: workspaceAuthority
            )
        }

        guard let (serverSlug, actualToolName) = MCPToolSchemaAdapter.parseNamespacedToolName(toolName) else {
            return AgentToolExecutionOutput(content: Tokens.invalidNamespacedToolNameError, isError: true)
        }
        cachedSnapshots = Array(await sessionPool.currentSnapshots().values)
        let targetServerID = Self.findMatchingSnapshot(for: serverSlug, in: cachedSnapshots)?.serverID ?? serverSlug
        return await executeResolvedTarget(
            target: (serverID: targetServerID, toolName: actualToolName, innerArgsJSON: argumentsJSON),
            snapshots: cachedSnapshots,
            moduleKind: moduleKind,
            isExecutionModuleActive: isExecutionModuleActive,
            workspaceAuthority: workspaceAuthority
        )
    }

    private func executeResolvedTarget(
        target: (serverID: String, toolName: String, innerArgsJSON: String),
        snapshots: [MCPServerSessionSnapshot],
        moduleKind: AgentModelModuleKind?,
        isExecutionModuleActive: Bool,
        workspaceAuthority: WorkspaceAuthority?
    ) async -> AgentToolExecutionOutput {
        let discoveredTool = (mcpAccessPolicy == .readOnly || (moduleKind == .thinking && isExecutionModuleActive))
            ? Self.findDiscoveredTool(serverID: target.serverID, toolName: target.toolName, in: snapshots)
            : nil

        if mcpAccessPolicy == .readOnly, discoveredTool?.annotations.readOnlyHint != true {
            let reason = Tokens.mcpPolicyReadOnlyBlockedError(toolName: target.toolName, serverID: target.serverID)
            return AgentToolExecutionOutput(content: reason, isError: true)
        }

        // Проверка гейта [THK]: блокировка мутирующих инструментов при активном [EXC] (AC-5)
        if moduleKind == .thinking && isExecutionModuleActive,
           discoveredTool?.annotations.isAllowedInThinkingWhenExecutionActive != true {
            let reason = Tokens.thinkingGateBlockedError(toolName: target.toolName, serverID: target.serverID)
            return AgentToolExecutionOutput(content: reason, isError: true)
        }

        do {
            return try await sessionPool.callTool(
                serverID: target.serverID,
                toolName: target.toolName,
                argumentsJSON: target.innerArgsJSON,
                workspaceAuthority: workspaceAuthority
            )
        } catch {
            return AgentToolExecutionOutput(content: error.localizedDescription, isError: true)
        }
    }

    /// Адаптирует вызов инструмента для диспетчера кодинг-агента, возвращая стандартный `AgentToolResult`.
    public func execute(
        call: AgentToolCall,
        context: AgentToolExecutionContext,
        moduleKind: AgentModelModuleKind?,
        isExecutionModuleActive: Bool
    ) async -> AgentToolResult {
        let output = await execute(
            toolName: call.toolName,
            argumentsJSON: call.argumentsJSON,
            moduleKind: moduleKind,
            isExecutionModuleActive: isExecutionModuleActive,
            workspaceAuthority: context.workspaceAuthority
        )

        return AgentToolResult(
            toolCallID: call.id,
            toolName: call.toolName,
            content: output.content,
            isError: output.isError
        )
    }

    // MARK: - Приватные методы разрешения вызовов и проверки аннотаций

    private func executeSearchTool(from argumentsJSON: String) async -> AgentToolExecutionOutput {
        let dict = (try? AgentToolArgumentDecoder.decodeObject(from: argumentsJSON)) ?? [:]
        let query = (dict[MCPDomainTokens.searchQueryParam] as? String) ?? ""
        let serverID = dict[MCPDomainTokens.lazyBridgeServerIDParam] as? String
        let rawSnapshots = Array(await sessionPool.currentSnapshots().values)
        let snapshots = Self.filterSnapshots(rawSnapshots, policy: mcpAccessPolicy)
        let jsonResult = disclosureCompiler.executeSearchMCPToolsJSON(
            query: query,
            serverID: serverID,
            in: snapshots
        )
        return AgentToolExecutionOutput(content: jsonResult, isError: false)
    }

    /// Фильтрует снимки MCP-серверов по ролевой политике доступа `SubagentMCPAccessPolicy` (`AC-9`, `100% DRY`).
    public static func filterSnapshots(
        _ snapshots: [MCPServerSessionSnapshot],
        policy: SubagentMCPAccessPolicy
    ) -> [MCPServerSessionSnapshot] {
        switch policy {
        case .none:
            return []
        case .inherited:
            return snapshots
        case .readOnly:
            return snapshots.map { snapshot in
                MCPServerSessionSnapshot(
                    serverID: snapshot.serverID,
                    serverTitle: snapshot.serverTitle,
                    scope: snapshot.scope,
                    transport: snapshot.transport,
                    requiredEnvKeys: snapshot.requiredEnvKeys,
                    status: snapshot.status,
                    discoveredTools: snapshot.discoveredTools.filter { $0.annotations.readOnlyHint },
                    discoveredResources: snapshot.discoveredResources,
                    recentStderrLines: snapshot.recentStderrLines
                )
            }
        }
    }

    private func parseLazyBridgeCall(from argumentsJSON: String) -> (String, String, String)? {
        guard let dict = try? AgentToolArgumentDecoder.decodeObject(from: argumentsJSON),
              let serverID = dict[MCPDomainTokens.lazyBridgeServerIDParam] as? String,
              let toolName = dict[MCPDomainTokens.lazyBridgeToolNameParam] as? String else {
            return nil
        }

        let rawInner = dict[MCPDomainTokens.lazyBridgeArgumentsJSONParam]
        let innerArgsJSON: String
        if let stringArgs = rawInner as? String {
            innerArgsJSON = stringArgs
        } else if let dictArgs = rawInner as? [String: Any],
                  let innerData = try? JSONSerialization.data(withJSONObject: dictArgs),
                  let serialized = String(data: innerData, encoding: .utf8) {
            innerArgsJSON = serialized
        } else {
            innerArgsJSON = AgentToolTokens.emptyJSONObject
        }

        return (serverID, toolName, innerArgsJSON)
    }

    private static func findMatchingSnapshot(
        for serverIdentifier: String,
        in snapshots: [MCPServerSessionSnapshot]
    ) -> MCPServerSessionSnapshot? {
        let normalizedTarget = serverIdentifier.lowercased()
        return snapshots.first { snapshot in
            snapshot.serverID.caseInsensitiveCompare(serverIdentifier) == .orderedSame
                || MCPDomainTokens.sanitizeServerSlug(snapshot.serverTitle) == normalizedTarget
        }
    }

    private static func findDiscoveredTool(
        serverID: String,
        toolName: String,
        in snapshots: [MCPServerSessionSnapshot]
    ) -> MCPDiscoveredToolDescriptor? {
        let normalizedTarget = serverID.lowercased()
        for snapshot in snapshots {
            if snapshot.serverID.caseInsensitiveCompare(serverID) == .orderedSame
                || MCPDomainTokens.sanitizeServerSlug(snapshot.serverTitle) == normalizedTarget {
                if let tool = snapshot.discoveredTools.first(where: { $0.toolName == toolName }) {
                    return tool
                }
            }
        }
        return nil
    }
}
