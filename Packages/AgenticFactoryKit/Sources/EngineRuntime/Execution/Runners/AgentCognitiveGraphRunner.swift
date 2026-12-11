// ABOUTME: EngineRuntime/Execution/Runners/AgentCognitiveGraphRunner.swift
// ROLE: Координатор когнитивного графа состояний Think ⇄ Decide → Execute с изоляцией веток памяти, Short-Circuit эскалацией и гейтом Foreman.
// BOUNDARIES: Nonisolated-структура; запрещено смешивать ветки Think/Execute/Decide, дублировать failover моделей и привязывать колбэки к @MainActor или AppStrings.
// CONTEXT: Запускается из TurnRunnerBridgeService для графового режима хода, координируя CognitiveBranchContextStore и CognitiveNodeChainExecutor.

package import Domain
import Foundation
import SystemHarness

/// Конфигурация системных промптов и цепочек моделей для трёх узлов когнитивного графа (`Think`, `Decide`, `Execute`).
package struct CognitiveGraphTurnConfiguration: Sendable {
    package let thinkingSystemPrompt: String?
    package let decisionSystemPrompt: String?
    package let executionSystemPrompt: String?
    package let thinkingChain: [LLMModelDescriptor]
    package let decisionChain: [LLMModelDescriptor]
    package let executionChain: [LLMModelDescriptor]
    package let mcpThinkingTools: [AgentToolDefinition]
    package let mcpExecutionTools: [AgentToolDefinition]

    package init(
        thinkingSystemPrompt: String?,
        decisionSystemPrompt: String?,
        executionSystemPrompt: String?,
        thinkingChain: [LLMModelDescriptor],
        decisionChain: [LLMModelDescriptor],
        executionChain: [LLMModelDescriptor],
        mcpThinkingTools: [AgentToolDefinition] = [],
        mcpExecutionTools: [AgentToolDefinition] = []
    ) {
        self.thinkingSystemPrompt = thinkingSystemPrompt
        self.decisionSystemPrompt = decisionSystemPrompt
        self.executionSystemPrompt = executionSystemPrompt
        self.thinkingChain = thinkingChain
        self.decisionChain = decisionChain
        self.executionChain = executionChain
        self.mcpThinkingTools = mcpThinkingTools
        self.mcpExecutionTools = mcpExecutionTools
    }
}

/// Типизированные сообщения ограничений маршрутизации `AgentCognitiveGraphRunner` (`Zero-Hardcode`).
enum CognitiveGraphRunnerTokens: Sendable {
    static let blockedToolInThinkingPrefix = "Tool '"
    static let blockedToolInThinkingSuffix = "' is disabled in the Think node while Execute node is active. You MUST call 'delegate_execution' to delegate new file creation (write_file) or command execution (run_command) to Execute."
}

/// Главный координатор когнитивного графа состояний агента (`Think ⇄ Decide → Execute`).
/// Управляет переходами между узлами `Think`, `Decide` и `Execute`, изолирует диалоговые ветки `Think`/`Execute` (`0`
/// истории в `Decide`)
/// и поддерживает `Short-Circuit` эскалацию пользователю.
package struct AgentCognitiveGraphRunner: Sendable {
    let chainExecutor: CognitiveNodeChainExecutor
    let consultationCoordinator: DecisionConsultationCoordinator
    private let foremanEvaluator: CognitiveLoopForemanEvaluator
    private let executionRunner: CognitiveExecutionNodeRunner
    private let toolDispatcher: any AgentToolDispatching
    let systemHarnessProvider: any SystemHarnessProviding
    private let maxGraphTransitions: Int
    private let maxExecutionNodeIterations: Int

    package init(
        keychainStore: any LLMKeychainStoring,
        llmClient: any LLMStreamingClientProtocol,
        decisionsClient: any LLMDecisionsClientProtocol = URLSessionLLMDecisionsClient(),
        toolDispatcher: any AgentToolDispatching = AgentToolDispatcher(),
        systemHarnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared,
        promptCacheCoordinator: BranchPromptCacheCoordinator = BranchPromptCacheCoordinator(),
        readCacheStore: ToolOutputReadCacheStore = ToolOutputReadCacheStore(),
        rateLimitCoordinator: LLMRateLimitThrottleCoordinator = LLMRateLimitThrottleCoordinator(),
        rateLimitMode: AgentAPIRateLimitMode = .unlimited,
        maxGraphTransitions: Int = AgentToolTokens.maxGraphTransitionsPerTurn,
        maxExecutionNodeIterations: Int = AgentToolTokens.maxExecutionNodeIterations,
        sleepProvider: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        let sharedExecutor = CognitiveNodeChainExecutor(
            keychainStore: keychainStore, llmClient: llmClient, toolDispatcher: toolDispatcher,
            promptCacheCoordinator: promptCacheCoordinator, readCacheStore: readCacheStore,
            rateLimitCoordinator: rateLimitCoordinator, rateLimitMode: rateLimitMode, sleepProvider: sleepProvider
        )
        let sharedDecisionsExecutor = DecisionsChainExecutor(
            keychainStore: keychainStore, decisionsClient: decisionsClient,
            rateLimitCoordinator: rateLimitCoordinator, rateLimitMode: rateLimitMode, sleepProvider: sleepProvider
        )
        let sharedForeman = CognitiveLoopForemanEvaluator(decisionsExecutor: sharedDecisionsExecutor)

        self.chainExecutor = sharedExecutor
        self.consultationCoordinator = DecisionConsultationCoordinator(
            decisionRunner: CognitiveDecisionNodeRunner(decisionsExecutor: sharedDecisionsExecutor)
        )
        self.foremanEvaluator = sharedForeman
        self.executionRunner = CognitiveExecutionNodeRunner(
            chainExecutor: sharedExecutor, foremanEvaluator: sharedForeman,
            systemHarnessProvider: systemHarnessProvider, maxIterations: maxExecutionNodeIterations
        )
        self.toolDispatcher = toolDispatcher
        self.systemHarnessProvider = systemHarnessProvider
        self.maxGraphTransitions = max(1, maxGraphTransitions)
        self.maxExecutionNodeIterations = max(1, maxExecutionNodeIterations)
    }

    package struct TurnCallbacks: Sendable {
        package let onActiveModuleChanged: (@Sendable (AgentModelModuleKind) async -> Void)?
        package let onChunkEmitted: @Sendable (String) async -> Void
        package let onPartialStepReset: @Sendable () async -> Void
        package let onLogEmitted: @Sendable (AgentRuntimeLogRecord) async -> Void
        package let onStepStarted: (@Sendable (ConversationAgentStepItem) async -> Void)?
        package let onStepCompleted: (@Sendable (ConversationAgentStepItem) async -> Void)?
        package let onCaptureFileCheckpoint: (@Sendable (String) async -> Void)?
        package let onBranchTurnRecorded: (@Sendable (AgentModelModuleKind, String, String) async -> Void)?
        package let onTurnCheckpointUpdated: (@Sendable (String, [ConversationAgentStepItem], Int, Bool) async -> Void)?
        package let onStepTelemetryEmitted: (@Sendable (CognitiveStepTelemetryReport) async -> Void)?
        package let onLessonCandidateProposed: (@Sendable (ProjectLessonRecord) async -> Void)?

        package init(
            onActiveModuleChanged: (@Sendable (AgentModelModuleKind) async -> Void)? = nil,
            onChunkEmitted: @escaping @Sendable (String) async -> Void,
            onPartialStepReset: @escaping @Sendable () async -> Void,
            onLogEmitted: @escaping @Sendable (AgentRuntimeLogRecord) async -> Void,
            onStepStarted: (@Sendable (ConversationAgentStepItem) async -> Void)? = nil,
            onStepCompleted: (@Sendable (ConversationAgentStepItem) async -> Void)? = nil,
            onCaptureFileCheckpoint: (@Sendable (String) async -> Void)? = nil,
            onBranchTurnRecorded: (@Sendable (AgentModelModuleKind, String, String) async -> Void)? = nil,
            onTurnCheckpointUpdated: (@Sendable (String, [ConversationAgentStepItem], Int, Bool) async -> Void)? = nil,
            onStepTelemetryEmitted: (@Sendable (CognitiveStepTelemetryReport) async -> Void)? = nil,
            onLessonCandidateProposed: (@Sendable (ProjectLessonRecord) async -> Void)? = nil
        ) {
            self.onActiveModuleChanged = onActiveModuleChanged
            self.onChunkEmitted = onChunkEmitted
            self.onPartialStepReset = onPartialStepReset
            self.onLogEmitted = onLogEmitted
            self.onStepStarted = onStepStarted
            self.onStepCompleted = onStepCompleted
            self.onCaptureFileCheckpoint = onCaptureFileCheckpoint
            self.onBranchTurnRecorded = onBranchTurnRecorded
            self.onTurnCheckpointUpdated = onTurnCheckpointUpdated
            self.onStepTelemetryEmitted = onStepTelemetryEmitted
            self.onLessonCandidateProposed = onLessonCandidateProposed
        }
    }

    /// Запускает полный ход когнитивного графа `Think ⇄ Decide → Execute`.
    package func run(
        actorTag: AgentActorTag,
        initialThinkingMessages: [LLMChatMessage],
        priorBranchHistories: [AgentModelModuleKind: [LLMChatMessage]] = [:],
        configuration: CognitiveGraphTurnConfiguration,
        toolContext: AgentToolExecutionContext?,
        slashCommandDirectiveXML: String? = nil,
        blocksMutatingTools: Bool = false,
        iterationMultiplier: Int = SlashCommandTokens.defaultStandardIterationMultiplier,
        readOnlyMCPToolNames: Set<String> = [],
        callbacks: TurnCallbacks
    ) async -> AgentReActLoopOutcome {
        let graphClock = ContinuousClock()
        let startTime = graphClock.now
        let effectiveInitialThinkingMessages = BranchPromptCacheCoordinator.appendingContextDeltaIfNeeded(
            nil, slashCommandDirectiveBlock: slashCommandDirectiveXML, to: initialThinkingMessages
        )
        let effectiveMaxTransitions = SlashCommandExecutionGate.scaledLimit(
            maxGraphTransitions,
            multiplier: iterationMultiplier
        )
        let effectiveExecutionRunner = makeEffectiveExecutionRunner(iterationMultiplier: iterationMultiplier)
        let (isExecutionNodeActive, thinkingTools, executionNodeTools) = buildNodeToolSets(
            actorTag: actorTag, configuration: configuration, toolContext: toolContext
        )
        let resolvedSessionID = toolContext?.sessionID ?? UUID()
        var loopState = GraphToolLoopMutableState(
            branchStore: CognitiveBranchContextStore(
                thinkingMessages: effectiveInitialThinkingMessages,
                priorBranchHistories: priorBranchHistories
            ),
            liveContextGraph: toolContext?.contextGraphSnapshot ?? .empty
        )
        let loopContext = GraphToolLoopContext(
            sessionID: resolvedSessionID, actorTag: actorTag, configuration: configuration,
            toolContext: toolContext, isExecutionNodeActive: isExecutionNodeActive,
            executionNodeTools: executionNodeTools, effectiveExecutionRunner: effectiveExecutionRunner,
            blocksMutatingTools: blocksMutatingTools, readOnlyMCPToolNames: readOnlyMCPToolNames,
            graphClock: graphClock, startTime: startTime,
            onActiveModuleChanged: callbacks.onActiveModuleChanged, onChunkEmitted: callbacks.onChunkEmitted,
            onLogEmitted: callbacks.onLogEmitted, onStepStarted: callbacks.onStepStarted,
            onStepCompleted: callbacks.onStepCompleted,
            onCaptureFileCheckpoint: callbacks.onCaptureFileCheckpoint,
            onBranchTurnRecorded: callbacks.onBranchTurnRecorded,
            onTurnCheckpointUpdated: callbacks.onTurnCheckpointUpdated,
            onStepTelemetryEmitted: callbacks.onStepTelemetryEmitted,
            onLessonCandidateProposed: callbacks.onLessonCandidateProposed
        )
        return await executeGraphTransitions(
            maxTransitions: effectiveMaxTransitions,
            thinkingTools: thinkingTools,
            state: &loopState,
            context: loopContext,
            callbacks: callbacks
        )
    }

    private func executeGraphTransitions(
        maxTransitions: Int,
        thinkingTools: [AgentToolDefinition],
        state: inout GraphToolLoopMutableState,
        context: GraphToolLoopContext,
        callbacks: TurnCallbacks
    ) async -> AgentReActLoopOutcome {
        for transitionIndex in 1 ... maxTransitions {
            if let terminalOutcome = await runGraphTransition(
                transitionIndex: transitionIndex,
                thinkingTools: thinkingTools,
                state: &state,
                context: context,
                onPartialStepReset: callbacks.onPartialStepReset
            ) {
                return terminalOutcome
            }
        }

        let totalDurationMs = CognitiveNodeChainExecutor.elapsedMilliseconds(
            from: context.startTime,
            using: context.graphClock
        )
        return await DecisionConsultationCoordinator.finalizeTurnOutcome(
            accumulatedResponse: state.totalAccumulatedResponse,
            modifiedRelativePaths: state.allModifiedRelativePaths,
            executedSteps: state.executedSteps,
            totalDurationMilliseconds: totalDurationMs,
            onChunkEmitted: callbacks.onChunkEmitted,
            onTurnCheckpointUpdated: callbacks.onTurnCheckpointUpdated
        )
    }

    private func runGraphTransition(
        transitionIndex: Int,
        thinkingTools: [AgentToolDefinition],
        state: inout GraphToolLoopMutableState,
        context: GraphToolLoopContext,
        onPartialStepReset: @escaping @Sendable () async -> Void
    ) async -> AgentReActLoopOutcome? {
        await context.onActiveModuleChanged?(.thinking)
        let stepOutcome = await executeThinkingStep(
            transitionIndex: transitionIndex,
            thinkingTools: thinkingTools,
            state: state,
            context: context,
            onPartialStepReset: onPartialStepReset
        )

        switch stepOutcome {
        case let .failure(errorMessage):
            await emitFailureCheckpointIfNeeded(state: state, context: context)
            return .failed(errorMessage: errorMessage)

        case let .success(stepText, toolCalls):
            state.totalAccumulatedResponse = CognitiveNodeChainExecutor.combineStepTexts(
                prior: state.totalAccumulatedResponse, addition: stepText
            )
            let currentDurationMs = CognitiveNodeChainExecutor.elapsedMilliseconds(
                from: context.startTime, using: context.graphClock
            )
            if !state.totalAccumulatedResponse.isEmpty || !state.executedSteps.isEmpty {
                await context.onTurnCheckpointUpdated?(
                    state.totalAccumulatedResponse, state.executedSteps,
                    currentDurationMs, !state.allModifiedRelativePaths.isEmpty
                )
            }

            if toolCalls.isEmpty {
                return await DecisionConsultationCoordinator.finalizeTurnOutcome(
                    accumulatedResponse: state.totalAccumulatedResponse,
                    modifiedRelativePaths: state.allModifiedRelativePaths,
                    executedSteps: state.executedSteps,
                    totalDurationMilliseconds: currentDurationMs,
                    onChunkEmitted: context.onChunkEmitted,
                    onTurnCheckpointUpdated: context.onTurnCheckpointUpdated
                )
            }

            state.branchStore.append(
                LLMChatMessage(role: .agent, content: stepText, toolCalls: toolCalls),
                to: .thinking
            )
            return await processGraphToolCalls(toolCalls, state: &state, context: context)
        }
    }

    private func makeEffectiveExecutionRunner(iterationMultiplier: Int) -> CognitiveExecutionNodeRunner {
        guard iterationMultiplier > SlashCommandTokens.defaultStandardIterationMultiplier else {
            return executionRunner
        }
        return CognitiveExecutionNodeRunner(
            chainExecutor: chainExecutor,
            foremanEvaluator: foremanEvaluator,
            systemHarnessProvider: systemHarnessProvider,
            maxIterations: SlashCommandExecutionGate.scaledLimit(
                maxExecutionNodeIterations,
                multiplier: iterationMultiplier
            )
        )
    }

    private func executeThinkingStep(
        transitionIndex: Int,
        thinkingTools: [AgentToolDefinition],
        state: GraphToolLoopMutableState,
        context: GraphToolLoopContext,
        onPartialStepReset: @escaping @Sendable () async -> Void
    ) async -> CognitiveSingleStepOutcome {
        let currentStepsSnapshot = state.executedSteps
        let hasModifiedSnapshot = !state.allModifiedRelativePaths.isEmpty
        return await chainExecutor.executeStepWithFallback(
            CognitiveNodeChainExecutor.StepFallbackRequest(
                sessionID: context.sessionID, actorTag: context.actorTag, moduleKind: .thinking,
                chain: context.configuration.thinkingChain, messages: state.branchStore.messages(for: .thinking),
                systemPrompt: context.configuration.thinkingSystemPrompt, tools: thinkingTools,
                contextGraph: state.liveContextGraph,
                branchIsolatedSavedTokens: state.branchStore.isolatedSavedTokens(excluding: .thinking),
                priorAccumulatedResponse: state.totalAccumulatedResponse,
                canResetEntireMessageOnFailure: transitionIndex == 1 && state.totalAccumulatedResponse
                    .isEmpty && state.executedSteps.isEmpty,
                emitChunksToChat: true
            ),
            callbacks: CognitiveNodeChainExecutor.StepFallbackCallbacks(
                onChunkEmitted: context.onChunkEmitted,
                onPartialStepReset: onPartialStepReset,
                onLogEmitted: context.onLogEmitted,
                onStreamingCheckpoint: { partialCombined in
                    await context.onTurnCheckpointUpdated?(
                        partialCombined, currentStepsSnapshot,
                        CognitiveNodeChainExecutor.elapsedMilliseconds(
                            from: context.startTime, using: context.graphClock
                        ),
                        hasModifiedSnapshot
                    )
                },
                onStepTelemetryEmitted: context.onStepTelemetryEmitted
            )
        )
    }

    private func emitFailureCheckpointIfNeeded(
        state: GraphToolLoopMutableState,
        context: GraphToolLoopContext
    ) async {
        guard !state.totalAccumulatedResponse.isEmpty || !state.executedSteps.isEmpty else { return }
        await context.onTurnCheckpointUpdated?(
            state.totalAccumulatedResponse, state.executedSteps,
            CognitiveNodeChainExecutor.elapsedMilliseconds(from: context.startTime, using: context.graphClock),
            !state.allModifiedRelativePaths.isEmpty
        )
    }

    private func buildNodeToolSets(
        actorTag: AgentActorTag,
        configuration: CognitiveGraphTurnConfiguration,
        toolContext: AgentToolExecutionContext?
    ) -> (isExecutionActive: Bool, thinkingTools: [AgentToolDefinition], executionTools: [AgentToolDefinition]) {
        let blueprint = systemHarnessProvider.blueprint(for: actorTag)
        let workspaceTools: [AgentToolDefinition] = toolContext?.activeWorkspaceTools(
            from: toolDispatcher.registeredDefinitions, blueprint: blueprint
        ) ?? []

        let isExecutionNodeActive = !configuration.executionChain.isEmpty && toolContext != nil
        var thinkingTools: [AgentToolDefinition] = isExecutionNodeActive
            ? workspaceTools.filter { AgentToolKind(rawValue: $0.name)?.isAllowedInThinkingWhenExecutionActive == true }
            : workspaceTools
        if toolContext != nil {
            thinkingTools.append(contentsOf: configuration.mcpThinkingTools)
        }
        if !configuration.decisionChain.isEmpty {
            thinkingTools.append(systemHarnessProvider.cognitiveToolDefinition(for: .consultDecision))
        }
        if isExecutionNodeActive {
            thinkingTools.append(systemHarnessProvider.cognitiveToolDefinition(for: .delegateExecution))
        }
        let executionNodeTools: [AgentToolDefinition] = (toolContext != nil)
            ? (workspaceTools + configuration.mcpExecutionTools) : []

        return (isExecutionNodeActive, thinkingTools, executionNodeTools)
    }
}
