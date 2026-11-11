//
//  AgentToolDispatcher.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Tools
//  Диспетчер реестра кодинг-инструментов ([AgentToolKind: any AgentToolExecuting]) с прогоном хуков PreToolUse / PostToolUse и генерацией диагностических логов (SDD AC-1, AC-6 / SRP / OCP / DIP / Sendable / Zero Magic)
//

import Foundation

/// Диспетчер инструментов кодинг-агента, связывающий `PreToolUse` / `PostToolUse` хуки и реестр `AgentToolExecuting` (`AC-6`).
nonisolated public struct AgentToolDispatcher: AgentToolDispatching, Sendable {
    private enum Messages {
        static let unknownToolPrefix = "Unsupported or unregistered tool: "
        static let availableToolsInfix = ". Available workspace tools: "
        static let directToolHintSuffix = ". Call these tools directly."
        static let hookBlockedPrefix = "Tool execution blocked by PreToolUse hook: "
        static let defaultBlockReason = "Policy denied tool execution."
        static let contextGraphDisabledError = "Tool 'query_context' is disabled because Context Graph mode is set to Disabled in Settings."
        static let startedVerb = "Invoking"
        static let completedVerb = "Completed"
        static let failedVerb = "Failed"
    }

    private let executorsByName: [String: any AgentToolExecuting]
    private let orderedDefinitions: [AgentToolDefinition]
    private let hookDispatcher: any AgentHookDispatching
    private let mcpToolExecutor: MCPToolCallExecutor?

    public init(
        executors: [any AgentToolExecuting]? = nil,
        hookDispatcher: any AgentHookDispatching = HookPipelineDispatcher(),
        mcpToolExecutor: MCPToolCallExecutor? = nil,
        subagentOrchestrator: (any SubagentOrchestrating)? = nil,
        systemHarnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared,
        permissionGate: (any CommandPermissionGating)? = nil,
        egressProxyEndpointProvider: (@Sendable () async -> SandboxEgressProxyEndpoint?)? = nil,
        sandboxExecutor: any SandboxExecuting = SandboxProcessRunner(),
        tierRouter: (any SandboxTierRouting)? = nil,
        routingContextProvider: RunCommandToolExecutor.RoutingContextProvider? = nil,
        shadowDryRunService: (any ShadowWorkspaceDryRunning)? = nil,
        onShadowDeltaStaged: RunCommandToolExecutor.ShadowDeltaHandler? = nil,
        onShadowDeltaAutoCommitted: RunCommandToolExecutor.ShadowDeltaHandler? = nil,
        browserSessionRegistry: BrowserSessionRegistry? = nil,
        allowedToolKinds: Set<AgentToolKind>? = nil
    ) {
        var defaultExecutors: [any AgentToolExecuting] = [
            ReadFileToolExecutor(),
            WriteFileToolExecutor(),
            EditFileToolExecutor(),
            SearchCodebaseToolExecutor(),
            RunCommandToolExecutor(
                sandboxExecutor: sandboxExecutor,
                permissionGate: permissionGate,
                egressProxyEndpointProvider: egressProxyEndpointProvider,
                tierRouter: tierRouter,
                routingContextProvider: routingContextProvider,
                shadowDryRunService: shadowDryRunService,
                onShadowDeltaStaged: onShadowDeltaStaged,
                onShadowDeltaAutoCommitted: onShadowDeltaAutoCommitted
            ),
            QueryContextToolExecutor()
        ]
        if let subagentOrchestrator {
            defaultExecutors.append(
                DelegateSubagentToolExecutor(
                    orchestrator: subagentOrchestrator,
                    systemHarnessProvider: systemHarnessProvider
                )
            )
        }
        if let browserSessionRegistry {
            defaultExecutors.append(
                contentsOf: browserSessionRegistry.makeToolExecutors(
                    systemHarnessProvider: systemHarnessProvider
                )
            )
        }
        let unfilteredExecutors: [any AgentToolExecuting] = executors ?? defaultExecutors
        let resolvedExecutors: [any AgentToolExecuting]
        if let allowedToolKinds {
            resolvedExecutors = unfilteredExecutors.filter { allowedToolKinds.contains($0.kind) }
        } else {
            resolvedExecutors = unfilteredExecutors
        }

        var map: [String: any AgentToolExecuting] = [:]
        var defs: [AgentToolDefinition] = []
        for executor in resolvedExecutors {
            map[executor.kind.rawValue] = executor
            defs.append(executor.definition)
        }
        self.executorsByName = map
        self.orderedDefinitions = defs
        self.hookDispatcher = hookDispatcher
        self.mcpToolExecutor = mcpToolExecutor
    }

    public var registeredDefinitions: [AgentToolDefinition] {
        orderedDefinitions
    }

    /// Извлекает краткую сводку главного аргумента (`path`, `query` или `command`) для `▸ [TOOL] ...` (`AC-7`).
    public func summarizeArguments(for call: AgentToolCall) -> String {
        guard let dict = try? AgentToolArgumentDecoder.decodeObject(from: call.argumentsJSON) else {
            return ""
        }
        if call.toolName == AgentToolTokens.delegateSubagentToolName {
            let target = (dict[AgentToolTokens.agentParam] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let objective = (dict[AgentToolTokens.objectiveParam] as? String)?
                .replacingOccurrences(of: AgentToolTokens.newlineString, with: AgentToolTokens.singleSpaceString)
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let combined = objective.isEmpty ? target : "\(target)\(MCPDomainTokens.summaryColonSeparator)\(objective)"
            return String(combined.prefix(AgentToolTokens.cognitiveStepTargetPreviewMaxLength))
        }
        if call.toolName == MCPDomainTokens.lazyBridgeToolName,
           let serverID = dict[MCPDomainTokens.lazyBridgeServerIDParam] as? String,
           let toolName = dict[MCPDomainTokens.lazyBridgeToolNameParam] as? String {
            return String("\(serverID)\(MCPDomainTokens.summaryColonSeparator)\(toolName)".prefix(AgentToolTokens.cognitiveStepTargetPreviewMaxLength))
        }
        if call.toolName == AgentToolTokens.browserActToolName,
           let action = dict[AgentToolTokens.actionParam] as? String, !action.isEmpty {
            if let ref = AgentToolArgumentDecoder.optionalInt(AgentToolTokens.refParam, in: dict) {
                return String("\(action) [ref=\(ref)]".prefix(AgentToolTokens.cognitiveStepTargetPreviewMaxLength))
            }
            return String(action.prefix(AgentToolTokens.cognitiveStepTargetPreviewMaxLength))
        }
        for key in [AgentToolTokens.pathParam, AgentToolTokens.urlParam, AgentToolTokens.queryParam, AgentToolTokens.commandParam, AgentToolTokens.nodeIDParam] {
            if let value = dict[key] as? String, !value.isEmpty {
                let singleLine = value.replacingOccurrences(
                    of: AgentToolTokens.newlineString,
                    with: AgentToolTokens.singleSpaceString
                )
                return String(singleLine.prefix(AgentToolTokens.cognitiveStepTargetPreviewMaxLength))
            }
        }
        return ""
    }

    /// Проверяет `PreToolUse` хук, вызывает соответствующий `AgentToolExecuting` (или `MCPToolCallExecutor`) и прогоняет `PostToolUse` хук (`AC-6`, `AC-8`).
    public func dispatch(
        call: AgentToolCall,
        context: AgentToolExecutionContext
    ) async -> AgentToolDispatchOutcome {
        let summary = summarizeArguments(for: call)
        var logs: [AgentRuntimeLogRecord] = []

        let directExecutor = executorsByName[call.toolName]
        let canExecuteViaMCP = (directExecutor == nil) && (mcpToolExecutor?.canHandle(toolName: call.toolName) == true)

        guard directExecutor != nil || canExecuteViaMCP else {
            let availableNames = orderedDefinitions.map(\.name).joined(separator: HarnessTokens.commaSeparator)
            let errText = "\(Messages.unknownToolPrefix)\(call.toolName)\(Messages.availableToolsInfix)\(availableNames)\(Messages.directToolHintSuffix)"
            logs.append(AgentRuntimeLogRecord(level: .error, actorTag: context.actorTag, message: "\(AgentToolTokens.logToolPrefix) \(errText)"))
            return AgentToolDispatchOutcome(
                result: AgentToolResult(toolCallID: call.id, toolName: call.toolName, content: errText, isError: true),
                argumentSummary: summary,
                emittedLogs: logs
            )
        }

        if !context.contextGraphMode.isEnabled && call.toolName == AgentToolTokens.queryContextToolName {
            let blockMessage = Messages.contextGraphDisabledError
            logs.append(
                AgentRuntimeLogRecord(
                    level: .warning,
                    actorTag: context.actorTag,
                    message: "\(AgentToolTokens.logToolPrefix) \(blockMessage)"
                )
            )
            return AgentToolDispatchOutcome(
                result: AgentToolResult(
                    toolCallID: call.id,
                    toolName: call.toolName,
                    content: blockMessage,
                    isError: true
                ),
                argumentSummary: summary,
                emittedLogs: logs
            )
        }

        // 1. PreToolUse Hook Gate
        let prePayload = AgentHookPayload(
            sessionID: context.sessionID,
            actorTag: context.actorTag,
            eventKind: .preToolUse,
            workspaceAuthority: context.workspaceAuthority,
            activeHookTileIDs: context.activeHookTileIDs,
            targetRelativePath: summary.isEmpty ? call.toolName : summary
        )

        if let preDecisions = try? await hookDispatcher.dispatch(
            payload: prePayload,
            authority: context.workspaceAuthority,
            customHooks: context.customHooks
        ) {
            for decision in preDecisions {
                logs.append(contentsOf: decision.emittedLogs)
            }
            if let blocked = preDecisions.first(where: { !$0.isAllowed }) {
                let reason = blocked.reason ?? Messages.defaultBlockReason
                let blockMessage = "\(Messages.hookBlockedPrefix)\(reason)"
                logs.append(AgentRuntimeLogRecord(level: .warning, actorTag: context.actorTag, message: "\(AgentToolTokens.logToolPrefix) \(blockMessage)"))
                return AgentToolDispatchOutcome(
                    result: AgentToolResult(toolCallID: call.id, toolName: call.toolName, content: blockMessage, isError: true),
                    argumentSummary: summary,
                    emittedLogs: logs
                )
            }
        }

        // 2. Выполнение инструмента
        logs.append(
            AgentRuntimeLogRecord(
                level: .info,
                actorTag: context.actorTag,
                message: "\(AgentToolTokens.logToolPrefix) \(Messages.startedVerb) \(call.toolName)(\(summary))"
            )
        )

        let toolResult: AgentToolResult
        if let directExecutor {
            toolResult = await directExecutor.execute(
                callID: call.id,
                argumentsJSON: call.argumentsJSON,
                context: context
            )
        } else if let mcpToolExecutor {
            toolResult = await mcpToolExecutor.execute(
                call: call,
                context: context,
                moduleKind: context.activeModuleKind,
                isExecutionModuleActive: context.isExecutionModuleActive
            )
        } else {
            toolResult = AgentToolResult(toolCallID: call.id, toolName: call.toolName, content: Messages.defaultBlockReason, isError: true)
        }

        let statusVerb = toolResult.isError ? Messages.failedVerb : Messages.completedVerb
        let statusLevel: AgentLogLevel = toolResult.isError ? .warning : .success
        logs.append(
            AgentRuntimeLogRecord(
                level: statusLevel,
                actorTag: context.actorTag,
                message: "\(AgentToolTokens.logToolPrefix) \(statusVerb) \(call.toolName)(\(summary))"
            )
        )

        // 3. PostToolUse Hook
        let postPayload = AgentHookPayload(
            sessionID: context.sessionID,
            actorTag: context.actorTag,
            eventKind: .postToolUse,
            workspaceAuthority: context.workspaceAuthority,
            activeHookTileIDs: context.activeHookTileIDs,
            targetRelativePath: summary.isEmpty ? call.toolName : summary
        )
        if let postDecisions = try? await hookDispatcher.dispatch(
            payload: postPayload,
            authority: context.workspaceAuthority,
            customHooks: context.customHooks
        ) {
            for decision in postDecisions {
                logs.append(contentsOf: decision.emittedLogs)
            }
        }

        return AgentToolDispatchOutcome(
            result: toolResult,
            argumentSummary: summary,
            emittedLogs: logs
        )
    }
}
