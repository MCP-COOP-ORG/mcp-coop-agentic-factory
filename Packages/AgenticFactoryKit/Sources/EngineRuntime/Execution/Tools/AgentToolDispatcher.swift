// ABOUTME: EngineRuntime/Execution/Tools/AgentToolDispatcher.swift
// ROLE: Реестр и маршрутизатор инструментов кодинг-агента с проверкой предусловий и DisjointPathOwnershipGuard.
// BOUNDARIES: Nonisolated-структура; запрещены прямой файловый/сетевой I/O и UI-логика; хуки и превью делегируются SRP-коллабораторам.
// CONTEXT: Центральная точка исполнения инструментов для CognitiveNodeChainExecutor с интеграцией search_role_blueprints и complete_handoff.

package import Domain
package import EngineSandbox
package import Foundation
import SystemHarness

/// Диспетчер инструментов кодинг-агента, маршрутизирующий вызовы в реестр `AgentToolExecuting` и `MCPToolCallExecutor`.
package struct AgentToolDispatcher: AgentToolDispatching, Sendable {
    private enum Tokens {
        static let unknownToolPrefix = "Unsupported or unregistered tool: "
        static let availableToolsInfix = ". Available workspace tools: "
        static let directToolHintSuffix = ". Call these tools directly."
        static let defaultBlockReason = "Policy denied tool execution."
        static let contextGraphDisabledError =
            "Tool 'query_context' is disabled because Context Graph mode is set to Disabled in Settings."
        static let startedVerb = "Invoking"
        static let completedVerb = "Completed"
        static let failedVerb = "Failed"
        static let openParen = "("
        static let closeParen = ")"
    }

    private let executorsByName: [String: any AgentToolExecuting]
    private let orderedDefinitions: [AgentToolDefinition]
    private let mcpToolExecutor: MCPToolCallExecutor?
    private let disjointPathGuard: DisjointPathOwnershipGuard?
    private let hookPipeline: ToolExecutionHookPipeline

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
        squadOptions: SquadToolDispatcherOptions = SquadToolDispatcherOptions(),
        allowedToolKinds: Set<AgentToolKind>? = nil,
        readCacheStore: ToolOutputReadCacheStore? = nil,
        onContextNodeQueried: (@Sendable (_ sessionID: UUID, _ actorTag: AgentActorTag, _ nodeID: String) async
            -> Void)? = nil
    ) {
        let resolvedScrubber = zeroTrustDependencies.dlpScrubber ?? OutputDLPScrubber()
        var defaultExecutors = Self.makeBaseExecutors(
            BaseExecutorsConfig(
                zeroTrustDependencies: zeroTrustDependencies,
                resolvedScrubber: resolvedScrubber,
                systemHarnessProvider: systemHarnessProvider,
                permissionGate: permissionGate,
                egressProxyEndpointProvider: egressProxyEndpointProvider,
                sandboxExecutor: sandboxExecutor,
                tierRouter: tierRouter,
                routingContextProvider: routingContextProvider,
                shadowDryRunService: shadowDryRunService,
                onShadowDeltaStaged: onShadowDeltaStaged,
                onShadowDeltaAutoCommitted: onShadowDeltaAutoCommitted,
                squadOptions: squadOptions,
                readCacheStore: readCacheStore
            )
        )
        if let handoffBlackboard = squadOptions.handoffBlackboard {
            defaultExecutors.append(
                CompleteHandoffToolExecutor(
                    handoffBlackboard: handoffBlackboard,
                    eventBus: squadOptions.eventBus,
                    hooks: squadOptions.completeHandoffHooks,
                    systemHarnessProvider: systemHarnessProvider
                )
            )
        }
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
        let unfilteredExecutors = executors ?? defaultExecutors
        let registry = Self.buildExecutorRegistry(from: unfilteredExecutors, allowedToolKinds: allowedToolKinds)
        self.executorsByName = registry.executorsByName
        self.orderedDefinitions = registry.definitions
        self.mcpToolExecutor = mcpToolExecutor
        self.disjointPathGuard = squadOptions.disjointPathGuard
        self.hookPipeline = ToolExecutionHookPipeline(
            hookDispatcher: hookDispatcher,
            readCacheStore: readCacheStore,
            auditLogger: zeroTrustDependencies.auditLogger,
            onContextNodeQueried: onContextNodeQueried
        )
    }

    package var registeredDefinitions: [AgentToolDefinition] {
        orderedDefinitions
    }

    package func summarizeArguments(for call: AgentToolCall) -> String {
        AgentToolCallSummarizer.summarize(for: call)
    }

    /// Выполняет вызов инструмента с проверками предусловий, `DisjointPathOwnershipGuard`, хуков и эмиссией логов.
    package func dispatch(
        call: AgentToolCall,
        context: AgentToolExecutionContext
    ) async -> AgentToolDispatchOutcome {
        let summary = summarizeArguments(for: call)
        var logs: [AgentRuntimeLogRecord] = []

        if let rejection = validatePreconditions(call: call, context: context, summary: summary, logs: &logs) {
            return rejection
        }
        if let hookRejection = await hookPipeline.evaluatePreToolHooks(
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
        await hookPipeline.applyPostToolEffects(call: call, toolResult: toolResult, context: context)
        Self.appendCompletionLog(
            call: call,
            toolResult: toolResult,
            actorTag: context.actorTag,
            summary: summary,
            logs: &logs
        )
        await hookPipeline.evaluatePostToolHooks(call: call, context: context, summary: summary, logs: &logs)

        return AgentToolDispatchOutcome(
            result: toolResult,
            argumentSummary: summary,
            emittedLogs: logs
        )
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

    private func validatePreconditions(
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
            return ToolExecutionHookPipeline.makeRejectionOutcome(
                call: call,
                actorTag: context.actorTag,
                level: .error,
                message: errText,
                summary: summary,
                logs: &logs
            )
        }

        if !context.contextGraphMode.isEnabled, call.toolName == AgentToolTokens.queryContextToolName {
            return ToolExecutionHookPipeline.makeRejectionOutcome(
                call: call,
                actorTag: context.actorTag,
                level: .warning,
                message: Tokens.contextGraphDisabledError,
                summary: summary,
                logs: &logs
            )
        }

        if let disjointPathGuard,
           let toolKind = AgentToolKind(rawValue: call.toolName),
           toolKind.isFileMutation,
           let args = try? AgentToolArgumentDecoder.decodeObject(from: call.argumentsJSON),
           let rawPath = AgentToolArgumentDecoder.optionalString(AgentToolTokens.pathParam, in: args),
           let scopeViolation = disjointPathGuard.validateWriteToolTarget(rawPath: rawPath, context: context) {
            return ToolExecutionHookPipeline.makeRejectionOutcome(
                call: call,
                actorTag: context.actorTag,
                level: .warning,
                message: scopeViolation,
                summary: summary,
                logs: &logs
            )
        }

        return nil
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

    private static func appendCompletionLog(
        call: AgentToolCall,
        toolResult: AgentToolResult,
        actorTag: AgentActorTag,
        summary: String,
        logs: inout [AgentRuntimeLogRecord]
    ) {
        let statusVerb = toolResult.isError ? Tokens.failedVerb : Tokens.completedVerb
        let statusLevel: AgentLogLevel = toolResult.isError ? .warning : .success
        logs.append(
            AgentRuntimeLogRecord(
                level: statusLevel,
                actorTag: actorTag,
                message: "\(AgentToolTokens.logToolPrefix)\(AgentToolTokens.singleSpaceString)\(statusVerb)\(AgentToolTokens.singleSpaceString)\(call.toolName)\(Tokens.openParen)\(summary)\(Tokens.closeParen)"
            )
        )
    }

    private struct BaseExecutorsConfig {
        let zeroTrustDependencies: ZeroTrustRuntimeDependencies
        let resolvedScrubber: any OutputDLPScrubbing
        let systemHarnessProvider: any SystemHarnessProviding
        let permissionGate: any CommandPermissionGating?
        let egressProxyEndpointProvider: RunCommandToolExecutor.EgressProxyEndpointProvider?
        let sandboxExecutor: any SandboxExecuting
        let tierRouter: any SandboxTierRouting?
        let routingContextProvider: RunCommandToolExecutor.RoutingContextProvider?
        let shadowDryRunService: any ShadowWorkspaceDryRunning?
        let onShadowDeltaStaged: RunCommandToolExecutor.ShadowDeltaHandler?
        let onShadowDeltaAutoCommitted: RunCommandToolExecutor.ShadowDeltaHandler?
        let squadOptions: SquadToolDispatcherOptions
        let readCacheStore: ToolOutputReadCacheStore?
    }

    private static func makeBaseExecutors(_ config: BaseExecutorsConfig) -> [any AgentToolExecuting] {
        [
            ReadFileToolExecutor(readCacheStore: config.readCacheStore, dlpScrubber: config.resolvedScrubber),
            WriteFileToolExecutor(readCacheStore: config.readCacheStore),
            EditFileToolExecutor(readCacheStore: config.readCacheStore),
            SearchCodebaseToolExecutor(dlpScrubber: config.resolvedScrubber),
            RunCommandToolExecutor(
                dependencies: RunCommandToolDependencies(
                    sandboxExecutor: config.sandboxExecutor,
                    seatbeltRuntime: config.zeroTrustDependencies.seatbeltRuntime,
                    microVMRuntime: config.zeroTrustDependencies.microVMRuntime,
                    permissionGate: config.permissionGate,
                    parallelAuthorBuildGate: config.squadOptions.parallelAuthorBuildGate,
                    egressProxyEndpointProvider: config.egressProxyEndpointProvider,
                    tierRouter: config.tierRouter,
                    routingContextProvider: config.routingContextProvider,
                    shadowDryRunService: config.shadowDryRunService,
                    onShadowDeltaStaged: config.onShadowDeltaStaged,
                    onShadowDeltaAutoCommitted: config.onShadowDeltaAutoCommitted,
                    readCacheStore: config.readCacheStore,
                    zeroSecretGateway: config.zeroTrustDependencies.zeroSecretGateway,
                    dlpScrubber: config.resolvedScrubber,
                    auditLogger: config.zeroTrustDependencies.auditLogger
                )
            ),
            QueryContextToolExecutor(),
            SearchRoleBlueprintsToolExecutor(systemHarnessProvider: config.systemHarnessProvider),
            AdvancePhaseToolExecutor(systemHarnessProvider: config.systemHarnessProvider)
        ]
    }
}
