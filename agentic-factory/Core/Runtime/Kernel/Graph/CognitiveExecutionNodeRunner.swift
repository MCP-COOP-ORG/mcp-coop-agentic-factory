//
//  CognitiveExecutionNodeRunner.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Kernel/Graph
//  Автономный кодинг-субграф [EXC]: исполнение delegate_execution в изолированном контексте с кодинг-инструментами и возврат отчёта или ARCHITECTURAL_BLOCKER (SDD AC-4, AC-5, AC-8 / SRP / Sendable)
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

/// Специализированный раннер когнитивного узла исполнения `[EXC]` (`SDD AC-4`).
/// Запускает вложенный цикл кодинг-инструментов (`read_file`, `write_file`, `edit_file`, `search_codebase`, `run_command`, `query_context`)
/// внутри изолированной ветки `.execution`, самостоятельно исправляя локальные ошибки и возвращая в `[THK]` компактный отчёт.
nonisolated public struct CognitiveExecutionNodeRunner: Sendable {
    private let chainExecutor: CognitiveNodeChainExecutor
    private let maxIterations: Int

    public init(
        chainExecutor: CognitiveNodeChainExecutor,
        maxIterations: Int = AgentToolTokens.maxExecutionNodeIterations
    ) {
        self.chainExecutor = chainExecutor
        self.maxIterations = max(1, maxIterations)
    }

    /// Выполняет делегированное техническое задание в узле `[EXC]` с публикацией шага `.cognitiveNode(.execution)` и всех вложенных файловых шагов.
    public func runExecutionNode(
        sessionID: UUID = UUID(),
        actorTag: AgentActorTag,
        arguments: DelegateExecutionToolArguments,
        priorExecutionHistory: [LLMChatMessage],
        executionSystemPrompt: String?,
        executionChain: [LLMModelDescriptor],
        workspaceTools: [AgentToolDefinition],
        toolContext: AgentToolExecutionContext?,
        branchIsolatedSavedTokens: Int = 0,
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

        let activeTools = (toolContext != nil) ? workspaceTools : []
        let resolvedSessionID = toolContext?.sessionID ?? sessionID
        let resolvedContextGraph = toolContext?.contextGraphSnapshot ?? .empty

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

                var callIndex = 0
                while callIndex < toolCalls.count {
                    let call = toolCalls[callIndex]
                    if CognitiveNodeChainExecutor.isDelegateSubagentCall(call) {
                        var fanOutCalls: [AgentToolCall] = [call]
                        var nextIdx = callIndex + 1
                        while nextIdx < toolCalls.count,
                              CognitiveNodeChainExecutor.isDelegateSubagentCall(toolCalls[nextIdx]) {
                            fanOutCalls.append(toolCalls[nextIdx])
                            nextIdx += 1
                        }
                        let batchOutcomes = await chainExecutor.executeSubagentFanOutBatch(
                            calls: fanOutCalls,
                            toolContext: toolContext,
                            onStepStarted: onStepStarted,
                            onStepCompleted: onStepCompleted,
                            onCaptureFileCheckpoint: onCaptureFileCheckpoint,
                            onLogEmitted: onLogEmitted
                        )
                        for (toolResult, completedToolStep) in batchOutcomes {
                            nodeExecutedSteps.append(completedToolStep)
                            for path in toolResult.modifiedRelativePaths where !modifiedPaths.contains(path) {
                                modifiedPaths.append(path)
                            }
                            branchMessages.append(LLMChatMessage.toolResult(toolResult))
                        }
                        callIndex = nextIdx
                        continue
                    }

                    let (toolResult, completedToolStep) = await chainExecutor.executeWorkspaceToolCall(
                        call: call,
                        toolContext: toolContext,
                        onStepStarted: onStepStarted,
                        onStepCompleted: onStepCompleted,
                        onCaptureFileCheckpoint: onCaptureFileCheckpoint,
                        onLogEmitted: onLogEmitted
                    )
                    nodeExecutedSteps.append(completedToolStep)
                    for path in toolResult.modifiedRelativePaths where !modifiedPaths.contains(path) {
                        modifiedPaths.append(path)
                    }
                    branchMessages.append(LLMChatMessage.toolResult(toolResult))
                    callIndex += 1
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
