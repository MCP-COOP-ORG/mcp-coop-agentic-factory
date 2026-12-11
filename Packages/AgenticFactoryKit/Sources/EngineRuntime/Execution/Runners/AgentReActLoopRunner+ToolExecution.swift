// ABOUTME: EngineRuntime/Execution/Runners/AgentReActLoopRunner+ToolExecution.swift
// ROLE: Обработка вызовов инструментов, консультаций Decide и контроля Foreman внутри линейного ReAct-цикла.
// BOUNDARIES: Nonisolated-расширение AgentReActLoopRunner; запрещены UI-зависимости, @MainActor и дублирование логики failover.
// CONTEXT: Связывает шаги AgentReActLoopRunner с CognitiveNodeChainExecutor, DecisionConsultationCoordinator и CognitiveLoopForemanEvaluator.

import Domain
import Foundation
import SystemHarness

extension AgentReActLoopRunner {
    struct LoopToolMutableState {
        var conversationMessages: [LLMChatMessage]
        var totalAccumulatedResponse: String = ""
        var allModifiedRelativePaths: [String] = []
        var executedSteps: [ConversationAgentStepItem] = []
        var foremanState = ForemanTrackerState()
        var liveContextGraph: ContextGraphSnapshot
        var phaseMachine: WorkflowPhaseMachine?
    }

    struct LoopToolContext {
        let sessionID: UUID
        let actorTag: AgentActorTag
        let activeModule: AgentModelModuleKind
        let hasSeparateExecutionChain: Bool
        let decisionSystemPrompt: String?
        let decisionChain: [LLMModelDescriptor]
        let userObjectiveSummary: String
        let toolContext: AgentToolExecutionContext?
        let blocksMutatingTools: Bool
        let readOnlyMCPToolNames: Set<String>
        let loopClock: ContinuousClock
        let loopStartTime: ContinuousClock.Instant
        let onActiveModuleChanged: (@Sendable (AgentModelModuleKind) async -> Void)?
        let onChunkEmitted: @Sendable (String) async -> Void
        let onLogEmitted: @Sendable (AgentRuntimeLogRecord) async -> Void
        let onStepStarted: (@Sendable (ConversationAgentStepItem) async -> Void)?
        let onStepCompleted: (@Sendable (ConversationAgentStepItem) async -> Void)?
        let onCaptureFileCheckpoint: (@Sendable (String) async -> Void)?
        let onTurnCheckpointUpdated: (@Sendable (String, [ConversationAgentStepItem], Int, Bool) async -> Void)?
        let onStepTelemetryEmitted: (@Sendable (CognitiveStepTelemetryReport) async -> Void)?
        let onWorkspaceToolCompleted: (@Sendable (AgentToolCall, AgentToolResult) async -> Void)?
        let onLessonCandidateProposed: (@Sendable (ProjectLessonRecord) async -> Void)?
    }

    func processLoopToolCalls(
        _ toolCalls: [AgentToolCall],
        state: inout LoopToolMutableState,
        context: LoopToolContext
    ) async -> (escalationOutcome: AgentReActLoopOutcome?, workspaceResults: [AgentToolResult]) {
        var iterationWorkspaceToolResults: [AgentToolResult] = []
        var callIndex = 0
        while callIndex < toolCalls.count {
            let call = toolCalls[callIndex]
            if await interceptReadOnlySlashGate(call, state: &state, context: context) {
                callIndex += 1
                continue
            }

            switch await interceptWorkflowPhaseToolCall(call, state: &state, context: context) {
            case .allowed:
                break
            case .blocked:
                callIndex += 1
                continue
            case let .escalated(escalation):
                return (escalation, iterationWorkspaceToolResults)
            }

            if call.toolName == AgentToolTokens.consultDecisionToolName {
                if let escalation = await handleLoopDecisionConsultation(
                    call: call,
                    state: &state,
                    context: context
                ) {
                    return (escalation, iterationWorkspaceToolResults)
                }
                callIndex += 1
                continue
            }

            guard let toolContext = context.toolContext else {
                callIndex += 1
                continue
            }

            callIndex = await executeLoopWorkspaceChunk(
                slice: ToolCallSlice(toolCalls: toolCalls, callIndex: callIndex),
                toolContext: toolContext,
                state: &state,
                context: context,
                iterationWorkspaceToolResults: &iterationWorkspaceToolResults
            )
        }

        return await (
            applyWorkflowPhaseTransitionsIfNeeded(
                calls: toolCalls,
                workspaceResults: iterationWorkspaceToolResults,
                state: &state,
                context: context
            ),
            iterationWorkspaceToolResults
        )
    }

    private struct ToolCallSlice {
        let toolCalls: [AgentToolCall]
        let callIndex: Int
    }

    private func executeLoopWorkspaceChunk(
        slice: ToolCallSlice,
        toolContext: AgentToolExecutionContext,
        state: inout LoopToolMutableState,
        context: LoopToolContext,
        iterationWorkspaceToolResults: inout [AgentToolResult]
    ) async -> Int {
        let toolCalls = slice.toolCalls
        let callIndex = slice.callIndex
        let stepToolContext = toolContext.withCognitiveRouting(
            moduleKind: context.activeModule,
            isExecutionModuleActive: context.hasSeparateExecutionChain
        ).withContextGraph(state.liveContextGraph)
            .withWorkflowVerificationState(state.phaseMachine?.verificationState ?? .notApplicable)

        let chunkOutcome = await chainExecutor.executeNextWorkspaceOrFanOutChunk(
            toolCalls: toolCalls,
            startingAt: callIndex,
            toolContext: stepToolContext,
            systemHarnessProvider: systemHarnessProvider,
            canIncludeInSubagentBatch: { candidate in
                candidate.toolName != AgentToolTokens.consultDecisionToolName &&
                    SlashCommandExecutionGate.interceptToolCallIfNeeded(
                        candidate,
                        blocksMutatingTools: context.blocksMutatingTools,
                        allowedReadOnlyMCPToolNames: context.readOnlyMCPToolNames,
                        systemHarnessProvider: systemHarnessProvider
                    ) == nil &&
                    (state.phaseMachine?.isToolCallAllowed(candidate.toolName) ?? true)
            },
            callbacks: CognitiveNodeChainExecutor.WorkspaceChunkCallbacks(
                onStepStarted: context.onStepStarted,
                onStepCompleted: context.onStepCompleted,
                onCaptureFileCheckpoint: context.onCaptureFileCheckpoint,
                onLogEmitted: context.onLogEmitted,
                onWorkspaceToolCompleted: context.onWorkspaceToolCompleted
            )
        )

        for (toolResult, completedStep) in chunkOutcome.outcomes {
            state.executedSteps.append(completedStep)
            iterationWorkspaceToolResults.append(toolResult)
            CognitiveNodeChainExecutor.appendUniqueModifiedPaths(
                from: toolResult,
                into: &state.allModifiedRelativePaths
            )
            state.conversationMessages.append(LLMChatMessage.toolResult(toolResult))
        }
        if let updatedGraph = chunkOutcome.updatedContextGraph {
            state.liveContextGraph = updatedGraph
        }
        await emitLoopCheckpoint(state: state, context: context)
        return chunkOutcome.nextCallIndex
    }

    private func handleLoopDecisionConsultation(
        call: AgentToolCall,
        state: inout LoopToolMutableState,
        context: LoopToolContext
    ) async -> AgentReActLoopOutcome? {
        let consultationOutcome = await consultationCoordinator.consult(
            DecisionConsultationCoordinator.ConsultationRequest(
                sessionID: context.sessionID,
                actorTag: context.actorTag,
                returnModule: context.activeModule,
                toolCall: call,
                decisionSystemPrompt: context.decisionSystemPrompt,
                decisionChain: context.decisionChain,
                isReadOnlyMode: context.blocksMutatingTools
            ),
            onActiveModuleChanged: context.onActiveModuleChanged,
            callbacks: CognitiveDecisionNodeRunner.Callbacks(
                onStepStarted: context.onStepStarted,
                onStepCompleted: context.onStepCompleted,
                onLogEmitted: context.onLogEmitted,
                onStepTelemetryEmitted: context.onStepTelemetryEmitted
            )
        )

        switch consultationOutcome {
        case let .shortCircuitEscalateToUser(escalationText, completedStep):
            state.executedSteps.append(completedStep)
            let finalDuration = CognitiveNodeChainExecutor.elapsedMilliseconds(
                from: context.loopStartTime,
                using: context.loopClock
            )
            return await DecisionConsultationCoordinator.applyShortCircuitEscalation(
                DecisionConsultationCoordinator.ShortCircuitEscalationInput(
                    escalationText: escalationText,
                    priorAccumulatedResponse: state.totalAccumulatedResponse,
                    executedSteps: state.executedSteps,
                    modifiedRelativePaths: state.allModifiedRelativePaths,
                    totalDurationMilliseconds: finalDuration
                ),
                onChunkEmitted: context.onChunkEmitted,
                onTurnCheckpointUpdated: context.onTurnCheckpointUpdated
            )

        case let .toolResult(resultPayload, completedStep):
            state.executedSteps.append(completedStep)
            state.conversationMessages.append(LLMChatMessage.toolResult(resultPayload))
            await emitLoopCheckpoint(state: state, context: context)
            return nil
        }
    }

    func evaluateLoopForeman(
        workspaceResults: [AgentToolResult],
        state: inout LoopToolMutableState,
        context: LoopToolContext
    ) async {
        state.foremanState.recordIterationToolResults(workspaceResults)
        let foremanDirective = await foremanEvaluator.evaluateIfNeeded(
            sessionID: context.sessionID,
            actorTag: context.actorTag,
            returnModule: context.activeModule,
            objectiveSummary: context.userObjectiveSummary,
            decisionChain: context.decisionChain,
            state: &state.foremanState,
            onActiveModuleChanged: context.onActiveModuleChanged,
            onStepStarted: context.onStepStarted,
            onStepCompleted: context.onStepCompleted,
            onLogEmitted: context.onLogEmitted,
            onStepTelemetryEmitted: context.onStepTelemetryEmitted
        )
        guard case let .abortTrajectory(reason, completedForemanStep) = foremanDirective else {
            return
        }
        let candidate = CognitiveLoopForemanEvaluator.makeLessonCandidate(
            objectiveSummary: context.userObjectiveSummary,
            reason: reason,
            state: state.foremanState
        )
        await context.onLessonCandidateProposed?(candidate)
        if let completedForemanStep {
            state.executedSteps.append(completedForemanStep)
            await emitLoopCheckpoint(state: state, context: context)
        }
        if let lastToolIndex = state.conversationMessages.lastIndex(where: { $0.toolCallID != nil }) {
            let trailingToolMessage = state.conversationMessages[lastToolIndex]
            let resetDirective = CognitiveLoopForemanEvaluator.formatLoopStrategyResetDirective(reason: reason)
            state.conversationMessages[lastToolIndex] = trailingToolMessage.replacingContent(
                trailingToolMessage.content + resetDirective
            )
        }
    }

    private func emitLoopCheckpoint(
        state: LoopToolMutableState,
        context: LoopToolContext
    ) async {
        await context.onTurnCheckpointUpdated?(
            state.totalAccumulatedResponse,
            state.executedSteps,
            CognitiveNodeChainExecutor.elapsedMilliseconds(from: context.loopStartTime, using: context.loopClock),
            !state.allModifiedRelativePaths.isEmpty
        )
    }

    private func interceptReadOnlySlashGate(
        _ call: AgentToolCall,
        state: inout LoopToolMutableState,
        context: LoopToolContext
    ) async -> Bool {
        guard let blockedResult = SlashCommandExecutionGate.interceptToolCallIfNeeded(
            call,
            blocksMutatingTools: context.blocksMutatingTools,
            allowedReadOnlyMCPToolNames: context.readOnlyMCPToolNames,
            systemHarnessProvider: systemHarnessProvider
        ) else {
            return false
        }
        let gateStep = await DecisionConsultationCoordinator.emitReadOnlyGateStep(
            toolName: call.toolName,
            detailContent: blockedResult.content,
            onStepStarted: context.onStepStarted,
            onStepCompleted: context.onStepCompleted
        )
        state.executedSteps.append(gateStep)
        await emitLoopCheckpoint(state: state, context: context)
        state.conversationMessages.append(LLMChatMessage.toolResult(blockedResult))
        return true
    }

    private enum PhaseToolInterception {
        case allowed
        case blocked
        case escalated(AgentReActLoopOutcome)
    }

    private func interceptWorkflowPhaseToolCall(
        _ call: AgentToolCall,
        state: inout LoopToolMutableState,
        context: LoopToolContext
    ) async -> PhaseToolInterception {
        guard var machine = state.phaseMachine else {
            return .allowed
        }

        let violationReason: String?
        let isDisallowedTool: Bool
        if !machine.isToolCallAllowed(call.toolName) {
            violationReason = machine.formatDisallowedToolReason(toolName: call.toolName)
            isDisallowedTool = true
        } else if call.toolName == AgentToolTokens.advancePhaseToolName,
                  let advanceError = machine.validateAdvancePhaseCall(call) {
            violationReason = advanceError
            isDisallowedTool = false
        } else {
            return .allowed
        }

        guard let violationReason else {
            return .allowed
        }
        let outcome = machine.recordViolation(reason: violationReason)
        let remaining = switch outcome {
        case let .correctiveError(rem, _): rem
        case .escalate: 0
        }
        let message = isDisallowedTool
            ? machine.formatDisallowedToolMessage(toolName: call.toolName, remainingAttempts: remaining)
            : machine.formatCorrectiveDirective(reason: violationReason, remainingAttempts: remaining)
        state.phaseMachine = machine

        let errorToolResult = AgentToolResult(
            toolCallID: call.id,
            toolName: call.toolName,
            content: message,
            isError: true
        )
        let gateStep = await DecisionConsultationCoordinator.emitReadOnlyGateStep(
            toolName: call.toolName,
            detailContent: message,
            onStepStarted: context.onStepStarted,
            onStepCompleted: context.onStepCompleted
        )
        state.executedSteps.append(gateStep)
        await emitLoopCheckpoint(state: state, context: context)
        state.conversationMessages.append(LLMChatMessage.toolResult(errorToolResult))

        if case let .escalate(reason) = outcome {
            return .escalated(.failed(errorMessage: "\(AgentToolTokens.executionArchitecturalBlockerPrefix) \(reason)"))
        }
        return .blocked
    }

    private func applyWorkflowPhaseTransitionsIfNeeded(
        calls: [AgentToolCall],
        workspaceResults: [AgentToolResult],
        state: inout LoopToolMutableState,
        context: LoopToolContext
    ) async -> AgentReActLoopOutcome? {
        guard var machine = state.phaseMachine else {
            return nil
        }
        let transition = machine.processToolResults(workspaceResults, calls: calls)
        let stepViolation: WorkflowViolationOutcome? = if case .stayed = transition {
            machine.recordStepCompleted()
        } else {
            nil
        }
        state.phaseMachine = machine

        switch transition {
        case .terminalHandoffCompleted:
            let totalDurationMs = CognitiveNodeChainExecutor.elapsedMilliseconds(
                from: context.loopStartTime,
                using: context.loopClock
            )
            return await DecisionConsultationCoordinator.finalizeTurnOutcome(
                accumulatedResponse: state.totalAccumulatedResponse,
                modifiedRelativePaths: state.allModifiedRelativePaths,
                executedSteps: state.executedSteps,
                totalDurationMilliseconds: totalDurationMs,
                onChunkEmitted: context.onChunkEmitted,
                onTurnCheckpointUpdated: context.onTurnCheckpointUpdated
            )
        case let .correctiveFeedback(message):
            state.conversationMessages.append(LLMChatMessage(role: .user, content: message))
        case let .escalate(reason):
            return .failed(errorMessage: "\(AgentToolTokens.executionArchitecturalBlockerPrefix) \(reason)")
        case .stayed, .advanced, .retried:
            break
        }

        switch stepViolation {
        case let .correctiveError(remaining, reason):
            let directive = machine.formatCorrectiveDirective(reason: reason, remainingAttempts: remaining)
            state.conversationMessages.append(LLMChatMessage(role: .user, content: directive))
        case let .escalate(reason):
            return .failed(errorMessage: "\(AgentToolTokens.executionArchitecturalBlockerPrefix) \(reason)")
        case nil:
            break
        }
        return nil
    }
}
