// ABOUTME: EngineRuntime/Execution/Runners/AgentCognitiveGraphRunner+ToolExecution.swift
// ROLE: Обработка вызовов инструментов, делегирования Execute и консультаций Decide внутри когнитивного графа.
// BOUNDARIES: Nonisolated-расширение AgentCognitiveGraphRunner; запрещены UI-зависимости, @MainActor и смешивание веток памяти.
// CONTEXT: Связывает главный цикл AgentCognitiveGraphRunner с CognitiveExecutionNodeRunner, DecisionConsultationCoordinator и CognitiveNodeChainExecutor.

import Domain
import EngineContext
import Foundation
import SystemHarness

extension AgentCognitiveGraphRunner {
    struct GraphToolLoopMutableState {
        var branchStore: CognitiveBranchContextStore
        var totalAccumulatedResponse: String = ""
        var allModifiedRelativePaths: [String] = []
        var executedSteps: [ConversationAgentStepItem] = []
        var liveContextGraph: ContextGraphSnapshot
    }

    struct GraphToolLoopContext {
        let sessionID: UUID
        let actorTag: AgentActorTag
        let configuration: CognitiveGraphTurnConfiguration
        let toolContext: AgentToolExecutionContext?
        let isExecutionNodeActive: Bool
        let executionNodeTools: [AgentToolDefinition]
        let effectiveExecutionRunner: CognitiveExecutionNodeRunner
        let blocksMutatingTools: Bool
        let readOnlyMCPToolNames: Set<String>
        let graphClock: ContinuousClock
        let startTime: ContinuousClock.Instant
        let onActiveModuleChanged: (@Sendable (AgentModelModuleKind) async -> Void)?
        let onChunkEmitted: @Sendable (String) async -> Void
        let onLogEmitted: @Sendable (AgentRuntimeLogRecord) async -> Void
        let onStepStarted: (@Sendable (ConversationAgentStepItem) async -> Void)?
        let onStepCompleted: (@Sendable (ConversationAgentStepItem) async -> Void)?
        let onCaptureFileCheckpoint: (@Sendable (String) async -> Void)?
        let onBranchTurnRecorded: (@Sendable (AgentModelModuleKind, String, String) async -> Void)?
        let onTurnCheckpointUpdated: (@Sendable (String, [ConversationAgentStepItem], Int, Bool) async -> Void)?
        let onStepTelemetryEmitted: (@Sendable (CognitiveStepTelemetryReport) async -> Void)?
        let onLessonCandidateProposed: (@Sendable (ProjectLessonRecord) async -> Void)?
    }

    func processGraphToolCalls(
        _ toolCalls: [AgentToolCall],
        state: inout GraphToolLoopMutableState,
        context: GraphToolLoopContext
    ) async -> AgentReActLoopOutcome? {
        var callIndex = 0
        while callIndex < toolCalls.count {
            let call = toolCalls[callIndex]
            if let blockedResult = SlashCommandExecutionGate.interceptToolCallIfNeeded(
                call,
                blocksMutatingTools: context.blocksMutatingTools,
                allowedReadOnlyMCPToolNames: context.readOnlyMCPToolNames,
                systemHarnessProvider: systemHarnessProvider
            ) {
                let gateStep = await DecisionConsultationCoordinator.emitReadOnlyGateStep(
                    toolName: call.toolName,
                    detailContent: blockedResult.content,
                    onStepStarted: context.onStepStarted,
                    onStepCompleted: context.onStepCompleted
                )
                state.executedSteps.append(gateStep)
                await emitGraphCheckpoint(state: state, context: context)
                state.branchStore.append(LLMChatMessage.toolResult(blockedResult), to: .thinking)
                callIndex += 1
                continue
            }

            if let cognitiveKind = AgentCognitiveToolKind(rawValue: call.toolName) {
                if let terminalOutcome = await handleCognitiveToolCall(
                    kind: cognitiveKind,
                    call: call,
                    state: &state,
                    context: context
                ) {
                    return terminalOutcome
                }
                await emitGraphCheckpoint(state: state, context: context)
                callIndex += 1
                continue
            }

            if let toolContext = context.toolContext {
                callIndex = await handleWorkspaceToolChunk(
                    toolCalls: toolCalls,
                    callIndex: callIndex,
                    toolContext: toolContext,
                    state: &state,
                    context: context
                )
                continue
            }

            await emitGraphCheckpoint(state: state, context: context)
            callIndex += 1
        }
        return nil
    }

    private func handleCognitiveToolCall(
        kind: AgentCognitiveToolKind,
        call: AgentToolCall,
        state: inout GraphToolLoopMutableState,
        context: GraphToolLoopContext
    ) async -> AgentReActLoopOutcome? {
        switch kind {
        case .consultDecision:
            let consultationOutcome = await consultationCoordinator.consult(
                DecisionConsultationCoordinator.ConsultationRequest(
                    sessionID: context.sessionID,
                    actorTag: context.actorTag,
                    returnModule: .thinking,
                    toolCall: call,
                    decisionSystemPrompt: context.configuration.decisionSystemPrompt,
                    decisionChain: context.configuration.decisionChain,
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
                    from: context.startTime,
                    using: context.graphClock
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
                state.branchStore.append(LLMChatMessage.toolResult(resultPayload), to: .thinking)
                return nil
            }

        case .delegateExecution:
            return await handleExecutionDelegation(call: call, state: &state, context: context)
        }
    }

    private func handleExecutionDelegation(
        call: AgentToolCall,
        state: inout GraphToolLoopMutableState,
        context: GraphToolLoopContext
    ) async -> AgentReActLoopOutcome? {
        let execArgs = CognitiveBranchContextStore.decodeExecutionArguments(from: call.argumentsJSON)
        let activeExecChain = context.configuration.executionChain.isEmpty
            ? context.configuration.thinkingChain : context.configuration.executionChain

        await context.onActiveModuleChanged?(.execution)
        let execOutcome = await context.effectiveExecutionRunner.runExecutionNode(
            CognitiveExecutionNodeRunner.ExecutionNodeRequest(
                sessionID: context.sessionID, actorTag: context.actorTag, arguments: execArgs,
                priorExecutionHistory: state.branchStore.messages(for: .execution),
                executionSystemPrompt: context.configuration.executionSystemPrompt
                    ?? context.configuration.thinkingSystemPrompt,
                executionChain: activeExecChain, decisionChain: context.configuration.decisionChain,
                workspaceTools: context.executionNodeTools,
                toolContext: context.toolContext?.withCognitiveRouting(
                    moduleKind: .execution, isExecutionModuleActive: true
                ),
                branchIsolatedSavedTokens: state.branchStore.isolatedSavedTokens(excluding: .execution)
            ),
            callbacks: CognitiveExecutionNodeRunner.ExecutionNodeCallbacks(
                onActiveModuleChanged: context.onActiveModuleChanged, onStepStarted: context.onStepStarted,
                onStepCompleted: context.onStepCompleted, onCaptureFileCheckpoint: context.onCaptureFileCheckpoint,
                onLogEmitted: context.onLogEmitted, onStepTelemetryEmitted: context.onStepTelemetryEmitted,
                onLessonCandidateProposed: context.onLessonCandidateProposed
            )
        )

        switch execOutcome {
        case let .failed(errorMessage, partialSteps):
            state.executedSteps.append(contentsOf: partialSteps)
            if !state.totalAccumulatedResponse.isEmpty || !state.executedSteps.isEmpty {
                await context.onTurnCheckpointUpdated?(
                    state.totalAccumulatedResponse,
                    state.executedSteps,
                    CognitiveNodeChainExecutor.elapsedMilliseconds(from: context.startTime, using: context.graphClock),
                    !state.allModifiedRelativePaths.isEmpty
                )
            }
            return .failed(errorMessage: errorMessage)

        case let .succeeded(report, promptText, rawResponseText, nodeSteps):
            await recordExecutionDelegationSuccess(
                call: call,
                payload: ExecutionDelegationSuccessPayload(
                    report: report,
                    promptText: promptText,
                    rawResponseText: rawResponseText,
                    nodeSteps: nodeSteps
                ),
                state: &state,
                context: context
            )
            return nil
        }
    }

    private struct ExecutionDelegationSuccessPayload {
        let report: DelegateExecutionReport
        let promptText: String
        let rawResponseText: String
        let nodeSteps: [ConversationAgentStepItem]
    }

    private func recordExecutionDelegationSuccess(
        call: AgentToolCall,
        payload: ExecutionDelegationSuccessPayload,
        state: inout GraphToolLoopMutableState,
        context: GraphToolLoopContext
    ) async {
        let report = payload.report
        let promptText = payload.promptText
        let rawResponseText = payload.rawResponseText
        let nodeSteps = payload.nodeSteps
        state.executedSteps.append(contentsOf: nodeSteps)
        for path in report.modifiedFiles where !state.allModifiedRelativePaths.contains(path) {
            state.allModifiedRelativePaths.append(path)
        }
        if !report.modifiedFiles.isEmpty,
           let toolContext = context.toolContext,
           toolContext.contextGraphMode.isEnabled {
            state.liveContextGraph = WorkspaceContextGraphScanner().scanContextGraph(
                workspaceAuthority: toolContext.workspaceAuthority
            )
        }
        state.branchStore.appendBranchExchange(
            module: .execution,
            requestText: promptText,
            responseText: rawResponseText
        )
        await context.onBranchTurnRecorded?(.execution, promptText, rawResponseText)

        let summaryForThinking = CognitiveBranchContextStore.formatExecutionReportForThinking(report)
        let resultPayload = AgentToolResult(
            toolCallID: call.id,
            toolName: call.toolName,
            content: summaryForThinking,
            isError: report.status == .architecturalBlocker,
            modifiedRelativePaths: report.modifiedFiles
        )
        state.branchStore.append(LLMChatMessage.toolResult(resultPayload), to: .thinking)
    }

    private func handleWorkspaceToolChunk(
        toolCalls: [AgentToolCall],
        callIndex: Int,
        toolContext: AgentToolExecutionContext,
        state: inout GraphToolLoopMutableState,
        context: GraphToolLoopContext
    ) async -> Int {
        let call = toolCalls[callIndex]
        if context.isExecutionNodeActive,
           let toolKind = AgentToolKind(rawValue: call.toolName),
           !toolKind.isAllowedInThinkingWhenExecutionActive {
            await blockDisallowedThinkingTool(
                call: call,
                toolKind: toolKind,
                state: &state,
                context: context
            )
            return callIndex + 1
        }

        let thinkingToolContext = toolContext.withCognitiveRouting(
            moduleKind: .thinking,
            isExecutionModuleActive: context.isExecutionNodeActive
        ).withContextGraph(state.liveContextGraph)

        let chunkOutcome = await chainExecutor.executeNextWorkspaceOrFanOutChunk(
            toolCalls: toolCalls,
            startingAt: callIndex,
            toolContext: thinkingToolContext,
            systemHarnessProvider: systemHarnessProvider,
            canIncludeInSubagentBatch: { candidate in
                SlashCommandExecutionGate.interceptToolCallIfNeeded(
                    candidate,
                    blocksMutatingTools: context.blocksMutatingTools,
                    allowedReadOnlyMCPToolNames: context.readOnlyMCPToolNames,
                    systemHarnessProvider: systemHarnessProvider
                ) == nil
            },
            callbacks: CognitiveNodeChainExecutor.WorkspaceChunkCallbacks(
                onStepStarted: context.onStepStarted,
                onStepCompleted: context.onStepCompleted,
                onCaptureFileCheckpoint: context.onCaptureFileCheckpoint,
                onLogEmitted: context.onLogEmitted
            )
        )

        for (toolResult, completedStep) in chunkOutcome.outcomes {
            state.executedSteps.append(completedStep)
            CognitiveNodeChainExecutor.appendUniqueModifiedPaths(
                from: toolResult,
                into: &state.allModifiedRelativePaths
            )
            state.branchStore.append(LLMChatMessage.toolResult(toolResult), to: .thinking)
        }
        if let updatedGraph = chunkOutcome.updatedContextGraph {
            state.liveContextGraph = updatedGraph
        }
        await emitGraphCheckpoint(state: state, context: context)
        return chunkOutcome.nextCallIndex
    }

    private func blockDisallowedThinkingTool(
        call: AgentToolCall,
        toolKind: AgentToolKind,
        state: inout GraphToolLoopMutableState,
        context: GraphToolLoopContext
    ) async {
        let blockedMessage = "\(CognitiveGraphRunnerTokens.blockedToolInThinkingPrefix)\(call.toolName)\(CognitiveGraphRunnerTokens.blockedToolInThinkingSuffix)"
        let blockedStep = ConversationAgentStepItem(
            id: UUID(),
            kind: .tool(toolKind),
            title: call.toolName,
            durationMilliseconds: 0,
            status: .failed,
            detailContent: blockedMessage
        )
        await context.onStepStarted?(blockedStep)
        await context.onStepCompleted?(blockedStep)
        state.executedSteps.append(blockedStep)
        state.branchStore.append(
            LLMChatMessage.toolResult(
                AgentToolResult(
                    toolCallID: call.id,
                    toolName: call.toolName,
                    content: blockedMessage,
                    isError: true
                )
            ),
            to: .thinking
        )
        await emitGraphCheckpoint(state: state, context: context)
    }

    private func emitGraphCheckpoint(
        state: GraphToolLoopMutableState,
        context: GraphToolLoopContext
    ) async {
        await context.onTurnCheckpointUpdated?(
            state.totalAccumulatedResponse,
            state.executedSteps,
            CognitiveNodeChainExecutor.elapsedMilliseconds(from: context.startTime, using: context.graphClock),
            !state.allModifiedRelativePaths.isEmpty
        )
    }
}
