// ABOUTME: EngineRuntime/Execution/Tools/AgentToolDispatcher.swift
// ROLE: Реестр и диспетчер инструментов кодинг-агента с гейтами PreToolUse/PostToolUse, Sticky Read-Only и диагностическим логированием.
// BOUNDARIES: Nonisolated-структура; запрещены прямой файловый/сетевой I/O и UI-логика; вызовы маршрутизируются в AgentToolExecuting и MCPToolCallExecutor.
// CONTEXT: Центральная точка исполнения вызовов инструментов для CognitiveNodeChainExecutor с интеграцией HookPipelineDispatcher и SlashCommandExecutionGate.

package import Domain
package import EngineSandbox
package import Foundation
import SystemHarness

/// Диспетчер инструментов кодинг-агента, связывающий хуки `PreToolUse` / `PostToolUse` и реестр `AgentToolExecuting`.
package struct AgentToolDispatcher: AgentToolDispatching, Sendable {
    private enum Tokens {
        static let unknownToolPrefix = "Unsupported or unregistered tool: "
        static let availableToolsInfix = ". Available workspace tools: "
        static let directToolHintSuffix = ". Call these tools directly."
        static let hookBlockedPrefix = "Tool execution blocked by PreToolUse hook: "
        static let defaultBlockReason = "Policy denied tool execution."
        static let contextGraphDisabledError = "Tool 'query_context' is disabled because Context Graph mode is set to Disabled in Settings."
        static let startedVerb = "Invoking"
        static let completedVerb = "Completed"
        static let failedVerb = "Failed"
        static let refSummaryOpen = " [ref="
        static let refSummaryClose = "]"
        static let openParen = "("
        static let closeParen = ")"
    }

    private let executorsByName: [String: any AgentToolExecuting]
    private let orderedDefinitions: [AgentToolDefinition]
    private let hookDispatcher: any AgentHookDispatching
    private let mcpToolExecutor: MCPToolCallExecutor?
    private let readCacheStore: ToolOutputReadCacheStore?
    private let auditLogger: any SecurityAuditLogging?
    private let onContextNodeQueried: (@Sendable (_ sessionID: UUID, _ actorTag: AgentActorTag, _ nodeID: String) async
        -> Void)?

    package init(
        executors: [any AgentToolExecuting]? = nil,
        hookDispatcher: any AgentHookDispatching = HookPipelineDispatcher(),
        mcpToolExecutor: MCPToolCallExecutor? = nil,
        subagentOrchestrator: any SubagentOrchestrating? = nil,
        systemHarnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared,
        permissionGate: any CommandPermissionGating? = nil,
        egressProxyEndpointProvider: RunCommandToolExecutor.EgressProxyEndpointProvider? = nil,
        sandboxExecutor: any SandboxExecuting = SandboxProcessRunner(),
        tierRouter: any SandboxTierRouting? = nil,
        routingContextProvider: RunCommandToolExecutor.RoutingContextProvider? = nil,
        shadowDryRunService: any ShadowWorkspaceDryRunning? = nil,
        onShadowDeltaStaged: RunCommandToolExecutor.ShadowDeltaHandler? = nil,
        onShadowDeltaAutoCommitted: RunCommandToolExecutor.ShadowDeltaHandler? = nil,
        browserSessionRegistry: BrowserSessionRegistry? = nil,
        zeroTrustDependencies: ZeroTrustRuntimeDependencies = ZeroTrustRuntimeDependencies(),
        allowedToolKinds: Set<AgentToolKind>? = nil,
        readCacheStore: ToolOutputReadCacheStore? = nil,
        onContextNodeQueried: (@Sendable (_ sessionID: UUID, _ actorTag: AgentActorTag, _ nodeID: String) async
            -> Void)? = nil
    ) {
        let resolvedScrubber = zeroTrustDependencies.dlpScrubber ?? OutputDLPScrubber()
        var defaultExecutors: [any AgentToolExecuting] = [
            ReadFileToolExecutor(readCacheStore: readCacheStore, dlpScrubber: resolvedScrubber),
            WriteFileToolExecutor(readCacheStore: readCacheStore),
            EditFileToolExecutor(readCacheStore: readCacheStore),
            SearchCodebaseToolExecutor(dlpScrubber: resolvedScrubber),
            RunCommandToolExecutor(
                dependencies: RunCommandToolDependencies(
                    sandboxExecutor: sandboxExecutor,
                    seatbeltRuntime: zeroTrustDependencies.seatbeltRuntime,
                    microVMRuntime: zeroTrustDependencies.microVMRuntime,
                    permissionGate: permissionGate,
                    egressProxyEndpointProvider: egressProxyEndpointProvider,
                    tierRouter: tierRouter,
                    routingContextProvider: routingContextProvider,
                    shadowDryRunService: shadowDryRunService,
                    onShadowDeltaStaged: onShadowDeltaStaged,
                    onShadowDeltaAutoCommitted: onShadowDeltaAutoCommitted,
                    readCacheStore: readCacheStore,
                    zeroSecretGateway: zeroTrustDependencies.zeroSecretGateway,
                    dlpScrubber: resolvedScrubber,
                    auditLogger: zeroTrustDependencies.auditLogger
                )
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
        let registry = Self.buildExecutorRegistry(from: unfilteredExecutors, allowedToolKinds: allowedToolKinds)
        self.executorsByName = registry.executorsByName
        self.orderedDefinitions = registry.definitions
        self.hookDispatcher = hookDispatcher
        self.mcpToolExecutor = mcpToolExecutor
        self.readCacheStore = readCacheStore
        self.auditLogger = zeroTrustDependencies.auditLogger
        self.onContextNodeQueried = onContextNodeQueried
    }

    private static func buildExecutorRegistry(
        from unfilteredExecutors: [any AgentToolExecuting],
        allowedToolKinds: Set<AgentToolKind>?
    ) -> (executorsByName: [String: any AgentToolExecuting], definitions: [AgentToolDefinition]) {
        let resolvedExecutors: [any AgentToolExecuting] = if let allowedToolKinds {
            unfilteredExecutors.filter { allowedToolKinds.contains($0.kind) }
        } else {
            unfilteredExecutors
        }
        var map: [String: any AgentToolExecuting] = [:]
        var defs: [AgentToolDefinition] = []
        for executor in resolvedExecutors {
            map[executor.kind.rawValue] = executor
            defs.append(executor.definition)
        }
        return (map, defs)
    }

    package var registeredDefinitions: [AgentToolDefinition] {
        orderedDefinitions
    }

    /// Извлекает краткую сводку главного аргумента вызова инструмента для отображения и логирования.
    package func summarizeArguments(for call: AgentToolCall) -> String {
        guard let dict = try? AgentToolArgumentDecoder.decodeObject(from: call.argumentsJSON) else {
            return ""
        }
        if call.toolName == AgentToolTokens.delegateSubagentToolName {
            let target = (dict[AgentToolTokens.agentParam] as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let objective = (dict[AgentToolTokens.objectiveParam] as? String)?
                .replacingOccurrences(of: AgentToolTokens.newlineString, with: AgentToolTokens.singleSpaceString)
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let combined = objective.isEmpty ? target : "\(target)\(MCPDomainTokens.summaryColonSeparator)\(objective)"
            return String(combined.prefix(AgentToolTokens.cognitiveStepTargetPreviewMaxLength))
        }
        if call.toolName == MCPDomainTokens.lazyBridgeToolName,
           let serverID = dict[MCPDomainTokens.lazyBridgeServerIDParam] as? String,
           let toolName = dict[MCPDomainTokens.lazyBridgeToolNameParam] as? String {
            return String(
                "\(serverID)\(MCPDomainTokens.summaryColonSeparator)\(toolName)"
                    .prefix(AgentToolTokens.cognitiveStepTargetPreviewMaxLength)
            )
        }
        if call.toolName == AgentToolTokens.browserActToolName,
           let action = dict[AgentToolTokens.actionParam] as? String, !action.isEmpty {
            if let ref = AgentToolArgumentDecoder.optionalInt(AgentToolTokens.refParam, in: dict) {
                return String(
                    "\(action)\(Tokens.refSummaryOpen)\(ref)\(Tokens.refSummaryClose)"
                        .prefix(AgentToolTokens.cognitiveStepTargetPreviewMaxLength)
                )
            }
            return String(action.prefix(AgentToolTokens.cognitiveStepTargetPreviewMaxLength))
        }
        for key in [
            AgentToolTokens.pathParam,
            AgentToolTokens.urlParam,
            AgentToolTokens.queryParam,
            AgentToolTokens.commandParam,
            AgentToolTokens.nodeIDParam
        ] {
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

    /// Выполняет вызов инструмента с проверками `PreToolUse` / `PostToolUse` и эмиссией логов.
    package func dispatch(
        call: AgentToolCall,
        context: AgentToolExecutionContext
    ) async -> AgentToolDispatchOutcome {
        let summary = summarizeArguments(for: call)
        var logs: [AgentRuntimeLogRecord] = []

        if let rejection = validateToolDispatchPreconditions(
            call: call,
            context: context,
            summary: summary,
            logs: &logs
        ) {
            return rejection
        }

        if let hookRejection = await dispatchPreToolHook(
            call: call,
            context: context,
            summary: summary,
            logs: &logs
        ) {
            return hookRejection
        }

        logs.append(
            AgentRuntimeLogRecord(
                level: .info,
                actorTag: context.actorTag,
                message: "\(AgentToolTokens.logToolPrefix)\(AgentToolTokens.singleSpaceString)\(Tokens.startedVerb)\(AgentToolTokens.singleSpaceString)\(call.toolName)\(Tokens.openParen)\(summary)\(Tokens.closeParen)"
            )
        )

        let toolResult = await executeResolvedTool(call: call, context: context)
        await handlePostToolEffects(call: call, toolResult: toolResult, context: context)
        appendCompletionLog(call: call, toolResult: toolResult, context: context, summary: summary, logs: &logs)
        await dispatchPostToolHook(call: call, context: context, summary: summary, logs: &logs)

        return AgentToolDispatchOutcome(
            result: toolResult,
            argumentSummary: summary,
            emittedLogs: logs
        )
    }

    private func validateToolDispatchPreconditions(
        call: AgentToolCall,
        context: AgentToolExecutionContext,
        summary: String,
        logs: inout [AgentRuntimeLogRecord]
    ) -> AgentToolDispatchOutcome? {
        let directExecutor = executorsByName[call.toolName]
        let canExecuteViaMCP = (directExecutor == nil) && (mcpToolExecutor?.canHandle(toolName: call.toolName) == true)

        guard directExecutor != nil || canExecuteViaMCP else {
            let availableNames = orderedDefinitions.map(\.name).joined(separator: HarnessTokens.commaSeparator)
            let errText = "\(Tokens.unknownToolPrefix)\(call.toolName)\(Tokens.availableToolsInfix)\(availableNames)\(Tokens.directToolHintSuffix)"
            logs.append(
                AgentRuntimeLogRecord(
                    level: .error,
                    actorTag: context.actorTag,
                    message: "\(AgentToolTokens.logToolPrefix)\(AgentToolTokens.singleSpaceString)\(errText)"
                )
            )
            return AgentToolDispatchOutcome(
                result: AgentToolResult(toolCallID: call.id, toolName: call.toolName, content: errText, isError: true),
                argumentSummary: summary,
                emittedLogs: logs
            )
        }

        if !context.contextGraphMode.isEnabled, call.toolName == AgentToolTokens.queryContextToolName {
            let blockMessage = Tokens.contextGraphDisabledError
            logs.append(
                AgentRuntimeLogRecord(
                    level: .warning,
                    actorTag: context.actorTag,
                    message: "\(AgentToolTokens.logToolPrefix)\(AgentToolTokens.singleSpaceString)\(blockMessage)"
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

        return nil
    }

    private func dispatchPreToolHook(
        call: AgentToolCall,
        context: AgentToolExecutionContext,
        summary: String,
        logs: inout [AgentRuntimeLogRecord]
    ) async -> AgentToolDispatchOutcome? {
        let prePayload = AgentHookPayload(
            sessionID: context.sessionID,
            actorTag: context.actorTag,
            eventKind: .preToolUse,
            workspaceAuthority: context.workspaceAuthority,
            activeHookTileIDs: context.activeHookTileIDs,
            targetRelativePath: summary.isEmpty ? call.toolName : summary
        )

        let preDecisions: [AgentHookDecision]
        do {
            preDecisions = try await hookDispatcher.dispatch(
                payload: prePayload,
                authority: context.workspaceAuthority,
                customHooks: context.customHooks
            )
        } catch {
            let reason = error.localizedDescription
            let blockMessage = "\(Tokens.hookBlockedPrefix)\(reason)"
            await auditLogger?.record(
                SecurityAuditEvent(
                    sessionID: context.sessionID,
                    kind: .protectedPathBlocked,
                    summary: blockMessage,
                    target: summary.isEmpty ? call.toolName : summary,
                    tier: nil,
                    metadata: ["tool": call.toolName, "hook": AgentHookEventKind.preToolUse.rawValue]
                )
            )
            return makePreToolBlockedOutcome(
                call: call,
                actorTag: context.actorTag,
                reason: reason,
                summary: summary,
                logs: &logs
            )
        }

        for decision in preDecisions {
            logs.append(contentsOf: decision.emittedLogs)
        }
        guard let blocked = preDecisions.first(where: { !$0.isAllowed }) else {
            return nil
        }

        return makePreToolBlockedOutcome(
            call: call,
            actorTag: context.actorTag,
            reason: blocked.reason ?? Tokens.defaultBlockReason,
            summary: summary,
            logs: &logs
        )
    }

    private func makePreToolBlockedOutcome(
        call: AgentToolCall,
        actorTag: AgentActorTag,
        reason: String,
        summary: String,
        logs: inout [AgentRuntimeLogRecord]
    ) -> AgentToolDispatchOutcome {
        let blockMessage = "\(Tokens.hookBlockedPrefix)\(reason)"
        logs.append(
            AgentRuntimeLogRecord(
                level: .warning,
                actorTag: actorTag,
                message: "\(AgentToolTokens.logToolPrefix)\(AgentToolTokens.singleSpaceString)\(blockMessage)"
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

    private func executeResolvedTool(
        call: AgentToolCall,
        context: AgentToolExecutionContext
    ) async -> AgentToolResult {
        if let directExecutor = executorsByName[call.toolName] {
            return await directExecutor.execute(
                callID: call.id,
                argumentsJSON: call.argumentsJSON,
                context: context
            )
        }
        if let mcpToolExecutor {
            let workspaceRootPath = context.workspaceAuthority.rootDirectoryURL
                .resolvingSymlinksInPath()
                .standardizedFileURL
                .path
            let scope = MCPToolCallExecutor.ExecutionScope(
                workspaceRootPath: workspaceRootPath,
                sessionID: context.workspaceAuthority.sessionID
            )
            return await mcpToolExecutor.execute(
                call: call,
                moduleKind: context.activeModuleKind,
                isExecutionModuleActive: context.isExecutionModuleActive,
                scope: scope
            )
        }
        return AgentToolResult(
            toolCallID: call.id,
            toolName: call.toolName,
            content: Tokens.defaultBlockReason,
            isError: true
        )
    }

    private func handlePostToolEffects(
        call: AgentToolCall,
        toolResult: AgentToolResult,
        context: AgentToolExecutionContext
    ) async {
        guard !toolResult.isError else { return }

        if call.toolName == AgentToolTokens.queryContextToolName,
           let onContextNodeQueried,
           let dict = try? AgentToolArgumentDecoder.decodeObject(from: call.argumentsJSON) {
            let rawNodeID = AgentToolArgumentDecoder.optionalString(AgentToolTokens.nodeIDParam, in: dict)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedID = rawNodeID.flatMap { query in
                query.isEmpty ? nil : (context.contextGraphSnapshot.resolveNode(matching: query)?.id ?? query)
            } ?? context.contextGraphSnapshot.rootIndexNode?.id
            if let resolvedID {
                await onContextNodeQueried(context.sessionID, context.actorTag, resolvedID)
            }
        }

        if let readCacheStore {
            for modifiedPath in toolResult.modifiedRelativePaths {
                readCacheStore.invalidateFile(sessionID: context.sessionID, relativePath: modifiedPath)
            }
        }
    }

    private func appendCompletionLog(
        call: AgentToolCall,
        toolResult: AgentToolResult,
        context: AgentToolExecutionContext,
        summary: String,
        logs: inout [AgentRuntimeLogRecord]
    ) {
        let statusVerb = toolResult.isError ? Tokens.failedVerb : Tokens.completedVerb
        let statusLevel: AgentLogLevel = toolResult.isError ? .warning : .success
        logs.append(
            AgentRuntimeLogRecord(
                level: statusLevel,
                actorTag: context.actorTag,
                message: "\(AgentToolTokens.logToolPrefix)\(AgentToolTokens.singleSpaceString)\(statusVerb)\(AgentToolTokens.singleSpaceString)\(call.toolName)\(Tokens.openParen)\(summary)\(Tokens.closeParen)"
            )
        )
    }

    private func dispatchPostToolHook(
        call: AgentToolCall,
        context: AgentToolExecutionContext,
        summary: String,
        logs: inout [AgentRuntimeLogRecord]
    ) async {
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
    }
}
