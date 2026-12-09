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
        state: LoopToolMutableState,
        loopStartTime: ContinuousClock.Instant,
        loopClock: ContinuousClock,
        onTurnCheckpointUpdated: (@Sendable (String, [ConversationAgentStepItem], Int, Bool) async -> Void)?
    ) async {
        guard !state.totalAccumulatedResponse.isEmpty || !state.executedSteps.isEmpty else { return }
        await onTurnCheckpointUpdated?(
            state.totalAccumulatedResponse, state.executedSteps,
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

    func runPendingWorkflowPreActionsIfNeeded(
        state: inout LoopToolMutableState,
        toolContext: AgentToolExecutionContext?,
        onLogEmitted: @escaping @Sendable (AgentRuntimeLogRecord) async -> Void
    ) async {
        let runner = WorkflowPreActionRunner()
        while var machine = state.phaseMachine, machine.needsPreActionsForCurrentPhase() {
            let output = await runner.run(
                phaseID: machine.currentPhase.id,
                preActions: machine.currentPhase.preActions,
                toolContext: toolContext
            )
            for logRecord in output.emittedLogs {
                await onLogEmitted(logRecord)
            }
            if let contextBlock = output.contextBlock, !contextBlock.isEmpty {
                state.conversationMessages.append(LLMChatMessage(role: .user, content: contextBlock))
            }
            machine.markPreActionsCompleted()
            state.phaseMachine = machine
        }
    }

    static func systemPromptWithPhaseDirective(
        _ basePrompt: String?,
        phaseMachine: WorkflowPhaseMachine?
    ) -> String? {
        guard let phaseMachine else {
            return basePrompt
        }
        let directive = phaseMachine.formatActivePhaseDirective()
        guard let trimmedBase = basePrompt?.trimmedNonEmpty else {
            return directive
        }
        return "\(trimmedBase)\(AgentToolTokens.paragraphSeparator)\(directive)"
    }

    struct StepConfigBuildInput {
        let iteration: Int
        let activeModule: AgentModelModuleKind
        let activeChain: [LLMModelDescriptor]
        let setup: LoopSetup
        let chains: LoopModelChains
        let toolContext: AgentToolExecutionContext?
        let mcpToolsByModule: [AgentModelModuleKind: [AgentToolDefinition]]
        let phaseMachine: WorkflowPhaseMachine?
    }

    func buildStepConfig(_ input: StepConfigBuildInput) -> LoopIterationStepConfig {
        let rawActiveTools = input.setup.baseWorkspaceTools
            + ((input.toolContext != nil) ? (input.mcpToolsByModule[input.activeModule] ?? []) : [])
        let activeTools = input.phaseMachine?.filterTools(rawActiveTools) ?? rawActiveTools
        let effectiveSystemPrompt = Self.systemPromptWithPhaseDirective(
            input.chains.systemPrompt,
            phaseMachine: input.phaseMachine
        )
        return LoopIterationStepConfig(
            iteration: input.iteration,
            effectiveMaxIterations: input.setup.effectiveMaxIterations,
            activeChain: input.activeChain,
            systemPrompt: effectiveSystemPrompt,
            activeTools: activeTools
        )
    }
}
