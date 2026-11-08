//
//  MCPToolCallExecutor.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Tools/Executors
//  Исполнитель прямых и ленивых MCP-инструментов через MCPSessionPooling с гейтом когнитивного графа [THK] -> [EXC] (SDD AC-1, AC-5, AC-6 / SRP / Sendable / Zero Magic)
//

import Foundation

/// Исполнитель вызовов MCP-инструментов (прямых `mcp__<server>__<tool>` и ленивых `call_mcp_tool`) (`AC-1`, `AC-5`, `AC-6`).
nonisolated public struct MCPToolCallExecutor: Sendable {
    private enum Tokens {
        static let paramServerID = "server_id"
        static let paramToolName = "tool_name"
        static let paramArgumentsJSON = "arguments_json"
        static let searchToolsName = "search_mcp_tools"
        static let invalidBridgeArgumentsError = "Invalid arguments for call_mcp_tool: required 'server_id', 'tool_name', 'arguments_json'."
        static let invalidNamespacedToolNameError = "Invalid MCP namespaced tool name format. Expected 'mcp__<server>__<tool>'."

        static func thinkingGateBlockedError(toolName: String, serverID: String) -> String {
            "MCP tool '\(toolName)' on server '\(serverID)' is mutating or external and is blocked in [THK] while [EXC] is active. Delegate execution to [EXC] via 'delegate_execution'."
        }
    }

    private let sessionPool: any MCPSessionPooling

    public init(sessionPool: any MCPSessionPooling) {
        self.sessionPool = sessionPool
    }

    /// Проверяет, относится ли данный инструмент к контуру MCP (прямой `mcp__...`, ленивый `call_mcp_tool` или `search_mcp_tools`).
    public func canHandle(toolName: String) -> Bool {
        toolName == MCPDomainTokens.lazyBridgeToolName
            || toolName == Tokens.searchToolsName
            || toolName.hasPrefix(MCPDomainTokens.toolNamePrefix)
    }

    /// Выполняет вызов инструмента через `MCPSessionPooling` с проверкой гейта безопасности `[THK]` (`AC-5`).
    public func execute(
        toolName: String,
        argumentsJSON: String,
        moduleKind: AgentModelModuleKind?,
        isExecutionModuleActive: Bool,
        workspaceAuthority: WorkspaceAuthority?
    ) async -> AgentToolExecutionOutput {
        let parsedTarget: (serverID: String, toolName: String, innerArgsJSON: String)?
        if toolName == MCPDomainTokens.lazyBridgeToolName {
            parsedTarget = parseLazyBridgeCall(from: argumentsJSON)
        } else {
            parsedTarget = await resolveNamespacedToolCall(toolName: toolName, argumentsJSON: argumentsJSON)
        }

        guard let target = parsedTarget else {
            let errorText = toolName == MCPDomainTokens.lazyBridgeToolName
                ? Tokens.invalidBridgeArgumentsError
                : Tokens.invalidNamespacedToolNameError
            return AgentToolExecutionOutput(output: errorText, isError: true)
        }

        // Проверка гейта [THK]: блокировка мутирующих инструментов при активном [EXC] (AC-5)
        if moduleKind == .thinking && isExecutionModuleActive {
            let isAllowed = await isToolAllowedInThinking(serverID: target.serverID, toolName: target.toolName)
            if !isAllowed {
                let reason = Tokens.thinkingGateBlockedError(toolName: target.toolName, serverID: target.serverID)
                return AgentToolExecutionOutput(output: reason, isError: true)
            }
        }

        do {
            return try await sessionPool.callTool(
                serverID: target.serverID,
                toolName: target.toolName,
                argumentsJSON: target.innerArgsJSON,
                workspaceAuthority: workspaceAuthority
            )
        } catch {
            return AgentToolExecutionOutput(output: error.localizedDescription, isError: true)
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
            content: output.output,
            isError: output.isError
        )
    }

    // MARK: - Приватные методы разрешения вызовов и проверки аннотаций

    private func parseLazyBridgeCall(from argumentsJSON: String) -> (String, String, String)? {
        guard let data = argumentsJSON.data(using: .utf8),
              let dict = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let serverID = dict[Tokens.paramServerID] as? String,
              let toolName = dict[Tokens.paramToolName] as? String else {
            return nil
        }

        let rawInner = dict[Tokens.paramArgumentsJSON]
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

    private func resolveNamespacedToolCall(
        toolName: String,
        argumentsJSON: String
    ) async -> (String, String, String)? {
        guard toolName.hasPrefix(MCPDomainTokens.toolNamePrefix) else {
            return nil
        }
        let stripped = String(toolName.dropFirst(MCPDomainTokens.toolNamePrefix.count))
        let parts = stripped.components(separatedBy: MCPDomainTokens.toolNameSeparator)
        guard parts.count >= 2 else {
            return nil
        }
        let serverSlug = parts[0]
        let actualToolName = parts.dropFirst().joined(separator: MCPDomainTokens.toolNameSeparator)

        let snapshots = await sessionPool.currentSnapshots()
        let matchingSnapshot = snapshots.values.first { snapshot in
            snapshot.serverID.lowercased() == serverSlug.lowercased()
                || MCPDomainTokens.sanitizeServerSlug(snapshot.serverTitle) == serverSlug.lowercased()
        }

        let targetServerID = matchingSnapshot?.serverID ?? serverSlug
        return (targetServerID, actualToolName, argumentsJSON)
    }

    private func isToolAllowedInThinking(serverID: String, toolName: String) async -> Bool {
        let snapshots = await sessionPool.currentSnapshots()
        for snapshot in snapshots.values {
            if snapshot.serverID.caseInsensitiveCompare(serverID) == .orderedSame
                || MCPDomainTokens.sanitizeServerSlug(snapshot.serverTitle) == serverID.lowercased() {
                if let tool = snapshot.discoveredTools.first(where: { $0.toolName == toolName }) {
                    return tool.annotations.isAllowedInThinkingWhenExecutionActive
                }
            }
        }
        return false
    }
}
