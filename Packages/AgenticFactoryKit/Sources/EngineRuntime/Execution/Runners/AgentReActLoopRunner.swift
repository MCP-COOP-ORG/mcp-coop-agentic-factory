// ABOUTME: EngineRuntime/Execution/Runners/AgentReActLoopRunner.swift
// ROLE: Изолированный раннер многошагового цикла ReAct (Loop Engineering) с маршрутизацией Think -> Execute, consult_decision и гейтом Foreman.
// BOUNDARIES: Nonisolated-структура; запрещено дублировать failover цепочки моделей, логику Read-Only гейта и привязывать колбэки к @MainActor или AppStrings.
// CONTEXT: Запускается из TurnRunnerBridgeService для линейного режима хода и субагентов, опираясь на CognitiveNodeChainExecutor и расширения +StepExecution/+ToolExecution.

package import Domain
import Foundation
import SystemHarness

/// Результат выполнения полного многошагового цикла `ReAct` или когнитивного графа.
package enum AgentReActLoopOutcome: Sendable, Equatable {
    case succeeded(
        accumulatedResponse: String,
        modifiedRelativePaths: [String],
        executedSteps: [ConversationAgentStepItem] = [],
        totalDurationMilliseconds: Int = 0
    )
    case failed(errorMessage: String)

    package var accumulatedResponse: String? {
        if case let .succeeded(resp, _, _, _) = self {
            return resp
        }
        return nil
    }

    package var modifiedRelativePaths: [String]? {
        if case let .succeeded(_, paths, _, _) = self {
            return paths
        }
        return nil
    }

    package var executedSteps: [ConversationAgentStepItem] {
        if case let .succeeded(_, _, steps, _) = self {
            return steps
        }
        return []
    }

    package var totalDurationMilliseconds: Int {
        if case let .succeeded(_, _, _, dur) = self {
            return dur
        }
        return 0
    }
}

/// Изолированный сервис выполнения линейного многошагового цикла `ReAct` (`Loop Engineering`).
/// Переиспользует `CognitiveNodeChainExecutor`, `DecisionConsultationCoordinator` и `CognitiveLoopForemanEvaluator`
/// (`100% DRY`).
package struct AgentReActLoopRunner: Sendable {
    let chainExecutor: CognitiveNodeChainExecutor
    let consultationCoordinator: DecisionConsultationCoordinator
    let foremanEvaluator: CognitiveLoopForemanEvaluator
    private let toolDispatcher: any AgentToolDispatching
    let systemHarnessProvider: any SystemHarnessProviding
    let preActionRunner: WorkflowPreActionRunner
    private let maxIterationsOverride: Int?

    package init(
        keychainStore: any LLMKeychainStoring,
        llmClient: any LLMStreamingClientProtocol,
        decisionsClient: any LLMDecisionsClientProtocol = URLSessionLLMDecisionsClient(),
        toolDispatcher: any AgentToolDispatching = AgentToolDispatcher(),
        systemHarnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared,
        preActionRunner: WorkflowPreActionRunner = WorkflowPreActionRunner(),
        promptCacheCoordinator: BranchPromptCacheCoordinator = BranchPromptCacheCoordinator(),
        readCacheStore: ToolOutputReadCacheStore = ToolOutputReadCacheStore(),
        rateLimitCoordinator: LLMRateLimitThrottleCoordinator = LLMRateLimitThrottleCoordinator(),
        rateLimitMode: AgentAPIRateLimitMode = .unlimited,
        maxIterations: Int? = nil,
        sleepProvider: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.chainExecutor = CognitiveNodeChainExecutor(
            keychainStore: keychainStore,
            llmClient: llmClient,
            toolDispatcher: toolDispatcher,
            promptCacheCoordinator: promptCacheCoordinator,
            readCacheStore: readCacheStore,
            rateLimitCoordinator: rateLimitCoordinator,
            rateLimitMode: rateLimitMode,
            sleepProvider: sleepProvider
        )
        let sharedDecisionsExecutor = DecisionsChainExecutor(
            keychainStore: keychainStore,
            decisionsClient: decisionsClient,
            rateLimitCoordinator: rateLimitCoordinator,
            rateLimitMode: rateLimitMode,
            sleepProvider: sleepProvider
        )
        self.consultationCoordinator = DecisionConsultationCoordinator(decisionsExecutor: sharedDecisionsExecutor)
        self.foremanEvaluator = CognitiveLoopForemanEvaluator(decisionsExecutor: sharedDecisionsExecutor)
        self.toolDispatcher = toolDispatcher
        self.systemHarnessProvider = systemHarnessProvider
        self.preActionRunner = preActionRunner
        self.maxIterationsOverride = maxIterations
    }

    package struct LoopModelChains: Sendable {
        package let thinkingChain: [LLMModelDescriptor]
        package let executionChain: [LLMModelDescriptor]
        package let decisionChain: [LLMModelDescriptor]
        package let systemPrompt: String?
        package let decisionSystemPrompt: String?

        package init(
            thinkingChain: [LLMModelDescriptor],
            executionChain: [LLMModelDescriptor],
            decisionChain: [LLMModelDescriptor] = [],
            systemPrompt: String? = nil,
            decisionSystemPrompt: String? = nil
        ) {
            self.thinkingChain = thinkingChain
            self.executionChain = executionChain
            self.decisionChain = decisionChain
            self.systemPrompt = systemPrompt
            self.decisionSystemPrompt = decisionSystemPrompt
        }
    }

    package struct LoopCallbacks: Sendable {
        package let onActiveModuleChanged: (@Sendable (AgentModelModuleKind) async -> Void)?
        package let onChunkEmitted: @Sendable (String) async -> Void
        package let onPartialStepReset: @Sendable () async -> Void
        package let onLogEmitted: @Sendable (AgentRuntimeLogRecord) async -> Void
        package let onStepStarted: (@Sendable (ConversationAgentStepItem) async -> Void)?
        package let onStepCompleted: (@Sendable (ConversationAgentStepItem) async -> Void)?
        package let onCaptureFileCheckpoint: (@Sendable (String) async -> Void)?
        package let onTurnCheckpointUpdated: (@Sendable (String, [ConversationAgentStepItem], Int, Bool) async -> Void)?
        package let onStepTelemetryEmitted: (@Sendable (CognitiveStepTelemetryReport) async -> Void)?
        package let onWorkspaceToolCompleted: (@Sendable (AgentToolCall, AgentToolResult) async -> Void)?
        package let onLessonCandidateProposed: (@Sendable (ProjectLessonRecord) async -> Void)?

        package init(
            onActiveModuleChanged: (@Sendable (AgentModelModuleKind) async -> Void)? = nil,
            onChunkEmitted: @escaping @Sendable (String) async -> Void,
            onPartialStepReset: @escaping @Sendable () async -> Void,
            onLogEmitted: @escaping @Sendable (AgentRuntimeLogRecord) async -> Void,
            onStepStarted: (@Sendable (ConversationAgentStepItem) async -> Void)? = nil,
            onStepCompleted: (@Sendable (ConversationAgentStepItem) async -> Void)? = nil,
            onCaptureFileCheckpoint: (@Sendable (String) async -> Void)? = nil,
            onTurnCheckpointUpdated: (@Sendable (String, [ConversationAgentStepItem], Int, Bool) async -> Void)? = nil,
            onStepTelemetryEmitted: (@Sendable (CognitiveStepTelemetryReport) async -> Void)? = nil,
            onWorkspaceToolCompleted: (@Sendable (AgentToolCall, AgentToolResult) async -> Void)? = nil,
            onLessonCandidateProposed: (@Sendable (ProjectLessonRecord) async -> Void)? = nil
        ) {
            self.onActiveModuleChanged = onActiveModuleChanged
            self.onChunkEmitted = onChunkEmitted
            self.onPartialStepReset = onPartialStepReset
            self.onLogEmitted = onLogEmitted
            self.onStepStarted = onStepStarted
            self.onStepCompleted = onStepCompleted
            self.onCaptureFileCheckpoint = onCaptureFileCheckpoint
            self.onTurnCheckpointUpdated = onTurnCheckpointUpdated
            self.onStepTelemetryEmitted = onStepTelemetryEmitted
            self.onWorkspaceToolCompleted = onWorkspaceToolCompleted
            self.onLessonCandidateProposed = onLessonCandidateProposed
        }
    }

    /// Запускает цикл `ReAct` (до `effectiveMaxIterations` шагов) с маршрутизацией шага 1 через `Think`, шагов `2+`
    /// через `Execute` и поддержкой `consult_decision` / `Foreman`.
    package func run(
        actorTag: AgentActorTag,
        initialMessages: [LLMChatMessage],
        chains: LoopModelChains,
        toolContext: AgentToolExecutionContext?,
        mcpToolsByModule: [AgentModelModuleKind: [AgentToolDefinition]] = [:],
        slashCommandDirectiveXML: String? = nil,
        blocksMutatingTools: Bool = false,
        iterationMultiplier: Int = SlashCommandTokens.defaultStandardIterationMultiplier,
        readOnlyMCPToolNames: Set<String> = [],
        callbacks: LoopCallbacks
    ) async -> AgentReActLoopOutcome {
        let loopClock = ContinuousClock()
        let loopStartTime = loopClock.now
        let setup = makeLoopSetup(
            LoopSetupInput(
                actorTag: actorTag, initialMessages: initialMessages,
                slashCommandDirectiveXML: slashCommandDirectiveXML, decisionChain: chains.decisionChain,
                toolContext: toolContext, iterationMultiplier: iterationMultiplier
            )
        )
        let hasSeparateExecutionChain = !chains.executionChain
            .isEmpty && (chains.executionChain != chains.thinkingChain)
        let resolvedSessionID = toolContext?.sessionID ?? UUID()
        var loopState = makeInitialLoopState(actorTag: actorTag, setup: setup, toolContext: toolContext)

        for iteration in SystemHarnessCognitiveRoutePolicy.initialStepIndex ... setup.effectiveMaxIterations {
            let (activeModule, activeChain) = resolveStepModuleAndChain(
                for: iteration, routePolicy: setup.routePolicy,
                thinkingChain: chains.thinkingChain, executionChain: chains.executionChain
            )
            await callbacks.onActiveModuleChanged?(activeModule)
            await prepareWorkflowPhaseForStep(
                state: &loopState, toolContext: toolContext, onLogEmitted: callbacks.onLogEmitted
            )

            let stepConfig = buildStepConfig(
                StepConfigBuildInput(
                    iteration: iteration, activeModule: activeModule, activeChain: activeChain,
                    setup: setup, chains: chains, toolContext: toolContext,
                    mcpToolsByModule: mcpToolsByModule, phaseMachine: loopState.phaseMachine
                )
            )
            let loopContext = makeLoopContext(
                LoopContextBuildInput(
                    sessionID: resolvedSessionID, actorTag: actorTag, activeModule: activeModule,
                    hasSeparateExecutionChain: hasSeparateExecutionChain, chains: chains,
                    userObjectiveSummary: setup.userObjectiveSummary, toolContext: toolContext,
                    blocksMutatingTools: blocksMutatingTools, readOnlyMCPToolNames: readOnlyMCPToolNames,
                    loopClock: loopClock, loopStartTime: loopStartTime, callbacks: callbacks
                )
            )
            if let terminalOutcome = await runLoopIteration(
                config: stepConfig, state: &loopState, context: loopContext,
                onPartialStepReset: callbacks.onPartialStepReset
            ) {
                return terminalOutcome
            }
        }
        return await finalizeLoopTail(
            state: loopState,
            loopStartTime: loopStartTime,
            loopClock: loopClock,
            callbacks: callbacks
        )
    }

    private func makeInitialLoopState(
        actorTag: AgentActorTag,
        setup: LoopSetup,
        toolContext: AgentToolExecutionContext?
    ) -> LoopToolMutableState {
        LoopToolMutableState(
            conversationMessages: setup.initialConversation,
            liveContextGraph: toolContext?.contextGraphSnapshot ?? .empty,
            phaseMachine: systemHarnessProvider.resolvedWorkflow(for: actorTag)
                .map { WorkflowPhaseMachine(workflow: $0) }
        )
    }

    private func finalizeLoopTail(
        state: LoopToolMutableState,
        loopStartTime: ContinuousClock.Instant,
        loopClock: ContinuousClock,
        callbacks: LoopCallbacks
    ) async -> AgentReActLoopOutcome {
        let loopTotalDurationMs = CognitiveNodeChainExecutor.elapsedMilliseconds(from: loopStartTime, using: loopClock)
        return await DecisionConsultationCoordinator.finalizeTurnOutcome(
            accumulatedResponse: state.totalAccumulatedResponse,
            modifiedRelativePaths: state.allModifiedRelativePaths, executedSteps: state.executedSteps,
            totalDurationMilliseconds: loopTotalDurationMs, onChunkEmitted: callbacks.onChunkEmitted,
            onTurnCheckpointUpdated: callbacks.onTurnCheckpointUpdated
        )
    }

    private struct LoopContextBuildInput {
        let sessionID: UUID
        let actorTag: AgentActorTag
        let activeModule: AgentModelModuleKind
        let hasSeparateExecutionChain: Bool
        let chains: LoopModelChains
        let userObjectiveSummary: String
        let toolContext: AgentToolExecutionContext?
        let blocksMutatingTools: Bool
        let readOnlyMCPToolNames: Set<String>
        let loopClock: ContinuousClock
        let loopStartTime: ContinuousClock.Instant
        let callbacks: LoopCallbacks
    }

    private func makeLoopContext(_ input: LoopContextBuildInput) -> LoopToolContext {
        LoopToolContext(
            sessionID: input.sessionID, actorTag: input.actorTag, activeModule: input.activeModule,
            hasSeparateExecutionChain: input.hasSeparateExecutionChain,
            decisionSystemPrompt: input.chains.decisionSystemPrompt, decisionChain: input.chains.decisionChain,
            userObjectiveSummary: input.userObjectiveSummary, toolContext: input.toolContext,
            blocksMutatingTools: input.blocksMutatingTools, readOnlyMCPToolNames: input.readOnlyMCPToolNames,
            loopClock: input.loopClock, loopStartTime: input.loopStartTime,
            onActiveModuleChanged: input.callbacks.onActiveModuleChanged,
            onChunkEmitted: input.callbacks.onChunkEmitted,
            onLogEmitted: input.callbacks.onLogEmitted, onStepStarted: input.callbacks.onStepStarted,
            onStepCompleted: input.callbacks.onStepCompleted,
            onCaptureFileCheckpoint: input.callbacks.onCaptureFileCheckpoint,
            onTurnCheckpointUpdated: input.callbacks.onTurnCheckpointUpdated,
            onStepTelemetryEmitted: input.callbacks.onStepTelemetryEmitted,
            onWorkspaceToolCompleted: input.callbacks.onWorkspaceToolCompleted,
            onLessonCandidateProposed: input.callbacks.onLessonCandidateProposed
        )
    }

    private struct LoopSetupInput {
        let actorTag: AgentActorTag
        let initialMessages: [LLMChatMessage]
        let slashCommandDirectiveXML: String?
        let decisionChain: [LLMModelDescriptor]
        let toolContext: AgentToolExecutionContext?
        let iterationMultiplier: Int
    }

    struct LoopSetup {
        let initialConversation: [LLMChatMessage]
        let userObjectiveSummary: String
        let routePolicy: SystemHarnessCognitiveRoutePolicy
        let effectiveMaxIterations: Int
        let baseWorkspaceTools: [AgentToolDefinition]
    }

    struct LoopIterationStepConfig {
        let iteration: Int
        let effectiveMaxIterations: Int
        let activeChain: [LLMModelDescriptor]
        let systemPrompt: String?
        let activeTools: [AgentToolDefinition]
    }

    private struct LoopStepSuccessInput {
        let stepText: String
        let toolCalls: [AgentToolCall]
        let iteration: Int
        let effectiveMaxIterations: Int
    }

    private func makeLoopSetup(_ input: LoopSetupInput) -> LoopSetup {
        let initialConversation = BranchPromptCacheCoordinator.appendingContextDeltaIfNeeded(
            nil, slashCommandDirectiveBlock: input.slashCommandDirectiveXML, to: input.initialMessages
        )
        let userObjectiveSummary = input.initialMessages.last(where: { $0.role == .user && $0.toolCallID == nil })?
            .content ?? ""
        let blueprint = systemHarnessProvider.blueprint(for: input.actorTag)
        let routePolicy = blueprint.routePolicy
        let effectiveMaxIterations = max(
            SystemHarnessCognitiveRoutePolicy.initialStepIndex,
            SlashCommandExecutionGate.scaledLimit(
                maxIterationsOverride ?? routePolicy.maxReActIterations,
                multiplier: input.iterationMultiplier
            )
        )
        let baseWorkspaceTools = buildBaseWorkspaceTools(
            actorTag: input.actorTag,
            blueprint: blueprint,
            decisionChain: input.decisionChain,
            toolContext: input.toolContext
        )
        return LoopSetup(
            initialConversation: initialConversation,
            userObjectiveSummary: userObjectiveSummary,
            routePolicy: routePolicy,
            effectiveMaxIterations: effectiveMaxIterations,
            baseWorkspaceTools: baseWorkspaceTools
        )
    }

    private func runLoopIteration(
        config: LoopIterationStepConfig,
        state: inout LoopToolMutableState,
        context: LoopToolContext,
        onPartialStepReset: @escaping @Sendable () async -> Void
    ) async -> AgentReActLoopOutcome? {
        let stepResult = await executeLoopStep(
            config: config,
            state: state,
            context: context,
            onPartialStepReset: onPartialStepReset
        )

        switch stepResult {
        case let .failure(errorMessage):
            await emitLoopFailureCheckpointIfNeeded(
                state: state,
                loopStartTime: context.loopStartTime, loopClock: context.loopClock,
                onTurnCheckpointUpdated: context.onTurnCheckpointUpdated
            )
            return .failed(errorMessage: errorMessage)

        case let .success(stepText, toolCalls):
            return await handleLoopStepSuccess(
                LoopStepSuccessInput(
                    stepText: stepText,
                    toolCalls: toolCalls,
                    iteration: config.iteration,
                    effectiveMaxIterations: config.effectiveMaxIterations
                ),
                state: &state,
                context: context
            )
        }
    }

    private func handleLoopStepSuccess(
        _ input: LoopStepSuccessInput,
        state: inout LoopToolMutableState,
        context: LoopToolContext
    ) async -> AgentReActLoopOutcome? {
        state.totalAccumulatedResponse = CognitiveNodeChainExecutor.combineStepTexts(
            prior: state.totalAccumulatedResponse, addition: input.stepText
        )
        let loopTotalDurationMs = CognitiveNodeChainExecutor.elapsedMilliseconds(
            from: context.loopStartTime, using: context.loopClock
        )
        if !state.totalAccumulatedResponse.isEmpty || !state.executedSteps.isEmpty {
            await context.onTurnCheckpointUpdated?(
                state.totalAccumulatedResponse, state.executedSteps,
                loopTotalDurationMs, !state.allModifiedRelativePaths.isEmpty
            )
        }

        if input.toolCalls.isEmpty {
            if state.phaseMachine != nil {
                return handlePrematureWorkflowExit(stepText: input.stepText, state: &state)
            }
            return await DecisionConsultationCoordinator.finalizeTurnOutcome(
                accumulatedResponse: state.totalAccumulatedResponse,
                modifiedRelativePaths: state.allModifiedRelativePaths,
                executedSteps: state.executedSteps,
                totalDurationMilliseconds: loopTotalDurationMs,
                onChunkEmitted: context.onChunkEmitted,
                onTurnCheckpointUpdated: context.onTurnCheckpointUpdated
            )
        }

        let hasDecisionCall = input.toolCalls.contains { $0.toolName == AgentToolTokens.consultDecisionToolName }
        if context.toolContext == nil, !hasDecisionCall, !context.blocksMutatingTools {
            return .succeeded(
                accumulatedResponse: state.totalAccumulatedResponse,
                modifiedRelativePaths: state.allModifiedRelativePaths,
                executedSteps: state.executedSteps,
                totalDurationMilliseconds: loopTotalDurationMs
            )
        }

        state.conversationMessages.append(
            LLMChatMessage(role: .agent, content: input.stepText, toolCalls: input.toolCalls)
        )
        let (escalation, workspaceResults) = await processLoopToolCalls(
            input.toolCalls, state: &state, context: context
        )
        if let escalation {
            return escalation
        }
        await evaluateLoopForeman(workspaceResults: workspaceResults, state: &state, context: context)

        if input.iteration == input.effectiveMaxIterations {
            await context.onLogEmitted(
                AgentRuntimeLogRecord(
                    level: .warning,
                    actorTag: context.actorTag,
                    message: systemHarnessProvider.maxReActIterationsReachedNotice
                )
            )
        }
        return nil
    }

    private func buildBaseWorkspaceTools(
        actorTag: AgentActorTag,
        blueprint: any SystemHarnessBlueprintProtocol,
        decisionChain: [LLMModelDescriptor],
        toolContext: AgentToolExecutionContext?
    ) -> [AgentToolDefinition] {
        var tools = toolContext?.activeWorkspaceTools(
            from: toolDispatcher.registeredDefinitions,
            blueprint: blueprint
        ) ?? []
        if actorTag.isDefaultRoot, !decisionChain.isEmpty {
            tools.append(systemHarnessProvider.cognitiveToolDefinition(for: .consultDecision))
        }
        return tools
    }
}
