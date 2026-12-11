// ABOUTME: EngineRuntime/Execution/Runners/CognitiveExecutionNodeRunner.swift
// ROLE: Автономный кодинг-субграф Execute с контролем регрессионных петель CognitiveLoopForemanEvaluator и возвратом отчёта в Think.
// BOUNDARIES: Nonisolated-структура; запрещено эскалировать вопросы напрямую в чат в обход Think и добавлять UI-зависимости (@MainActor, AppStrings).
// CONTEXT: Запускается из AgentCognitiveGraphRunner+ToolExecution при делегировании в Execute, используя CognitiveNodeChainExecutor и CognitiveBranchContextStore.

package import Domain
package import Foundation
import SystemHarness

/// Результат работы автономного кодинг-субграфа `Execute` при обработке `delegate_execution`.
enum CognitiveExecutionNodeOutcome: Sendable, Equatable {
    case succeeded(
        report: DelegateExecutionReport,
        promptText: String,
        rawResponseText: String,
        executedSteps: [ConversationAgentStepItem]
    )
    case failed(errorMessage: String, executedSteps: [ConversationAgentStepItem])
}

/// Типизированные разделители форматирования `CognitiveExecutionNodeRunner` (`Zero-Hardcode`).
enum CognitiveExecutionNodeTokens: Sendable {
    static let foremanDetailJoiner = "\n\n"
}

/// Специализированный раннер когнитивного узла исполнения `Execute`.
/// Запускает вложенный цикл кодинг-инструментов внутри изолированной ветки `.execution`, отслеживает регрессионные
/// петли через
/// `CognitiveLoopForemanEvaluator` и возвращает в `Think` компактный отчёт `DelegateExecutionReport`.
struct CognitiveExecutionNodeRunner: Sendable {
    private let chainExecutor: CognitiveNodeChainExecutor
    private let foremanEvaluator: CognitiveLoopForemanEvaluator?
    private let systemHarnessProvider: any SystemHarnessProviding
    private let maxIterations: Int

    init(
        chainExecutor: CognitiveNodeChainExecutor,
        foremanEvaluator: CognitiveLoopForemanEvaluator? = nil,
        systemHarnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared,
        maxIterations: Int = AgentToolTokens.maxExecutionNodeIterations
    ) {
        self.chainExecutor = chainExecutor
        self.foremanEvaluator = foremanEvaluator
        self.systemHarnessProvider = systemHarnessProvider
        self.maxIterations = max(1, maxIterations)
    }

    struct ExecutionNodeRequest: Sendable {
        let sessionID: UUID
        let actorTag: AgentActorTag
        let arguments: DelegateExecutionToolArguments
        let priorExecutionHistory: [LLMChatMessage]
        let executionSystemPrompt: String?
        let executionChain: [LLMModelDescriptor]
        let decisionChain: [LLMModelDescriptor]
        let workspaceTools: [AgentToolDefinition]
        let toolContext: AgentToolExecutionContext?
        let branchIsolatedSavedTokens: Int

        init(
            sessionID: UUID = UUID(),
            actorTag: AgentActorTag,
            arguments: DelegateExecutionToolArguments,
            priorExecutionHistory: [LLMChatMessage],
            executionSystemPrompt: String?,
            executionChain: [LLMModelDescriptor],
            decisionChain: [LLMModelDescriptor] = [],
            workspaceTools: [AgentToolDefinition],
            toolContext: AgentToolExecutionContext?,
            branchIsolatedSavedTokens: Int = 0
        ) {
            self.sessionID = sessionID
            self.actorTag = actorTag
            self.arguments = arguments
            self.priorExecutionHistory = priorExecutionHistory
            self.executionSystemPrompt = executionSystemPrompt
            self.executionChain = executionChain
            self.decisionChain = decisionChain
            self.workspaceTools = workspaceTools
            self.toolContext = toolContext
            self.branchIsolatedSavedTokens = branchIsolatedSavedTokens
        }
    }

    struct ExecutionNodeCallbacks: Sendable {
        let onActiveModuleChanged: (@Sendable (AgentModelModuleKind) async -> Void)?
        let onStepStarted: (@Sendable (ConversationAgentStepItem) async -> Void)?
        let onStepCompleted: (@Sendable (ConversationAgentStepItem) async -> Void)?
        let onCaptureFileCheckpoint: (@Sendable (String) async -> Void)?
        let onLogEmitted: @Sendable (AgentRuntimeLogRecord) async -> Void
        let onStepTelemetryEmitted: (@Sendable (CognitiveStepTelemetryReport) async -> Void)?
        let onLessonCandidateProposed: (@Sendable (ProjectLessonRecord) async -> Void)?

        init(
            onActiveModuleChanged: (@Sendable (AgentModelModuleKind) async -> Void)? = nil,
            onStepStarted: (@Sendable (ConversationAgentStepItem) async -> Void)? = nil,
            onStepCompleted: (@Sendable (ConversationAgentStepItem) async -> Void)? = nil,
            onCaptureFileCheckpoint: (@Sendable (String) async -> Void)? = nil,
            onLogEmitted: @escaping @Sendable (AgentRuntimeLogRecord) async -> Void,
            onStepTelemetryEmitted: (@Sendable (CognitiveStepTelemetryReport) async -> Void)? = nil,
            onLessonCandidateProposed: (@Sendable (ProjectLessonRecord) async -> Void)? = nil
        ) {
            self.onActiveModuleChanged = onActiveModuleChanged
            self.onStepStarted = onStepStarted
            self.onStepCompleted = onStepCompleted
            self.onCaptureFileCheckpoint = onCaptureFileCheckpoint
            self.onLogEmitted = onLogEmitted
            self.onStepTelemetryEmitted = onStepTelemetryEmitted
            self.onLessonCandidateProposed = onLessonCandidateProposed
        }
    }

    /// Выполняет делегированное техническое задание в узле `Execute` с публикацией шага `.cognitiveNode(.execution)`,
    /// вложенных файловых шагов и контролем `Foreman`.
    func runExecutionNode(
        _ request: ExecutionNodeRequest,
        callbacks: ExecutionNodeCallbacks
    ) async -> CognitiveExecutionNodeOutcome {
        let promptText = CognitiveBranchContextStore.formatExecutionPrompt(from: request.arguments)
        var branchMessages = request.priorExecutionHistory
        branchMessages.append(LLMChatMessage(role: .user, content: promptText))

        let nodeStepID = UUID()
        let targetLabel = String((request.arguments.targetFiles.trimmedNonEmpty ?? request.arguments.taskSpecification)
            .prefix(AgentToolTokens.cognitiveStepTargetPreviewMaxLength))
        let runningNodeStep = ConversationAgentStepItem.makeCognitiveNodeStep(
            id: nodeStepID,
            module: .execution,
            targetLabel: targetLabel,
            status: .running,
            detailContent: promptText
        )
        await callbacks.onStepStarted?(runningNodeStep)

        let activeTools = (request.toolContext != nil) ? request.workspaceTools : []
        let resolvedSessionID = request.toolContext?.sessionID ?? request.sessionID
        let nodeClock = ContinuousClock()
        let startTime = nodeClock.now
        var state = ExecutionNodeMutableState(
            branchMessages: branchMessages,
            resolvedContextGraph: request.toolContext?.contextGraphSnapshot ?? .empty
        )
        let config = ExecutionIterationConfig(
            sessionID: resolvedSessionID, actorTag: request.actorTag, nodeStepID: nodeStepID,
            targetLabel: targetLabel, promptText: promptText, arguments: request.arguments,
            executionSystemPrompt: request.executionSystemPrompt, executionChain: request.executionChain,
            decisionChain: request.decisionChain, activeTools: activeTools, toolContext: request.toolContext,
            branchIsolatedSavedTokens: request.branchIsolatedSavedTokens, startTime: startTime,
            nodeClock: nodeClock, onActiveModuleChanged: callbacks.onActiveModuleChanged,
            onStepStarted: callbacks.onStepStarted, onStepCompleted: callbacks.onStepCompleted,
            onCaptureFileCheckpoint: callbacks.onCaptureFileCheckpoint, onLogEmitted: callbacks.onLogEmitted,
            onStepTelemetryEmitted: callbacks.onStepTelemetryEmitted,
            onLessonCandidateProposed: callbacks.onLessonCandidateProposed
        )

        for _ in 1 ... maxIterations {
            if let terminalOutcome = await runExecutionIteration(config: config, state: &state) {
                return terminalOutcome
            }
        }

        return await completeExecutionNode(
            config: config,
            state: state,
            forceSuccessStatus: true
        )
    }

    private struct ExecutionNodeMutableState {
        var branchMessages: [LLMChatMessage]
        var resolvedContextGraph: ContextGraphSnapshot
        var accumulatedNodeText: String = ""
        var modifiedPaths: [String] = []
        var nodeExecutedSteps: [ConversationAgentStepItem] = []
        var foremanState = ForemanTrackerState()
    }

    private struct ExecutionIterationConfig {
        let sessionID: UUID
        let actorTag: AgentActorTag
        let nodeStepID: UUID
        let targetLabel: String
        let promptText: String
        let arguments: DelegateExecutionToolArguments
        let executionSystemPrompt: String?
        let executionChain: [LLMModelDescriptor]
        let decisionChain: [LLMModelDescriptor]
        let activeTools: [AgentToolDefinition]
        let toolContext: AgentToolExecutionContext?
        let branchIsolatedSavedTokens: Int
        let startTime: ContinuousClock.Instant
        let nodeClock: ContinuousClock
        let onActiveModuleChanged: (@Sendable (AgentModelModuleKind) async -> Void)?
        let onStepStarted: (@Sendable (ConversationAgentStepItem) async -> Void)?
        let onStepCompleted: (@Sendable (ConversationAgentStepItem) async -> Void)?
        let onCaptureFileCheckpoint: (@Sendable (String) async -> Void)?
        let onLogEmitted: @Sendable (AgentRuntimeLogRecord) async -> Void
        let onStepTelemetryEmitted: (@Sendable (CognitiveStepTelemetryReport) async -> Void)?
        let onLessonCandidateProposed: (@Sendable (ProjectLessonRecord) async -> Void)?
    }

    private func runExecutionIteration(
        config: ExecutionIterationConfig,
        state: inout ExecutionNodeMutableState
    ) async -> CognitiveExecutionNodeOutcome? {
        let stepOutcome = await chainExecutor.executeStepWithFallback(
            CognitiveNodeChainExecutor.StepFallbackRequest(
                sessionID: config.sessionID,
                actorTag: config.actorTag,
                moduleKind: .execution,
                chain: config.executionChain,
                messages: state.branchMessages,
                systemPrompt: config.executionSystemPrompt,
                tools: config.activeTools,
                contextGraph: state.resolvedContextGraph,
                branchIsolatedSavedTokens: config.branchIsolatedSavedTokens,
                emitChunksToChat: false
            ),
            callbacks: CognitiveNodeChainExecutor.StepFallbackCallbacks(
                onChunkEmitted: { _ in },
                onPartialStepReset: {},
                onLogEmitted: config.onLogEmitted,
                onStepTelemetryEmitted: config.onStepTelemetryEmitted
            )
        )

        switch stepOutcome {
        case let .failure(errorMessage):
            let durationMs = CognitiveNodeChainExecutor.elapsedMilliseconds(
                from: config.startTime, using: config.nodeClock
            )
            let failedNodeStep = ConversationAgentStepItem.makeCognitiveNodeStep(
                id: config.nodeStepID,
                module: .execution,
                targetLabel: config.targetLabel,
                durationMilliseconds: durationMs,
                status: .failed,
                detailContent: errorMessage
            )
            state.nodeExecutedSteps.insert(failedNodeStep, at: 0)
            await config.onStepCompleted?(failedNodeStep)
            return .failed(errorMessage: errorMessage, executedSteps: state.nodeExecutedSteps)

        case let .success(stepText, toolCalls):
            return await handleExecutionStepSuccess(
                stepText: stepText,
                toolCalls: toolCalls,
                config: config,
                state: &state
            )
        }
    }

    private func handleExecutionStepSuccess(
        stepText: String,
        toolCalls: [AgentToolCall],
        config: ExecutionIterationConfig,
        state: inout ExecutionNodeMutableState
    ) async -> CognitiveExecutionNodeOutcome? {
        state.accumulatedNodeText = CognitiveNodeChainExecutor.combineStepTexts(
            prior: state.accumulatedNodeText,
            addition: stepText
        )

        if toolCalls.isEmpty || config.toolContext == nil {
            return await completeExecutionNode(config: config, state: state)
        }

        guard let toolContext = config.toolContext else { return nil }
        state.branchMessages.append(LLMChatMessage(role: .agent, content: stepText, toolCalls: toolCalls))
        let iterationToolResults = await executeExecutionIterationTools(
            toolCalls: toolCalls,
            toolContext: toolContext,
            config: config,
            state: &state
        )

        state.foremanState.recordIterationToolResults(iterationToolResults)
        return await checkExecutionForemanAbort(config: config, state: &state)
    }

    private func checkExecutionForemanAbort(
        config: ExecutionIterationConfig,
        state: inout ExecutionNodeMutableState
    ) async -> CognitiveExecutionNodeOutcome? {
        guard let abortReason = await evaluateExecutionForeman(config: config, state: &state) else {
            return nil
        }
        return await completeExecutionNodeOnForemanAbort(config: config, state: state, reason: abortReason)
    }

    private func executeExecutionIterationTools(
        toolCalls: [AgentToolCall],
        toolContext: AgentToolExecutionContext,
        config: ExecutionIterationConfig,
        state: inout ExecutionNodeMutableState
    ) async -> [AgentToolResult] {
        var iterationToolResults: [AgentToolResult] = []
        var callIndex = 0
        while callIndex < toolCalls.count {
            let stepToolContext = toolContext.withContextGraph(state.resolvedContextGraph)
            let chunkOutcome = await chainExecutor.executeNextWorkspaceOrFanOutChunk(
                toolCalls: toolCalls,
                startingAt: callIndex,
                toolContext: stepToolContext,
                systemHarnessProvider: systemHarnessProvider,
                callbacks: CognitiveNodeChainExecutor.WorkspaceChunkCallbacks(
                    onStepStarted: config.onStepStarted,
                    onStepCompleted: config.onStepCompleted,
                    onCaptureFileCheckpoint: config.onCaptureFileCheckpoint,
                    onLogEmitted: config.onLogEmitted
                )
            )
            for (toolResult, completedToolStep) in chunkOutcome.outcomes {
                state.nodeExecutedSteps.append(completedToolStep)
                iterationToolResults.append(toolResult)
                CognitiveNodeChainExecutor.appendUniqueModifiedPaths(
                    from: toolResult,
                    into: &state.modifiedPaths
                )
                state.branchMessages.append(LLMChatMessage.toolResult(toolResult))
            }
            if let updatedGraph = chunkOutcome.updatedContextGraph {
                state.resolvedContextGraph = updatedGraph
            }
            callIndex = chunkOutcome.nextCallIndex
        }
        return iterationToolResults
    }

    private func evaluateExecutionForeman(
        config: ExecutionIterationConfig,
        state: inout ExecutionNodeMutableState
    ) async -> String? {
        guard let foremanEvaluator else { return nil }
        let directive = await foremanEvaluator.evaluateIfNeeded(
            sessionID: config.sessionID,
            actorTag: config.actorTag,
            returnModule: .execution,
            objectiveSummary: config.arguments.taskSpecification,
            decisionChain: config.decisionChain,
            state: &state.foremanState,
            onActiveModuleChanged: config.onActiveModuleChanged,
            onStepStarted: config.onStepStarted,
            onStepCompleted: config.onStepCompleted,
            onLogEmitted: config.onLogEmitted,
            onStepTelemetryEmitted: config.onStepTelemetryEmitted
        )
        guard case let .abortTrajectory(reason, completedForemanStep) = directive else {
            return nil
        }
        let candidate = CognitiveLoopForemanEvaluator.makeLessonCandidate(
            objectiveSummary: config.arguments.taskSpecification,
            reason: reason,
            state: state.foremanState
        )
        await config.onLessonCandidateProposed?(candidate)
        if let completedForemanStep {
            state.nodeExecutedSteps.append(completedForemanStep)
        }
        return reason
    }

    private func completeExecutionNode(
        config: ExecutionIterationConfig,
        state: ExecutionNodeMutableState,
        forceSuccessStatus: Bool = false
    ) async -> CognitiveExecutionNodeOutcome {
        let durationMs = CognitiveNodeChainExecutor.elapsedMilliseconds(from: config.startTime, using: config.nodeClock)
        let report = CognitiveBranchContextStore.parseExecutionReport(
            from: state.accumulatedNodeText,
            modifiedFiles: state.modifiedPaths
        )
        let completedNodeStep = ConversationAgentStepItem.makeCognitiveNodeStep(
            id: config.nodeStepID,
            module: .execution,
            targetLabel: config.targetLabel,
            durationMilliseconds: durationMs,
            status: (!forceSuccessStatus && report.status == .architecturalBlocker) ? .warning : .succeeded,
            detailContent: "\(config.promptText)\(AgentToolTokens.cognitiveStepDetailSeparator)\(state.accumulatedNodeText)"
        )
        var allSteps = state.nodeExecutedSteps
        allSteps.insert(completedNodeStep, at: 0)
        await config.onStepCompleted?(completedNodeStep)
        return .succeeded(
            report: report,
            promptText: config.promptText,
            rawResponseText: state.accumulatedNodeText,
            executedSteps: allSteps
        )
    }

    private func completeExecutionNodeOnForemanAbort(
        config: ExecutionIterationConfig,
        state: ExecutionNodeMutableState,
        reason: String
    ) async -> CognitiveExecutionNodeOutcome {
        let durationMs = CognitiveNodeChainExecutor.elapsedMilliseconds(from: config.startTime, using: config.nodeClock)
        let report = DelegateExecutionReport(
            status: .architecturalBlocker,
            summary: reason,
            modifiedFiles: state.modifiedPaths
        )
        let detailBody = state.accumulatedNodeText.trimmedNonEmpty.map {
            "\($0)\(CognitiveExecutionNodeTokens.foremanDetailJoiner)\(reason)"
        } ?? reason
        let completedNodeStep = ConversationAgentStepItem.makeCognitiveNodeStep(
            id: config.nodeStepID,
            module: .execution,
            targetLabel: config.targetLabel,
            durationMilliseconds: durationMs,
            status: .warning,
            detailContent: "\(config.promptText)\(AgentToolTokens.cognitiveStepDetailSeparator)\(detailBody)"
        )
        var allSteps = state.nodeExecutedSteps
        allSteps.insert(completedNodeStep, at: 0)
        await config.onStepCompleted?(completedNodeStep)
        return .succeeded(
            report: report,
            promptText: config.promptText,
            rawResponseText: detailBody,
            executedSteps: allSteps
        )
    }
}
