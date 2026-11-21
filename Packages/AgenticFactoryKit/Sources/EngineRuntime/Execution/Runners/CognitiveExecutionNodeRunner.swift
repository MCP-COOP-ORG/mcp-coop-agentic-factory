// ABOUTME: EngineRuntime/Execution/Runners/CognitiveExecutionNodeRunner.swift
// ROLE: Автономный кодинг-субграф [EXC] с контролем регрессионных петель CognitiveLoopForemanEvaluator и возвратом отчёта в [THK].
// BOUNDARIES: Запрещено эскалировать вопросы напрямую в пользовательский чат в обход [THK] или добавлять UI-зависимости (@MainActor, AppStrings).
// CONTEXT: Модуль EngineRuntime (Execution) пакета AgenticFactoryKit.

package import Domain
package import Foundation
import SystemHarness

/// Результат работы автономного кодинг-субграфа `[EXC]` при обработке `delegate_execution`.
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

/// Специализированный раннер когнитивного узла исполнения `[EXC]`.
/// Запускает вложенный цикл кодинг-инструментов внутри изолированной ветки `.execution`, отслеживает регрессионные
/// петли через
/// `CognitiveLoopForemanEvaluator` и возвращает в `[THK]` компактный отчёт `DelegateExecutionReport`.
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

    /// Выполняет делегированное техническое задание в узле `[EXC]` с публикацией шага `.cognitiveNode(.execution)`,
    /// вложенных файловых шагов и контролем `Foreman`.
    // swiftlint:disable:next function_parameter_count
    func runExecutionNode(
        sessionID: UUID = UUID(),
        actorTag: AgentActorTag,
        arguments: DelegateExecutionToolArguments,
        priorExecutionHistory: [LLMChatMessage],
        executionSystemPrompt: String?,
        executionChain: [LLMModelDescriptor],
        decisionChain: [LLMModelDescriptor] = [],
        workspaceTools: [AgentToolDefinition],
        toolContext: AgentToolExecutionContext?,
        branchIsolatedSavedTokens: Int = 0,
        onActiveModuleChanged: (@Sendable (AgentModelModuleKind) async -> Void)? = nil,
        onStepStarted: (@Sendable (ConversationAgentStepItem) async -> Void)?,
        onStepCompleted: (@Sendable (ConversationAgentStepItem) async -> Void)?,
        onCaptureFileCheckpoint: (@Sendable (String) async -> Void)?,
        onLogEmitted: @escaping @Sendable (AgentRuntimeLogRecord) async -> Void,
        onStepTelemetryEmitted: (@Sendable (CognitiveStepTelemetryReport) async -> Void)? = nil
    ) async -> CognitiveExecutionNodeOutcome {
        let promptText = CognitiveBranchContextStore.formatExecutionPrompt(from: arguments)
        var branchMessages = priorExecutionHistory
        branchMessages.append(LLMChatMessage(role: .user, content: promptText))

        let nodeStepID = UUID()
        let targetLabel = String((arguments.targetFiles.trimmedNonEmpty ?? arguments.taskSpecification)
            .prefix(AgentToolTokens.cognitiveStepTargetPreviewMaxLength))
        let runningNodeStep = ConversationAgentStepItem.makeCognitiveNodeStep(
            id: nodeStepID,
            module: .execution,
            targetLabel: targetLabel,
            status: .running,
            detailContent: promptText
        )
        await onStepStarted?(runningNodeStep)

        let activeTools = (toolContext != nil) ? workspaceTools : []
        let resolvedSessionID = toolContext?.sessionID ?? sessionID
        let nodeClock = ContinuousClock()
        let startTime = nodeClock.now
        var state = ExecutionNodeMutableState(
            branchMessages: branchMessages,
            resolvedContextGraph: toolContext?.contextGraphSnapshot ?? .empty
        )
        let config = ExecutionIterationConfig(
            sessionID: resolvedSessionID, actorTag: actorTag, nodeStepID: nodeStepID,
            targetLabel: targetLabel, promptText: promptText, arguments: arguments,
            executionSystemPrompt: executionSystemPrompt, executionChain: executionChain,
            decisionChain: decisionChain, activeTools: activeTools, toolContext: toolContext,
            branchIsolatedSavedTokens: branchIsolatedSavedTokens, startTime: startTime,
            nodeClock: nodeClock, onActiveModuleChanged: onActiveModuleChanged,
            onStepStarted: onStepStarted, onStepCompleted: onStepCompleted,
            onCaptureFileCheckpoint: onCaptureFileCheckpoint, onLogEmitted: onLogEmitted,
            onStepTelemetryEmitted: onStepTelemetryEmitted
        )

        for _ in 1 ... maxIterations {
            if let terminalOutcome = await runExecutionIteration(config: config, state: &state) {
                return terminalOutcome
            }
        }

        return await completeExecutionNode(
            nodeStepID: nodeStepID,
            targetLabel: targetLabel,
            promptText: promptText,
            accumulatedNodeText: state.accumulatedNodeText,
            modifiedPaths: state.modifiedPaths,
            executedSteps: state.nodeExecutedSteps,
            startTime: startTime,
            clock: nodeClock,
            forceSuccessStatus: true,
            onStepCompleted: onStepCompleted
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
    }

    private func runExecutionIteration(
        config: ExecutionIterationConfig,
        state: inout ExecutionNodeMutableState
    ) async -> CognitiveExecutionNodeOutcome? {
        let stepOutcome = await chainExecutor.executeStepWithFallback(
            sessionID: config.sessionID,
            actorTag: config.actorTag,
            moduleKind: .execution,
            chain: config.executionChain,
            messages: state.branchMessages,
            systemPrompt: config.executionSystemPrompt,
            tools: config.activeTools,
            contextGraph: state.resolvedContextGraph,
            branchIsolatedSavedTokens: config.branchIsolatedSavedTokens,
            emitChunksToChat: false,
            onChunkEmitted: { _ in },
            onPartialStepReset: {},
            onLogEmitted: config.onLogEmitted,
            onStepTelemetryEmitted: config.onStepTelemetryEmitted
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
            return await completeExecutionNode(
                nodeStepID: config.nodeStepID,
                targetLabel: config.targetLabel,
                promptText: config.promptText,
                accumulatedNodeText: state.accumulatedNodeText,
                modifiedPaths: state.modifiedPaths,
                executedSteps: state.nodeExecutedSteps,
                startTime: config.startTime,
                clock: config.nodeClock,
                onStepCompleted: config.onStepCompleted
            )
        }

        guard let toolContext = config.toolContext else { return nil }
        state.branchMessages.append(LLMChatMessage(role: .agent, content: stepText, toolCalls: toolCalls))
        let iterationToolResults = await executeExecutionIterationTools(
            toolCalls: toolCalls,
            toolContext: toolContext,
            resolvedContextGraph: &state.resolvedContextGraph,
            branchMessages: &state.branchMessages,
            modifiedPaths: &state.modifiedPaths,
            nodeExecutedSteps: &state.nodeExecutedSteps,
            onStepStarted: config.onStepStarted,
            onStepCompleted: config.onStepCompleted,
            onCaptureFileCheckpoint: config.onCaptureFileCheckpoint,
            onLogEmitted: config.onLogEmitted
        )

        state.foremanState.recordIterationToolResults(iterationToolResults)
        return await checkExecutionForemanAbort(config: config, state: &state)
    }

    private func checkExecutionForemanAbort(
        config: ExecutionIterationConfig,
        state: inout ExecutionNodeMutableState
    ) async -> CognitiveExecutionNodeOutcome? {
        guard let abortReason = await evaluateExecutionForeman(
            sessionID: config.sessionID,
            actorTag: config.actorTag,
            taskSpecification: config.arguments.taskSpecification,
            decisionChain: config.decisionChain,
            foremanState: &state.foremanState,
            nodeExecutedSteps: &state.nodeExecutedSteps,
            onActiveModuleChanged: config.onActiveModuleChanged,
            onStepStarted: config.onStepStarted,
            onStepCompleted: config.onStepCompleted,
            onLogEmitted: config.onLogEmitted,
            onStepTelemetryEmitted: config.onStepTelemetryEmitted
        ) else {
            return nil
        }
        return await completeExecutionNodeOnForemanAbort(
            nodeStepID: config.nodeStepID,
            targetLabel: config.targetLabel,
            promptText: config.promptText,
            accumulatedNodeText: state.accumulatedNodeText,
            reason: abortReason,
            modifiedPaths: state.modifiedPaths,
            executedSteps: state.nodeExecutedSteps,
            startTime: config.startTime,
            clock: config.nodeClock,
            onStepCompleted: config.onStepCompleted
        )
    }

    // swiftlint:disable:next function_parameter_count
    private func executeExecutionIterationTools(
        toolCalls: [AgentToolCall],
        toolContext: AgentToolExecutionContext,
        resolvedContextGraph: inout ContextGraphSnapshot,
        branchMessages: inout [LLMChatMessage],
        modifiedPaths: inout [String],
        nodeExecutedSteps: inout [ConversationAgentStepItem],
        onStepStarted: (@Sendable (ConversationAgentStepItem) async -> Void)?,
        onStepCompleted: (@Sendable (ConversationAgentStepItem) async -> Void)?,
        onCaptureFileCheckpoint: (@Sendable (String) async -> Void)?,
        onLogEmitted: @escaping @Sendable (AgentRuntimeLogRecord) async -> Void
    ) async -> [AgentToolResult] {
        var iterationToolResults: [AgentToolResult] = []
        var callIndex = 0
        while callIndex < toolCalls.count {
            let stepToolContext = toolContext.withContextGraph(resolvedContextGraph)
            let chunkOutcome = await chainExecutor.executeNextWorkspaceOrFanOutChunk(
                toolCalls: toolCalls,
                startingAt: callIndex,
                toolContext: stepToolContext,
                systemHarnessProvider: systemHarnessProvider,
                onStepStarted: onStepStarted,
                onStepCompleted: onStepCompleted,
                onCaptureFileCheckpoint: onCaptureFileCheckpoint,
                onLogEmitted: onLogEmitted
            )
            for (toolResult, completedToolStep) in chunkOutcome.outcomes {
                nodeExecutedSteps.append(completedToolStep)
                iterationToolResults.append(toolResult)
                CognitiveNodeChainExecutor.appendUniqueModifiedPaths(
                    from: toolResult,
                    into: &modifiedPaths
                )
                branchMessages.append(LLMChatMessage.toolResult(toolResult))
            }
            if let updatedGraph = chunkOutcome.updatedContextGraph {
                resolvedContextGraph = updatedGraph
            }
            callIndex = chunkOutcome.nextCallIndex
        }
        return iterationToolResults
    }

    // swiftlint:disable:next function_parameter_count
    private func evaluateExecutionForeman(
        sessionID: UUID,
        actorTag: AgentActorTag,
        taskSpecification: String,
        decisionChain: [LLMModelDescriptor],
        foremanState: inout ForemanTrackerState,
        nodeExecutedSteps: inout [ConversationAgentStepItem],
        onActiveModuleChanged: (@Sendable (AgentModelModuleKind) async -> Void)?,
        onStepStarted: (@Sendable (ConversationAgentStepItem) async -> Void)?,
        onStepCompleted: (@Sendable (ConversationAgentStepItem) async -> Void)?,
        onLogEmitted: @escaping @Sendable (AgentRuntimeLogRecord) async -> Void,
        onStepTelemetryEmitted: (@Sendable (CognitiveStepTelemetryReport) async -> Void)?
    ) async -> String? {
        guard let foremanEvaluator else { return nil }
        let directive = await foremanEvaluator.evaluateIfNeeded(
            sessionID: sessionID,
            actorTag: actorTag,
            returnModule: .execution,
            objectiveSummary: taskSpecification,
            decisionChain: decisionChain,
            state: &foremanState,
            onActiveModuleChanged: onActiveModuleChanged,
            onStepStarted: onStepStarted,
            onStepCompleted: onStepCompleted,
            onLogEmitted: onLogEmitted,
            onStepTelemetryEmitted: onStepTelemetryEmitted
        )
        guard case let .abortTrajectory(reason, completedForemanStep) = directive else {
            return nil
        }
        if let completedForemanStep {
            nodeExecutedSteps.append(completedForemanStep)
        }
        return reason
    }

    // swiftlint:disable:next function_parameter_count
    private func completeExecutionNode(
        nodeStepID: UUID,
        targetLabel: String,
        promptText: String,
        accumulatedNodeText: String,
        modifiedPaths: [String],
        executedSteps: [ConversationAgentStepItem],
        startTime: ContinuousClock.Instant,
        clock: ContinuousClock,
        forceSuccessStatus: Bool = false,
        onStepCompleted: (@Sendable (ConversationAgentStepItem) async -> Void)?
    ) async -> CognitiveExecutionNodeOutcome {
        let durationMs = CognitiveNodeChainExecutor.elapsedMilliseconds(from: startTime, using: clock)
        let report = CognitiveBranchContextStore.parseExecutionReport(
            from: accumulatedNodeText,
            modifiedFiles: modifiedPaths
        )
        let completedNodeStep = ConversationAgentStepItem.makeCognitiveNodeStep(
            id: nodeStepID,
            module: .execution,
            targetLabel: targetLabel,
            durationMilliseconds: durationMs,
            status: (!forceSuccessStatus && report.status == .architecturalBlocker) ? .warning : .succeeded,
            detailContent: "\(promptText)\(AgentToolTokens.cognitiveStepDetailSeparator)\(accumulatedNodeText)"
        )
        var allSteps = executedSteps
        allSteps.insert(completedNodeStep, at: 0)
        await onStepCompleted?(completedNodeStep)
        return .succeeded(
            report: report,
            promptText: promptText,
            rawResponseText: accumulatedNodeText,
            executedSteps: allSteps
        )
    }

    // swiftlint:disable:next function_parameter_count
    private func completeExecutionNodeOnForemanAbort(
        nodeStepID: UUID,
        targetLabel: String,
        promptText: String,
        accumulatedNodeText: String,
        reason: String,
        modifiedPaths: [String],
        executedSteps: [ConversationAgentStepItem],
        startTime: ContinuousClock.Instant,
        clock: ContinuousClock,
        onStepCompleted: (@Sendable (ConversationAgentStepItem) async -> Void)?
    ) async -> CognitiveExecutionNodeOutcome {
        let durationMs = CognitiveNodeChainExecutor.elapsedMilliseconds(from: startTime, using: clock)
        let report = DelegateExecutionReport(
            status: .architecturalBlocker,
            summary: reason,
            modifiedFiles: modifiedPaths
        )
        let detailBody = accumulatedNodeText.trimmedNonEmpty.map {
            "\($0)\(CognitiveExecutionNodeTokens.foremanDetailJoiner)\(reason)"
        } ?? reason
        let completedNodeStep = ConversationAgentStepItem.makeCognitiveNodeStep(
            id: nodeStepID,
            module: .execution,
            targetLabel: targetLabel,
            durationMilliseconds: durationMs,
            status: .warning,
            detailContent: "\(promptText)\(AgentToolTokens.cognitiveStepDetailSeparator)\(detailBody)"
        )
        var allSteps = executedSteps
        allSteps.insert(completedNodeStep, at: 0)
        await onStepCompleted?(completedNodeStep)
        return .succeeded(
            report: report,
            promptText: promptText,
            rawResponseText: detailBody,
            executedSteps: allSteps
        )
    }
}
