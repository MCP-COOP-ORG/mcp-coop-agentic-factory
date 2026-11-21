// ABOUTME: EngineRuntime/Execution/Runners/AgentReActLoopRunner+StepExecution.swift
// ROLE: Выполнение одиночного шага цикла ReAct, маршрутизация цепочки модуля и фиксация чекпоинта при сбое.
// BOUNDARIES: Запрещены @MainActor, UI-зависимости и прямое управление состоянием вне переданных структур.
// CONTEXT: Выделяет низкоуровневую механику шага и фолбэка маршрутизации из AgentReActLoopRunner.

import Domain
import Foundation

extension AgentReActLoopRunner {
    func executeLoopStep(
        config: LoopIterationStepConfig,
        state: LoopToolMutableState,
        context: LoopToolContext,
        onPartialStepReset: @escaping @Sendable () async -> Void
    ) async -> CognitiveSingleStepOutcome {
        let currentStepsSnapshot = state.executedSteps
        let hasModifiedPathsSnapshot = !state.allModifiedRelativePaths.isEmpty
        return await chainExecutor.executeStepWithFallback(
            CognitiveNodeChainExecutor.StepFallbackRequest(
                sessionID: context.sessionID, actorTag: context.actorTag,
                moduleKind: context.activeModule, chain: config.activeChain,
                messages: state.conversationMessages, systemPrompt: config.systemPrompt, tools: config.activeTools,
                contextGraph: state.liveContextGraph, priorAccumulatedResponse: state.totalAccumulatedResponse,
                canResetEntireMessageOnFailure: config.iteration == SystemHarnessCognitiveRoutePolicy
                    .initialStepIndex && state.totalAccumulatedResponse.isEmpty && state.executedSteps.isEmpty,
                emitChunksToChat: true
            ),
            callbacks: CognitiveNodeChainExecutor.StepFallbackCallbacks(
                onChunkEmitted: context.onChunkEmitted,
                onPartialStepReset: onPartialStepReset,
                onLogEmitted: context.onLogEmitted,
                onStreamingCheckpoint: { partialCombinedResponse in
                    await context.onTurnCheckpointUpdated?(
                        partialCombinedResponse, currentStepsSnapshot,
                        CognitiveNodeChainExecutor.elapsedMilliseconds(
                            from: context.loopStartTime, using: context.loopClock
                        ),
                        hasModifiedPathsSnapshot
                    )
                },
                onStepTelemetryEmitted: context.onStepTelemetryEmitted
            )
        )
    }

    func emitLoopFailureCheckpointIfNeeded(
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

    func resolveStepModuleAndChain(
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
