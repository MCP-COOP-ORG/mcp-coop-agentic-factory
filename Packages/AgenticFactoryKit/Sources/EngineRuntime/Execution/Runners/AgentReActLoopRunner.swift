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
    private let chainExecutor: CognitiveNodeChainExecutor
    private let consultationCoordinator: DecisionConsultationCoordinator
    private let foremanEvaluator: CognitiveLoopForemanEvaluator
    private let toolDispatcher: any AgentToolDispatching
    private let systemHarnessProvider: any SystemHarnessProviding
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
        var conversationMessages = BranchPromptCacheCoordinator.appendingContextDeltaIfNeeded(
            nil,
            slashCommandDirectiveBlock: slashCommandDirectiveXML,
            to: initialMessages
        )
        var totalAccumulatedResponse = ""
        var allModifiedRelativePaths: [String] = []
        var executedSteps: [ConversationAgentStepItem] = []
        var foremanState = ForemanTrackerState()
        let userObjectiveSummary = initialMessages.last(where: { $0.role == .user && $0.toolCallID == nil })?
            .content ?? ""

        let blueprint = systemHarnessProvider.blueprint(for: actorTag)
        let routePolicy = blueprint.routePolicy
        let baseMaxIterations = maxIterationsOverride ?? routePolicy.maxReActIterations
        let effectiveMaxIterations = max(
            SystemHarnessCognitiveRoutePolicy.initialStepIndex,
            SlashCommandExecutionGate.scaledLimit(baseMaxIterations, multiplier: iterationMultiplier)
        )

        var baseWorkspaceTools: [AgentToolDefinition] = toolContext?.activeWorkspaceTools(
            from: toolDispatcher.registeredDefinitions,
            blueprint: blueprint
        ) ?? []
        if actorTag == .mainAgent, !decisionChain.isEmpty {
            baseWorkspaceTools.append(systemHarnessProvider.cognitiveToolDefinition(for: .consultDecision))
        }

        let hasSeparateExecutionChain = !executionChain.isEmpty && (executionChain != thinkingChain)
        let resolvedSessionID = toolContext?.sessionID ?? UUID()
        var liveContextGraph = toolContext?.contextGraphSnapshot ?? .empty

        for iteration in SystemHarnessCognitiveRoutePolicy.initialStepIndex ... effectiveMaxIterations {
            let (activeModule, activeChain) = resolveStepModuleAndChain(
                for: iteration,
                routePolicy: routePolicy,
                thinkingChain: thinkingChain,
                executionChain: executionChain
            )
            await onActiveModuleChanged?(activeModule)

            let moduleMCPTools = (toolContext != nil) ? (mcpToolsByModule[activeModule] ?? []) : []
            let activeTools = baseWorkspaceTools + moduleMCPTools

            let priorResponseSnapshot = totalAccumulatedResponse
            let currentStepsSnapshot = executedSteps
            let hasModifiedPathsSnapshot = !allModifiedRelativePaths.isEmpty

            let stepResult = await chainExecutor.executeStepWithFallback(
                sessionID: resolvedSessionID,
                actorTag: actorTag,
                moduleKind: activeModule,
                chain: activeChain,
                messages: conversationMessages,
                systemPrompt: systemPrompt,
                tools: activeTools,
                contextGraph: liveContextGraph,
                priorAccumulatedResponse: priorResponseSnapshot,
                canResetEntireMessageOnFailure: iteration == SystemHarnessCognitiveRoutePolicy
                    .initialStepIndex && totalAccumulatedResponse.isEmpty && executedSteps.isEmpty,
                emitChunksToChat: true,
                onChunkEmitted: onChunkEmitted,
                onPartialStepReset: onPartialStepReset,
                onLogEmitted: onLogEmitted,
                onStreamingCheckpoint: { partialCombinedResponse in
                    await onTurnCheckpointUpdated?(
                        partialCombinedResponse,
                        currentStepsSnapshot,
                        CognitiveNodeChainExecutor.elapsedMilliseconds(from: loopStartTime, using: loopClock),
                        hasModifiedPathsSnapshot
                    )
                },
                onStepTelemetryEmitted: onStepTelemetryEmitted
            )

            switch stepResult {
            case let .failure(errorMessage):
                if !totalAccumulatedResponse.isEmpty || !executedSteps.isEmpty {
                    let combinedFailureText = CognitiveNodeChainExecutor.combineStepTexts(
                        prior: totalAccumulatedResponse,
                        addition: errorMessage
                    )
                    await onTurnCheckpointUpdated?(
                        combinedFailureText,
                        executedSteps,
                        CognitiveNodeChainExecutor.elapsedMilliseconds(from: loopStartTime, using: loopClock),
                        !allModifiedRelativePaths.isEmpty
                    )
                }
                return .failed(errorMessage: errorMessage)

            case let .success(stepText, toolCalls):
                totalAccumulatedResponse = CognitiveNodeChainExecutor.combineStepTexts(
                    prior: totalAccumulatedResponse,
                    addition: stepText
                )

                let loopTotalDurationMs = CognitiveNodeChainExecutor.elapsedMilliseconds(
                    from: loopStartTime,
                    using: loopClock
                )
                if !totalAccumulatedResponse.isEmpty || !executedSteps.isEmpty {
                    await onTurnCheckpointUpdated?(
                        totalAccumulatedResponse,
                        executedSteps,
                        loopTotalDurationMs,
                        !allModifiedRelativePaths.isEmpty
                    )
                }

                if toolCalls.isEmpty {
                    return await DecisionConsultationCoordinator.finalizeTurnOutcome(
                        accumulatedResponse: totalAccumulatedResponse,
                        modifiedRelativePaths: allModifiedRelativePaths,
                        executedSteps: executedSteps,
                        totalDurationMilliseconds: loopTotalDurationMs,
                        onChunkEmitted: onChunkEmitted,
                        onTurnCheckpointUpdated: onTurnCheckpointUpdated
                    )
                }

                let hasDecisionConsultationCall = toolCalls
                    .contains { $0.toolName == AgentToolTokens.consultDecisionToolName }
                if toolContext == nil, !hasDecisionConsultationCall, !blocksMutatingTools {
                    return .succeeded(
                        accumulatedResponse: totalAccumulatedResponse,
                        modifiedRelativePaths: allModifiedRelativePaths,
                        executedSteps: executedSteps,
                        totalDurationMilliseconds: loopTotalDurationMs
                    )
                }

                conversationMessages.append(
                    LLMChatMessage(
                        role: .agent,
                        content: stepText,
                        toolCalls: toolCalls
                    )
                )

                var iterationWorkspaceToolResults: [AgentToolResult] = []
                var callIndex = 0
                while callIndex < toolCalls.count {
                    let call = toolCalls[callIndex]
                    if let blockedResult = SlashCommandExecutionGate.interceptToolCallIfNeeded(
                        call,
                        blocksMutatingTools: blocksMutatingTools,
                        allowedReadOnlyMCPToolNames: readOnlyMCPToolNames,
                        systemHarnessProvider: systemHarnessProvider
                    ) {
                        let gateStep = await DecisionConsultationCoordinator.emitReadOnlyGateStep(
                            toolName: call.toolName,
                            detailContent: blockedResult.content,
                            onStepStarted: onStepStarted,
                            onStepCompleted: onStepCompleted
                        )
                        executedSteps.append(gateStep)

                        await onTurnCheckpointUpdated?(
                            totalAccumulatedResponse,
                            executedSteps,
                            CognitiveNodeChainExecutor.elapsedMilliseconds(from: loopStartTime, using: loopClock),
                            !allModifiedRelativePaths.isEmpty
                        )

                        conversationMessages.append(LLMChatMessage.toolResult(blockedResult))
                        callIndex += 1
                        continue
                    }

                    if call.toolName == AgentToolTokens.consultDecisionToolName {
                        let consultationOutcome = await consultationCoordinator.consult(
                            sessionID: resolvedSessionID,
                            actorTag: actorTag,
                            returnModule: activeModule,
                            toolCall: call,
                            decisionSystemPrompt: decisionSystemPrompt,
                            decisionChain: decisionChain,
                            isReadOnlyMode: blocksMutatingTools,
                            onActiveModuleChanged: onActiveModuleChanged,
                            onStepStarted: onStepStarted,
                            onStepCompleted: onStepCompleted,
                            onLogEmitted: onLogEmitted,
                            onStepTelemetryEmitted: onStepTelemetryEmitted
                        )

                        switch consultationOutcome {
                        case let .shortCircuitEscalateToUser(escalationText, completedStep):
                            executedSteps.append(completedStep)
                            let finalDuration = CognitiveNodeChainExecutor.elapsedMilliseconds(
                                from: loopStartTime,
                                using: loopClock
                            )
                            return await DecisionConsultationCoordinator.applyShortCircuitEscalation(
                                escalationText: escalationText,
                                priorAccumulatedResponse: totalAccumulatedResponse,
                                executedSteps: executedSteps,
                                modifiedRelativePaths: allModifiedRelativePaths,
                                totalDurationMilliseconds: finalDuration,
                                onChunkEmitted: onChunkEmitted,
                                onTurnCheckpointUpdated: onTurnCheckpointUpdated
                            )

                        case let .toolResult(resultPayload, completedStep):
                            executedSteps.append(completedStep)
                            conversationMessages.append(LLMChatMessage.toolResult(resultPayload))
                            await onTurnCheckpointUpdated?(
                                totalAccumulatedResponse,
                                executedSteps,
                                CognitiveNodeChainExecutor.elapsedMilliseconds(from: loopStartTime, using: loopClock),
                                !allModifiedRelativePaths.isEmpty
                            )
                            callIndex += 1
                            continue
                        }
                    }

                    guard let toolContext else {
                        callIndex += 1
                        continue
                    }

                    let stepToolContext = toolContext.withCognitiveRouting(
                        moduleKind: activeModule,
                        isExecutionModuleActive: hasSeparateExecutionChain
                    ).withContextGraph(liveContextGraph)

                    let chunkOutcome = await chainExecutor.executeNextWorkspaceOrFanOutChunk(
                        toolCalls: toolCalls,
                        startingAt: callIndex,
                        toolContext: stepToolContext,
                        systemHarnessProvider: systemHarnessProvider,
                        canIncludeInSubagentBatch: { candidate in
                            candidate.toolName != AgentToolTokens.consultDecisionToolName &&
                                SlashCommandExecutionGate.interceptToolCallIfNeeded(
                                    candidate,
                                    blocksMutatingTools: blocksMutatingTools,
                                    allowedReadOnlyMCPToolNames: readOnlyMCPToolNames,
                                    systemHarnessProvider: systemHarnessProvider
                                ) == nil
                        },
                        onStepStarted: onStepStarted,
                        onStepCompleted: onStepCompleted,
                        onCaptureFileCheckpoint: onCaptureFileCheckpoint,
                        onLogEmitted: onLogEmitted,
                        onWorkspaceToolCompleted: onWorkspaceToolCompleted
                    )

                    for (toolResult, completedStep) in chunkOutcome.outcomes {
                        executedSteps.append(completedStep)
                        iterationWorkspaceToolResults.append(toolResult)
                        CognitiveNodeChainExecutor.appendUniqueModifiedPaths(
                            from: toolResult,
                            into: &allModifiedRelativePaths
                        )
                        conversationMessages.append(LLMChatMessage.toolResult(toolResult))
                    }
                    if let updatedGraph = chunkOutcome.updatedContextGraph {
                        liveContextGraph = updatedGraph
                    }
                    await onTurnCheckpointUpdated?(
                        totalAccumulatedResponse,
                        executedSteps,
                        CognitiveNodeChainExecutor.elapsedMilliseconds(from: loopStartTime, using: loopClock),
                        !allModifiedRelativePaths.isEmpty
                    )
                    callIndex = chunkOutcome.nextCallIndex
                }

                foremanState.recordIterationToolResults(iterationWorkspaceToolResults)
                let foremanDirective = await foremanEvaluator.evaluateIfNeeded(
                    sessionID: resolvedSessionID,
                    actorTag: actorTag,
                    returnModule: activeModule,
                    objectiveSummary: userObjectiveSummary,
                    decisionChain: decisionChain,
                    state: &foremanState,
                    onActiveModuleChanged: onActiveModuleChanged,
                    onStepStarted: onStepStarted,
                    onStepCompleted: onStepCompleted,
                    onLogEmitted: onLogEmitted,
                    onStepTelemetryEmitted: onStepTelemetryEmitted
                )
                if case let .abortTrajectory(reason, completedForemanStep) = foremanDirective {
                    if let completedForemanStep {
                        executedSteps.append(completedForemanStep)
                        await onTurnCheckpointUpdated?(
                            totalAccumulatedResponse,
                            executedSteps,
                            CognitiveNodeChainExecutor.elapsedMilliseconds(from: loopStartTime, using: loopClock),
                            !allModifiedRelativePaths.isEmpty
                        )
                    }
                    if let lastToolIndex = conversationMessages.lastIndex(where: { $0.toolCallID != nil }) {
                        let trailingToolMessage = conversationMessages[lastToolIndex]
                        let resetDirective = CognitiveLoopForemanEvaluator
                            .formatLoopStrategyResetDirective(reason: reason)
                        conversationMessages[lastToolIndex] = trailingToolMessage.replacingContent(
                            trailingToolMessage.content + resetDirective
                        )
                    }
                }

                if iteration == effectiveMaxIterations {
                    await onLogEmitted(
                        AgentRuntimeLogRecord(
                            level: .warning,
                            actorTag: actorTag,
                            message: systemHarnessProvider.maxReActIterationsReachedNotice
                        )
                    )
                }
            }
        }

        let loopTotalDurationMs = CognitiveNodeChainExecutor.elapsedMilliseconds(from: loopStartTime, using: loopClock)
        return await DecisionConsultationCoordinator.finalizeTurnOutcome(
            accumulatedResponse: totalAccumulatedResponse,
            modifiedRelativePaths: allModifiedRelativePaths,
            executedSteps: executedSteps,
            totalDurationMilliseconds: loopTotalDurationMs,
            onChunkEmitted: onChunkEmitted,
            onTurnCheckpointUpdated: onTurnCheckpointUpdated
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
