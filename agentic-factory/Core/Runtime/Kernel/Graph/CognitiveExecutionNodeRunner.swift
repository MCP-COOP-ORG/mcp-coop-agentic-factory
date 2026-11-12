//
//  CognitiveExecutionNodeRunner.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Kernel/Graph
//  Автономный кодинг-субграф [EXC] с интеграцией регрессионного гейта CognitiveLoopForemanEvaluator и возвратом отчёта или ARCHITECTURAL_BLOCKER (SDD con-runtime-decisions-api AC-7 / SRP / Sendable / Zero Magic)
//

import Foundation

/// Результат работы автономного кодинг-субграфа `[EXC]` при обработке `delegate_execution`.
nonisolated public enum CognitiveExecutionNodeOutcome: Sendable, Equatable {
    case succeeded(
        report: DelegateExecutionReport,
        promptText: String,
        rawResponseText: String,
        executedSteps: [ConversationAgentStepItem]
    )
    case failed(errorMessage: String, executedSteps: [ConversationAgentStepItem])
}

/// Специализированный раннер когнитивного узла исполнения `[EXC]` (`SDD AC-4`, `con-runtime-decisions-api AC-7`).
/// Запускает вложенный цикл кодинг-инструментов внутри изолированной ветки `.execution`, отслеживает регрессионные петли через
/// `CognitiveLoopForemanEvaluator` и возвращает в `[THK]` компактный отчёт `DelegateExecutionReport`.
nonisolated public struct CognitiveExecutionNodeRunner: Sendable {
    private enum Tokens {
        static let foremanDetailJoiner = "\n\n"
    }

    private let chainExecutor: CognitiveNodeChainExecutor
    private let foremanEvaluator: CognitiveLoopForemanEvaluator?
    private let systemHarnessProvider: any SystemHarnessProviding
    private let maxIterations: Int

    public init(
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

    /// Выполняет делегированное техническое задание в узле `[EXC]` с публикацией шага `.cognitiveNode(.execution)`, всех вложенных файловых шагов и контролем `Foreman` (`AC-7`).
    public func runExecutionNode(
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
        onActiveModuleChanged: (@MainActor @Sendable (AgentModelModuleKind) -> Void)? = nil,
        onStepStarted: (@MainActor @Sendable (ConversationAgentStepItem) -> Void)?,
        onStepCompleted: (@MainActor @Sendable (ConversationAgentStepItem) -> Void)?,
        onCaptureFileCheckpoint: (@Sendable (String) async -> Void)?,
        onLogEmitted: @escaping @Sendable (AgentRuntimeLogRecord) async -> Void,
        onStepTelemetryEmitted: (@Sendable (CognitiveStepTelemetryReport) async -> Void)? = nil
    ) async -> CognitiveExecutionNodeOutcome {
        let promptText = CognitiveBranchContextStore.formatExecutionPrompt(from: arguments)
        var branchMessages = priorExecutionHistory
        branchMessages.append(LLMChatMessage(role: .user, content: promptText))

        let nodeStepID = UUID()
        let targetLabel = String((arguments.targetFiles.trimmedNonEmpty ?? arguments.taskSpecification).prefix(AgentToolTokens.cognitiveStepTargetPreviewMaxLength))
        let runningNodeStep = ConversationAgentStepItem.cognitiveNodeStep(
            id: nodeStepID,
            module: .execution,
            targetLabel: targetLabel,
            status: .running,
            detailContent: promptText
        )
        await onStepStarted?(runningNodeStep)

        let nodeClock = ContinuousClock()
        let startTime = nodeClock.now
        var accumulatedNodeText = ""
        var modifiedPaths: [String] = []
        var nodeExecutedSteps: [ConversationAgentStepItem] = []
        var foremanState = ForemanTrackerState()

        let activeTools = (toolContext != nil) ? workspaceTools : []
        let resolvedSessionID = toolContext?.sessionID ?? sessionID
        var resolvedContextGraph = toolContext?.contextGraphSnapshot ?? .empty

        for _ in 1...maxIterations {
            let stepOutcome = await chainExecutor.executeStepWithFallback(
                sessionID: resolvedSessionID,
                actorTag: actorTag,
                moduleKind: .execution,
                chain: executionChain,
                messages: branchMessages,
                systemPrompt: executionSystemPrompt,
                tools: activeTools,
                contextGraph: resolvedContextGraph,
                branchIsolatedSavedTokens: branchIsolatedSavedTokens,
                emitChunksToChat: false,
                onChunkEmitted: { _ in },
                onPartialStepReset: {},
                onLogEmitted: onLogEmitted,
                onStepTelemetryEmitted: onStepTelemetryEmitted
            )

            switch stepOutcome {
            case let .failure(errorMessage):
                let durationMs = CognitiveNodeChainExecutor.elapsedMilliseconds(from: startTime, using: nodeClock)
                let failedNodeStep = ConversationAgentStepItem.cognitiveNodeStep(
                    id: nodeStepID,
                    module: .execution,
                    targetLabel: targetLabel,
                    durationMilliseconds: durationMs,
                    status: .failed,
                    detailContent: errorMessage
                )
                nodeExecutedSteps.insert(failedNodeStep, at: 0)
                await onStepCompleted?(failedNodeStep)
                return .failed(errorMessage: errorMessage, executedSteps: nodeExecutedSteps)

            case let .success(stepText, toolCalls):
                accumulatedNodeText = CognitiveNodeChainExecutor.combineStepTexts(
                    prior: accumulatedNodeText,
                    addition: stepText
                )

                if toolCalls.isEmpty || toolContext == nil {
                    let durationMs = CognitiveNodeChainExecutor.elapsedMilliseconds(from: startTime, using: nodeClock)
                    let report = CognitiveBranchContextStore.parseExecutionReport(
                        from: accumulatedNodeText,
                        modifiedFiles: modifiedPaths
                    )
                    let completedNodeStep = ConversationAgentStepItem.cognitiveNodeStep(
                        id: nodeStepID,
                        module: .execution,
                        targetLabel: targetLabel,
                        durationMilliseconds: durationMs,
                        status: report.status == .architecturalBlocker ? .warning : .succeeded,
                        detailContent: "\(promptText)\(AgentToolTokens.cognitiveStepDetailSeparator)\(accumulatedNodeText)"
                    )
                    nodeExecutedSteps.insert(completedNodeStep, at: 0)
                    await onStepCompleted?(completedNodeStep)
                    return .succeeded(
                        report: report,
                        promptText: promptText,
                        rawResponseText: accumulatedNodeText,
                        executedSteps: nodeExecutedSteps
                    )
                }

                guard let toolContext else { break }

                branchMessages.append(
                    LLMChatMessage(
                        role: .agent,
                        content: stepText,
                        toolCalls: toolCalls
                    )
                )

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

                foremanState.recordIterationToolResults(iterationToolResults)
                if let foremanEvaluator {
                    let directive = await foremanEvaluator.evaluateIfNeeded(
                        sessionID: resolvedSessionID,
                        actorTag: actorTag,
                        returnModule: .execution,
                        objectiveSummary: arguments.taskSpecification,
                        decisionChain: decisionChain,
                        state: &foremanState,
                        onActiveModuleChanged: onActiveModuleChanged,
                        onStepStarted: onStepStarted,
                        onStepCompleted: onStepCompleted,
                        onLogEmitted: onLogEmitted,
                        onStepTelemetryEmitted: onStepTelemetryEmitted
                    )
                    if case let .abortTrajectory(reason, completedForemanStep) = directive {
                        if let completedForemanStep {
                            nodeExecutedSteps.append(completedForemanStep)
                        }
                        let durationMs = CognitiveNodeChainExecutor.elapsedMilliseconds(from: startTime, using: nodeClock)
                        let report = DelegateExecutionReport(
                            status: .architecturalBlocker,
                            summary: reason,
                            modifiedFiles: modifiedPaths
                        )
                        let detailBody = accumulatedNodeText.trimmedNonEmpty.map { "\($0)\(Tokens.foremanDetailJoiner)\(reason)" } ?? reason
                        let completedNodeStep = ConversationAgentStepItem.cognitiveNodeStep(
                            id: nodeStepID,
                            module: .execution,
                            targetLabel: targetLabel,
                            durationMilliseconds: durationMs,
                            status: .warning,
                            detailContent: "\(promptText)\(AgentToolTokens.cognitiveStepDetailSeparator)\(detailBody)"
                        )
                        nodeExecutedSteps.insert(completedNodeStep, at: 0)
                        await onStepCompleted?(completedNodeStep)
                        return .succeeded(
                            report: report,
                            promptText: promptText,
                            rawResponseText: detailBody,
                            executedSteps: nodeExecutedSteps
                        )
                    }
                }
            }
        }

        let durationMs = CognitiveNodeChainExecutor.elapsedMilliseconds(from: startTime, using: nodeClock)
        let report = CognitiveBranchContextStore.parseExecutionReport(
            from: accumulatedNodeText,
            modifiedFiles: modifiedPaths
        )
        let completedNodeStep = ConversationAgentStepItem.cognitiveNodeStep(
            id: nodeStepID,
            module: .execution,
            targetLabel: targetLabel,
            durationMilliseconds: durationMs,
            status: .succeeded,
            detailContent: "\(promptText)\(AgentToolTokens.cognitiveStepDetailSeparator)\(accumulatedNodeText)"
        )
        nodeExecutedSteps.insert(completedNodeStep, at: 0)
        await onStepCompleted?(completedNodeStep)
        return .succeeded(
            report: report,
            promptText: promptText,
            rawResponseText: accumulatedNodeText,
            executedSteps: nodeExecutedSteps
        )
    }
}
