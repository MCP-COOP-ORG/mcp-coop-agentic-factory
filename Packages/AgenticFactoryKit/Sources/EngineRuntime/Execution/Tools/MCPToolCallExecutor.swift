// ABOUTME: EngineRuntime/Execution/Tools/MCPToolCallExecutor.swift
// ROLE: Исполнитель прямых, ленивых и поисковых MCP-инструментов через MCPSessionPooling с когнитивным гейтом Think -> Execute.
// BOUNDARIES: Nonisolated-структура; работает строго через протокол MCPSessionPooling без импорта SDK MCP и без зависимостей от SwiftUI.
// CONTEXT: Вызывается AgentToolDispatcher для маршрутизации mcp__*, call_mcp_tool и search_mcp_tools с проверкой прав и прогрессивного раскрытия.

package import Domain
package import EngineSandbox
package import Foundation

/// Исполнитель вызовов MCP-инструментов (`mcp__<server>__<tool>`, `call_mcp_tool`, `search_mcp_tools`).
package struct MCPToolCallExecutor: Sendable {
    private enum Tokens {
        static let invalidBridgeArgumentsError = "Invalid arguments for call_mcp_tool: required 'server_id', 'tool_name', 'arguments_json'."
        static let invalidNamespacedToolNameError = "Invalid MCP namespaced tool name format. Expected 'mcp__<server>__<tool>'."
        static let mcpToolPrefix = "MCP tool '"
        static let onServerInfix = "' on server '"
        static let thinkingGateBlockedSuffix = "' is mutating or external and is blocked in Think while Execute is active. Delegate execution to Execute via 'delegate_execution'."
        static let mcpPolicyNoneBlockedError = "External MCP tools are disabled for this agent role (mcpAccessPolicy: none)."
        static let mcpPolicyReadOnlyBlockedSuffix = "' is blocked for this read-only subagent role (mcpAccessPolicy: read_only). Only MCP tools annotated with readOnlyHint == true are permitted."

        static func thinkingGateBlockedError(toolName: String, serverID: String) -> String {
            "\(mcpToolPrefix)\(toolName)\(onServerInfix)\(serverID)\(thinkingGateBlockedSuffix)"
        }

        static func mcpPolicyReadOnlyBlockedError(toolName: String, serverID: String) -> String {
            "\(mcpToolPrefix)\(toolName)\(onServerInfix)\(serverID)\(mcpPolicyReadOnlyBlockedSuffix)"
        }
    }

    /// Изолированный контекст рабочей области и сессии для маршрутизации MCP-вызова.
    package struct ExecutionScope: Sendable {
        package let workspaceRootPath: String?
        package let sessionID: UUID?

        package static let empty = ExecutionScope(workspaceRootPath: nil, sessionID: nil)

        package init(workspaceRootPath: String?, sessionID: UUID?) {
            self.workspaceRootPath = workspaceRootPath
            self.sessionID = sessionID
        }
    }

    private let sessionPool: any MCPSessionPooling
    private let disclosureCompiler: MCPProgressiveDisclosureCompiler
    private let mcpAccessPolicy: SubagentMCPAccessPolicy
    private let dlpScrubber: any OutputDLPScrubbing?
    private let sessionSecretsProvider: (@Sendable () async -> [String])?

    package init(
        sessionPool: any MCPSessionPooling,
        disclosureCompiler: MCPProgressiveDisclosureCompiler = MCPProgressiveDisclosureCompiler(),
        mcpAccessPolicy: SubagentMCPAccessPolicy = .inherited,
        dlpScrubber: any OutputDLPScrubbing? = OutputDLPScrubber(),
        sessionSecretsProvider: (@Sendable () async -> [String])? = nil
    ) {
        self.sessionPool = sessionPool
        self.disclosureCompiler = disclosureCompiler
        self.mcpAccessPolicy = mcpAccessPolicy
        self.dlpScrubber = dlpScrubber
        self.sessionSecretsProvider = sessionSecretsProvider
    }

    /// Проверяет, относится ли инструмент к контуру MCP при текущей ролевой политике доступа.
    package func canHandle(toolName: String) -> Bool {
        guard mcpAccessPolicy.allowsMCPAccess else { return false }
        return toolName == MCPDomainTokens.lazyBridgeToolName
            || toolName == MCPDomainTokens.searchToolsName
            || toolName.hasPrefix(MCPDomainTokens.toolNamePrefix)
    }

    /// Выполняет вызов инструмента через `MCPSessionPooling` с проверкой гейта `Think` и `mcpAccessPolicy`.
    package func execute(
        toolName: String,
        argumentsJSON: String,
        moduleKind: AgentModelModuleKind?,
        isExecutionModuleActive: Bool,
        scope: ExecutionScope = .empty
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
            cachedSnapshots = await requiresSnapshotInspection ? Array(sessionPool.currentSnapshots().values) : []
            return await executeResolvedTarget(
                target: target,
                snapshots: cachedSnapshots,
                moduleKind: moduleKind,
                isExecutionModuleActive: isExecutionModuleActive,
                scope: scope
            )
        }

        guard let (serverSlug, actualToolName) = MCPToolSchemaAdapter.parseNamespacedToolName(toolName) else {
            return AgentToolExecutionOutput(content: Tokens.invalidNamespacedToolNameError, isError: true)
        }
        cachedSnapshots = await Array(sessionPool.currentSnapshots().values)
        let targetServerID = Self.findMatchingSnapshot(for: serverSlug, in: cachedSnapshots)?.serverID ?? serverSlug
        return await executeResolvedTarget(
            target: (serverID: targetServerID, toolName: actualToolName, innerArgsJSON: argumentsJSON),
            snapshots: cachedSnapshots,
            moduleKind: moduleKind,
            isExecutionModuleActive: isExecutionModuleActive,
            scope: scope
        )
    }

    /// Адаптирует вызов инструмента для `AgentToolDispatcher`, возвращая стандартный `AgentToolResult`.
    package func execute(
        call: AgentToolCall,
        moduleKind: AgentModelModuleKind?,
        isExecutionModuleActive: Bool,
        scope: ExecutionScope = .empty
    ) async -> AgentToolResult {
        let output = await execute(
            toolName: call.toolName,
            argumentsJSON: call.argumentsJSON,
            moduleKind: moduleKind,
            isExecutionModuleActive: isExecutionModuleActive,
            scope: scope
        )

        return AgentToolResult(
            toolCallID: call.id,
            toolName: call.toolName,
            content: output.content,
            isError: output.isError
        )
    }

    private func executeResolvedTarget(
        target: (serverID: String, toolName: String, innerArgsJSON: String),
        snapshots: [MCPServerSessionSnapshot],
        moduleKind: AgentModelModuleKind?,
        isExecutionModuleActive: Bool,
        scope: ExecutionScope
    ) async -> AgentToolExecutionOutput {
        let discoveredTool = (mcpAccessPolicy == .readOnly || (moduleKind == .thinking && isExecutionModuleActive))
            ? Self.findDiscoveredTool(serverID: target.serverID, toolName: target.toolName, in: snapshots)
            : nil

        if mcpAccessPolicy == .readOnly, discoveredTool?.annotations.readOnlyHint != true {
            let reason = Tokens.mcpPolicyReadOnlyBlockedError(toolName: target.toolName, serverID: target.serverID)
            return AgentToolExecutionOutput(content: reason, isError: true)
        }

        if moduleKind == .thinking, isExecutionModuleActive {
            let isAllowed = discoveredTool.map {
                MCPToolSchemaAdapter.isAllowedInThinkingWhenExecutionActive($0.annotations)
            } ?? false
            if !isAllowed {
                let reason = Tokens.thinkingGateBlockedError(toolName: target.toolName, serverID: target.serverID)
                return AgentToolExecutionOutput(content: reason, isError: true)
            }
        }

        do {
            let output = try await sessionPool.callTool(
                serverID: target.serverID,
                toolName: target.toolName,
                argumentsJSON: target.innerArgsJSON,
                workspaceRootPath: scope.workspaceRootPath
            )
            guard let dlpScrubber else { return output }
            let secrets = await sessionSecretsProvider?() ?? []
            let scrubbed = await dlpScrubber.scrubAndAudit(
                output.content,
                sessionSecrets: secrets,
                sessionID: scope.sessionID,
                source: "mcp.\(target.serverID).\(target.toolName)",
                tier: nil
            )
            guard scrubbed.didRedact else { return output }
            return AgentToolExecutionOutput(content: scrubbed.text, isError: output.isError)
        } catch {
            return AgentToolExecutionOutput(content: error.localizedDescription, isError: true)
        }
    }

    private func executeSearchTool(from argumentsJSON: String) async -> AgentToolExecutionOutput {
        let dict = (try? AgentToolArgumentDecoder.decodeObject(from: argumentsJSON)) ?? [:]
        let query = (dict[MCPDomainTokens.searchQueryParam] as? String) ?? ""
        let serverID = dict[MCPDomainTokens.lazyBridgeServerIDParam] as? String
        let rawSnapshots = await Array(sessionPool.currentSnapshots().values)
        let snapshots = Self.filterSnapshots(rawSnapshots, policy: mcpAccessPolicy)
        let jsonResult = disclosureCompiler.executeSearchMCPToolsJSON(
            query: query,
            serverID: serverID,
            in: snapshots
        )
        return AgentToolExecutionOutput(content: jsonResult, isError: false)
    }

    /// Фильтрует снимки MCP-серверов по ролевой политике доступа `SubagentMCPAccessPolicy`.
    package static func filterSnapshots(
        _ snapshots: [MCPServerSessionSnapshot],
        policy: SubagentMCPAccessPolicy
    ) -> [MCPServerSessionSnapshot] {
        switch policy {
        case .none:
            []
        case .inherited:
            snapshots
        case .readOnly:
            snapshots.map { snapshot in
                MCPServerSessionSnapshot(
                    serverID: snapshot.serverID,
                    serverTitle: snapshot.serverTitle,
                    scope: snapshot.scope,
                    transport: snapshot.transport,
                    requiredEnvKeys: snapshot.requiredEnvKeys,
                    status: snapshot.status,
                    discoveredTools: snapshot.discoveredTools.filter(\.annotations.readOnlyHint),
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
        let innerArgsJSON: String = if let stringArgs = rawInner as? String {
            stringArgs
        } else if let dictArgs = rawInner as? [String: Any],
                  let innerData = try? JSONSerialization.data(withJSONObject: dictArgs),
                  let serialized = String(data: innerData, encoding: .utf8) {
            serialized
        } else {
            AgentToolTokens.emptyJSONObject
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
                || MCPDomainTokens.sanitizeServerSlug(snapshot.serverTitle) == normalizedTarget,
               let tool = snapshot.discoveredTools.first(where: { $0.toolName == toolName }) {
                return tool
            }
        }
        return nil
    }
}
