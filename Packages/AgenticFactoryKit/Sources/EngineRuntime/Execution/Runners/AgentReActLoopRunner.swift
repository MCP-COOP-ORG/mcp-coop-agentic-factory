// ABOUTME: EngineRuntime/Execution/Runners/AgentReActLoopRunner.swift
// ROLE: Изолированный раннер многошагового цикла ReAct (Loop Engineering) с маршрутизацией [THK] -> [EXC], consult_decision и гейтом Foreman.
// BOUNDARIES: Запрещено дублировать failover цепочки моделей, логику Read-Only гейта и привязывать колбэки к @MainActor или AppStrings.
// CONTEXT: Модуль EngineRuntime (Execution) пакета AgenticFactoryKit.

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

    // periphery:ignore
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
    private let maxIterationsOverride: Int?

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
        self.maxIterationsOverride = maxIterations
    }

    /// Запускает цикл `ReAct` (до `effectiveMaxIterations` шагов) с маршрутизацией шага 1 через `[THK]`, шагов `2+`
    /// через `[EXC]` и поддержкой `consult_decision` / `Foreman`.
    // swiftlint:disable:next function_parameter_count
    package func run(
        actorTag: AgentActorTag,
        initialMessages: [LLMChatMessage],
        systemPrompt: String?,
        thinkingChain: [LLMModelDescriptor],
        executionChain: [LLMModelDescriptor],
        decisionChain: [LLMModelDescriptor] = [],
        decisionSystemPrompt: String? = nil,
        toolContext: AgentToolExecutionContext?,
        mcpToolsByModule: [AgentModelModuleKind: [AgentToolDefinition]] = [:],
        slashCommandDirectiveXML: String? = nil,
        blocksMutatingTools: Bool = false,
        iterationMultiplier: Int = SlashCommandTokens.defaultStandardIterationMultiplier,
        readOnlyMCPToolNames: Set<String> = [],
        onActiveModuleChanged: (@Sendable (AgentModelModuleKind) async -> Void)? = nil,
        onChunkEmitted: @escaping @Sendable (String) async -> Void,
        onPartialStepReset: @escaping @Sendable () async -> Void,
        onLogEmitted: @escaping @Sendable (AgentRuntimeLogRecord) async -> Void,
        onStepStarted: (@Sendable (ConversationAgentStepItem) async -> Void)? = nil,
        onStepCompleted: (@Sendable (ConversationAgentStepItem) async -> Void)? = nil,
        onCaptureFileCheckpoint: (@Sendable (String) async -> Void)? = nil,
        onTurnCheckpointUpdated: (@Sendable (String, [ConversationAgentStepItem], Int, Bool) async -> Void)? = nil,
        onStepTelemetryEmitted: (@Sendable (CognitiveStepTelemetryReport) async -> Void)? = nil,
        onWorkspaceToolCompleted: (@Sendable (AgentToolCall, AgentToolResult) async -> Void)? = nil
    ) async -> AgentReActLoopOutcome {
        let loopClock = ContinuousClock()
        let loopStartTime = loopClock.now
        let setup = makeLoopSetup(
            actorTag: actorTag,
            initialMessages: initialMessages,
            slashCommandDirectiveXML: slashCommandDirectiveXML,
            decisionChain: decisionChain,
            toolContext: toolContext,
            iterationMultiplier: iterationMultiplier
        )
        let hasSeparateExecutionChain = !executionChain.isEmpty && (executionChain != thinkingChain)
        let resolvedSessionID = toolContext?.sessionID ?? UUID()
        var loopState = LoopToolMutableState(
            conversationMessages: setup.initialConversation,
            liveContextGraph: toolContext?.contextGraphSnapshot ?? .empty
        )

        for iteration in SystemHarnessCognitiveRoutePolicy.initialStepIndex ... setup.effectiveMaxIterations {
            let (activeModule, activeChain) = resolveStepModuleAndChain(
                for: iteration, routePolicy: setup.routePolicy,
                thinkingChain: thinkingChain, executionChain: executionChain
            )
            await onActiveModuleChanged?(activeModule)

            let activeTools = setup.baseWorkspaceTools
                + ((toolContext != nil) ? (mcpToolsByModule[activeModule] ?? []) : [])
            let loopContext = LoopToolContext(
                sessionID: resolvedSessionID, actorTag: actorTag, activeModule: activeModule,
                hasSeparateExecutionChain: hasSeparateExecutionChain, decisionSystemPrompt: decisionSystemPrompt,
                decisionChain: decisionChain, userObjectiveSummary: setup.userObjectiveSummary,
                toolContext: toolContext, blocksMutatingTools: blocksMutatingTools,
                readOnlyMCPToolNames: readOnlyMCPToolNames, loopClock: loopClock, loopStartTime: loopStartTime,
                onActiveModuleChanged: onActiveModuleChanged, onChunkEmitted: onChunkEmitted,
                onLogEmitted: onLogEmitted, onStepStarted: onStepStarted, onStepCompleted: onStepCompleted,
                onCaptureFileCheckpoint: onCaptureFileCheckpoint, onTurnCheckpointUpdated: onTurnCheckpointUpdated,
                onStepTelemetryEmitted: onStepTelemetryEmitted, onWorkspaceToolCompleted: onWorkspaceToolCompleted
            )
            if let terminalOutcome = await runLoopIteration(
                iteration: iteration, effectiveMaxIterations: setup.effectiveMaxIterations,
                activeChain: activeChain, systemPrompt: systemPrompt, activeTools: activeTools,
                state: &loopState, context: loopContext, onPartialStepReset: onPartialStepReset
            ) {
                return terminalOutcome
            }
        }

        let loopTotalDurationMs = CognitiveNodeChainExecutor.elapsedMilliseconds(from: loopStartTime, using: loopClock)
        return await DecisionConsultationCoordinator.finalizeTurnOutcome(
            accumulatedResponse: loopState.totalAccumulatedResponse,
            modifiedRelativePaths: loopState.allModifiedRelativePaths,
            executedSteps: loopState.executedSteps,
            totalDurationMilliseconds: loopTotalDurationMs,
            onChunkEmitted: onChunkEmitted,
            onTurnCheckpointUpdated: onTurnCheckpointUpdated
        )
    }

    private struct LoopSetup {
        let initialConversation: [LLMChatMessage]
        let userObjectiveSummary: String
        let routePolicy: SystemHarnessCognitiveRoutePolicy
        let effectiveMaxIterations: Int
        let baseWorkspaceTools: [AgentToolDefinition]
    }

    // swiftlint:disable:next function_parameter_count
    private func makeLoopSetup(
        actorTag: AgentActorTag,
        initialMessages: [LLMChatMessage],
        slashCommandDirectiveXML: String?,
        decisionChain: [LLMModelDescriptor],
        toolContext: AgentToolExecutionContext?,
        iterationMultiplier: Int
    ) -> LoopSetup {
        let initialConversation = BranchPromptCacheCoordinator.appendingContextDeltaIfNeeded(
            nil, slashCommandDirectiveBlock: slashCommandDirectiveXML, to: initialMessages
        )
        let userObjectiveSummary = initialMessages.last(where: { $0.role == .user && $0.toolCallID == nil })?
            .content ?? ""
        let blueprint = systemHarnessProvider.blueprint(for: actorTag)
        let routePolicy = blueprint.routePolicy
        let effectiveMaxIterations = max(
            SystemHarnessCognitiveRoutePolicy.initialStepIndex,
            SlashCommandExecutionGate.scaledLimit(
                maxIterationsOverride ?? routePolicy.maxReActIterations,
                multiplier: iterationMultiplier
            )
        )
        let baseWorkspaceTools = buildBaseWorkspaceTools(
            actorTag: actorTag,
            blueprint: blueprint,
            decisionChain: decisionChain,
            toolContext: toolContext
        )
        return LoopSetup(
            initialConversation: initialConversation,
            userObjectiveSummary: userObjectiveSummary,
            routePolicy: routePolicy,
            effectiveMaxIterations: effectiveMaxIterations,
            baseWorkspaceTools: baseWorkspaceTools
        )
    }

    // swiftlint:disable:next function_parameter_count
    private func runLoopIteration(
        iteration: Int,
        effectiveMaxIterations: Int,
        activeChain: [LLMModelDescriptor],
        systemPrompt: String?,
        activeTools: [AgentToolDefinition],
        state: inout LoopToolMutableState,
        context: LoopToolContext,
        onPartialStepReset: @escaping @Sendable () async -> Void
    ) async -> AgentReActLoopOutcome? {
        let stepResult = await executeLoopStep(
            sessionID: context.sessionID, actorTag: context.actorTag, activeModule: context.activeModule,
            activeChain: activeChain, iteration: iteration, systemPrompt: systemPrompt,
            activeTools: activeTools, state: state, loopStartTime: context.loopStartTime,
            loopClock: context.loopClock, onChunkEmitted: context.onChunkEmitted,
            onPartialStepReset: onPartialStepReset, onLogEmitted: context.onLogEmitted,
            onTurnCheckpointUpdated: context.onTurnCheckpointUpdated,
            onStepTelemetryEmitted: context.onStepTelemetryEmitted
        )

        switch stepResult {
        case let .failure(errorMessage):
            await emitLoopFailureCheckpointIfNeeded(
                errorMessage: errorMessage, state: state,
                loopStartTime: context.loopStartTime, loopClock: context.loopClock,
                onTurnCheckpointUpdated: context.onTurnCheckpointUpdated
            )
            return .failed(errorMessage: errorMessage)

        case let .success(stepText, toolCalls):
            return await handleLoopStepSuccess(
                stepText: stepText,
                toolCalls: toolCalls,
                iteration: iteration,
                effectiveMaxIterations: effectiveMaxIterations,
                state: &state,
                context: context
            )
        }
    }

    // swiftlint:disable:next function_parameter_count
    private func handleLoopStepSuccess(
        stepText: String,
        toolCalls: [AgentToolCall],
        iteration: Int,
        effectiveMaxIterations: Int,
        state: inout LoopToolMutableState,
        context: LoopToolContext
    ) async -> AgentReActLoopOutcome? {
        state.totalAccumulatedResponse = CognitiveNodeChainExecutor.combineStepTexts(
            prior: state.totalAccumulatedResponse, addition: stepText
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

        if toolCalls.isEmpty {
            return await DecisionConsultationCoordinator.finalizeTurnOutcome(
                accumulatedResponse: state.totalAccumulatedResponse,
                modifiedRelativePaths: state.allModifiedRelativePaths,
                executedSteps: state.executedSteps,
                totalDurationMilliseconds: loopTotalDurationMs,
                onChunkEmitted: context.onChunkEmitted,
                onTurnCheckpointUpdated: context.onTurnCheckpointUpdated
            )
        }

        let hasDecisionCall = toolCalls.contains { $0.toolName == AgentToolTokens.consultDecisionToolName }
        if context.toolContext == nil, !hasDecisionCall, !context.blocksMutatingTools {
            return .succeeded(
                accumulatedResponse: state.totalAccumulatedResponse,
                modifiedRelativePaths: state.allModifiedRelativePaths,
                executedSteps: state.executedSteps,
                totalDurationMilliseconds: loopTotalDurationMs
            )
        }

        state.conversationMessages.append(LLMChatMessage(role: .agent, content: stepText, toolCalls: toolCalls))
        let (escalation, workspaceResults) = await processLoopToolCalls(
            toolCalls, state: &state, context: context
        )
        if let escalation {
            return escalation
        }
        await evaluateLoopForeman(workspaceResults: workspaceResults, state: &state, context: context)

        if iteration == effectiveMaxIterations {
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
        if actorTag == .mainAgent, !decisionChain.isEmpty {
            tools.append(systemHarnessProvider.cognitiveToolDefinition(for: .consultDecision))
        }
        return tools
    }

    // swiftlint:disable:next function_parameter_count
    private func executeLoopStep(
        sessionID: UUID,
        actorTag: AgentActorTag,
        activeModule: AgentModelModuleKind,
        activeChain: [LLMModelDescriptor],
        iteration: Int,
        systemPrompt: String?,
        activeTools: [AgentToolDefinition],
        state: LoopToolMutableState,
        loopStartTime: ContinuousClock.Instant,
        loopClock: ContinuousClock,
        onChunkEmitted: @escaping @Sendable (String) async -> Void,
        onPartialStepReset: @escaping @Sendable () async -> Void,
        onLogEmitted: @escaping @Sendable (AgentRuntimeLogRecord) async -> Void,
        onTurnCheckpointUpdated: (@Sendable (String, [ConversationAgentStepItem], Int, Bool) async -> Void)?,
        onStepTelemetryEmitted: (@Sendable (CognitiveStepTelemetryReport) async -> Void)?
    ) async -> CognitiveSingleStepOutcome {
        let currentStepsSnapshot = state.executedSteps
        let hasModifiedPathsSnapshot = !state.allModifiedRelativePaths.isEmpty
        return await chainExecutor.executeStepWithFallback(
            sessionID: sessionID, actorTag: actorTag, moduleKind: activeModule, chain: activeChain,
            messages: state.conversationMessages, systemPrompt: systemPrompt, tools: activeTools,
            contextGraph: state.liveContextGraph, priorAccumulatedResponse: state.totalAccumulatedResponse,
            canResetEntireMessageOnFailure: iteration == SystemHarnessCognitiveRoutePolicy
                .initialStepIndex && state.totalAccumulatedResponse.isEmpty && state.executedSteps.isEmpty,
            emitChunksToChat: true, onChunkEmitted: onChunkEmitted,
            onPartialStepReset: onPartialStepReset, onLogEmitted: onLogEmitted,
            onStreamingCheckpoint: { partialCombinedResponse in
                await onTurnCheckpointUpdated?(
                    partialCombinedResponse, currentStepsSnapshot,
                    CognitiveNodeChainExecutor.elapsedMilliseconds(from: loopStartTime, using: loopClock),
                    hasModifiedPathsSnapshot
                )
            },
            onStepTelemetryEmitted: onStepTelemetryEmitted
        )
    }

    private func emitLoopFailureCheckpointIfNeeded(
        errorMessage: String,
        state: LoopToolMutableState,
        loopStartTime: ContinuousClock.Instant,
        loopClock: ContinuousClock,
        onTurnCheckpointUpdated: (@Sendable (String, [ConversationAgentStepItem], Int, Bool) async -> Void)?
    ) async {
        guard !state.totalAccumulatedResponse.isEmpty || !state.executedSteps.isEmpty else { return }
        let combinedFailureText = CognitiveNodeChainExecutor.combineStepTexts(
            prior: state.totalAccumulatedResponse, addition: errorMessage
        )
        await onTurnCheckpointUpdated?(
            combinedFailureText, state.executedSteps,
            CognitiveNodeChainExecutor.elapsedMilliseconds(from: loopStartTime, using: loopClock),
            !state.allModifiedRelativePaths.isEmpty
        )
    }

    private func resolveStepModuleAndChain(
        for iteration: Int,
        routePolicy: SystemHarnessCognitiveRoutePolicy,
        thinkingChain: [LLMModelDescriptor],
        executionChain: [LLMModelDescriptor]
    ) -> (AgentModelModuleKind, [LLMModelDescriptor]) {
        let isInitialStep = (iteration == SystemHarnessCognitiveRoutePolicy.initialStepIndex)
        let targetModule = isInitialStep ? routePolicy.initialStepModule : routePolicy.toolContinuationModule
        let primaryChain = (targetModule == .execution) ? executionChain : thinkingChain
        if !primaryChain.isEmpty {
            return (targetModule, primaryChain)
        }
        guard routePolicy.fallbackToInitialModule else {
            return (targetModule, [])
        }
        let fallbackModule = routePolicy.initialStepModule
        return (fallbackModule, (fallbackModule == .execution) ? executionChain : thinkingChain)
    }
}
