//
//  AgentCognitiveGraphRunner.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Kernel/Graph
//  Координатор когнитивного графа состояний [THK] ⇄ [DEC] → [EXC] с безконтекстным Decisions API, Short-Circuit эскалацией и регрессионным гейтом Foreman (SDD con-runtime-decisions-api AC-2, AC-3, AC-4, AC-7 / SRP / OCP / DIP / Sendable)
//

import Foundation

/// Конфигурация системных промптов и цепочек моделей для трёх узлов когнитивного графа (`[THK]`, `[DEC]`, `[EXC]`).
nonisolated public struct CognitiveGraphTurnConfiguration: Sendable {
    public let thinkingSystemPrompt: String?
    public let decisionSystemPrompt: String?
    public let executionSystemPrompt: String?
    public let thinkingChain: [LLMModelDescriptor]
    public let decisionChain: [LLMModelDescriptor]
    public let executionChain: [LLMModelDescriptor]
    public let mcpThinkingTools: [AgentToolDefinition]
    public let mcpExecutionTools: [AgentToolDefinition]

    public init(
        thinkingSystemPrompt: String?,
        decisionSystemPrompt: String?,
        executionSystemPrompt: String?,
        thinkingChain: [LLMModelDescriptor],
        decisionChain: [LLMModelDescriptor],
        executionChain: [LLMModelDescriptor],
        mcpThinkingTools: [AgentToolDefinition] = [],
        mcpExecutionTools: [AgentToolDefinition] = []
    ) {
        self.thinkingSystemPrompt = thinkingSystemPrompt
        self.decisionSystemPrompt = decisionSystemPrompt
        self.executionSystemPrompt = executionSystemPrompt
        self.thinkingChain = thinkingChain
        self.decisionChain = decisionChain
        self.executionChain = executionChain
        self.mcpThinkingTools = mcpThinkingTools
        self.mcpExecutionTools = mcpExecutionTools
    }
}

/// Главный оркестратор когнитивного графа состояний агента (`[THK] ⇄ [DEC] → [EXC]` — `SDD con-runtime-decisions-api AC-2..AC-7`).
/// Управляет переходами между узлами `[THK]`, `[DEC]` и `[EXC]`, динамически переключает спиннер активной плитки в `Workspace -> Pipeline`,
/// изолирует диалоговые ветки `[THK]`/`[EXC]` (`0` истории в `[DEC]`) и поддерживает `Short-Circuit` эскалацию пользователю.
nonisolated public struct AgentCognitiveGraphRunner: Sendable {
    private enum Messages {
        static let blockedToolInThinkingPrefix = "Tool '"
        static let blockedToolInThinkingSuffix = "' is disabled in the [THK] Thinking node while [EXC] Execution node is active. You MUST call 'delegate_execution' to delegate new file creation (write_file) or command execution (run_command) to [EXC]."
    }

    private let chainExecutor: CognitiveNodeChainExecutor
    private let consultationCoordinator: DecisionConsultationCoordinator
    private let foremanEvaluator: CognitiveLoopForemanEvaluator
    private let executionRunner: CognitiveExecutionNodeRunner
    private let toolDispatcher: any AgentToolDispatching
    private let systemHarnessProvider: any SystemHarnessProviding
    private let maxGraphTransitions: Int
    private let maxExecutionNodeIterations: Int

    public init(
        keychainStore: any LLMKeychainStoring,
        llmClient: any LLMStreamingClientProtocol,
        decisionsClient: any LLMDecisionsClientProtocol = URLSessionLLMDecisionsClient(),
        toolDispatcher: any AgentToolDispatching = AgentToolDispatcher(),
        systemHarnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared,
        promptCacheCoordinator: BranchPromptCacheCoordinator = BranchPromptCacheCoordinator(),
        readCacheStore: ToolOutputReadCacheStore = ToolOutputReadCacheStore(),
        rateLimitCoordinator: LLMRateLimitThrottleCoordinator = LLMRateLimitThrottleCoordinator(),
        rateLimitMode: AgentAPIRateLimitMode = .unlimited,
        maxGraphTransitions: Int = AgentToolTokens.maxGraphTransitionsPerTurn,
        maxExecutionNodeIterations: Int = AgentToolTokens.maxExecutionNodeIterations
    ) {
        let sharedExecutor = CognitiveNodeChainExecutor(
            keychainStore: keychainStore,
            llmClient: llmClient,
            toolDispatcher: toolDispatcher,
            promptCacheCoordinator: promptCacheCoordinator,
            readCacheStore: readCacheStore,
            rateLimitCoordinator: rateLimitCoordinator,
            rateLimitMode: rateLimitMode
        )
        let sharedDecisionsExecutor = DecisionsChainExecutor(
            keychainStore: keychainStore,
            decisionsClient: decisionsClient,
            rateLimitCoordinator: rateLimitCoordinator,
            rateLimitMode: rateLimitMode
        )
        let sharedDecisionRunner = CognitiveDecisionNodeRunner(decisionsExecutor: sharedDecisionsExecutor)
        let sharedForeman = CognitiveLoopForemanEvaluator(decisionsExecutor: sharedDecisionsExecutor)

        self.chainExecutor = sharedExecutor
        self.consultationCoordinator = DecisionConsultationCoordinator(decisionRunner: sharedDecisionRunner)
        self.foremanEvaluator = sharedForeman
        self.executionRunner = CognitiveExecutionNodeRunner(
            chainExecutor: sharedExecutor,
            foremanEvaluator: sharedForeman,
            systemHarnessProvider: systemHarnessProvider,
            maxIterations: maxExecutionNodeIterations
        )
        self.toolDispatcher = toolDispatcher
        self.systemHarnessProvider = systemHarnessProvider
        self.maxGraphTransitions = max(1, maxGraphTransitions)
        self.maxExecutionNodeIterations = max(1, maxExecutionNodeIterations)
    }

    /// Запускает полный ход когнитивного графа `[THK] ⇄ [DEC] → [EXC]`.
    public func run(
        actorTag: AgentActorTag,
        initialThinkingMessages: [LLMChatMessage],
        priorBranchHistories: [AgentModelModuleKind: [LLMChatMessage]] = [:],
        configuration: CognitiveGraphTurnConfiguration,
        toolContext: AgentToolExecutionContext?,
        slashCommandDirectiveXML: String? = nil,
        blocksMutatingTools: Bool = false,
        iterationMultiplier: Int = SlashCommandTokens.defaultStandardIterationMultiplier,
        readOnlyMCPToolNames: Set<String> = [],
        onActiveModuleChanged: (@MainActor @Sendable (AgentModelModuleKind) -> Void)? = nil,
        onChunkEmitted: @MainActor @Sendable (String) -> Void,
        onPartialStepReset: @MainActor @Sendable () -> Void,
        onLogEmitted: @escaping @Sendable (AgentRuntimeLogRecord) async -> Void,
        onStepStarted: (@MainActor @Sendable (ConversationAgentStepItem) -> Void)? = nil,
        onStepCompleted: (@MainActor @Sendable (ConversationAgentStepItem) -> Void)? = nil,
        onCaptureFileCheckpoint: (@Sendable (String) async -> Void)? = nil,
        onBranchTurnRecorded: (@Sendable (AgentModelModuleKind, String, String) async -> Void)? = nil,
        onTurnCheckpointUpdated: (@Sendable (String, [ConversationAgentStepItem], Int, Bool) async -> Void)? = nil,
        onStepTelemetryEmitted: (@Sendable (CognitiveStepTelemetryReport) async -> Void)? = nil
    ) async -> AgentReActLoopOutcome {
        let graphClock = ContinuousClock()
        let startTime = graphClock.now
        let effectiveInitialThinkingMessages = BranchPromptCacheCoordinator.appendingContextDeltaIfNeeded(
            nil,
            slashCommandDirectiveBlock: slashCommandDirectiveXML,
            to: initialThinkingMessages
        )
        var branchStore = CognitiveBranchContextStore(
            thinkingMessages: effectiveInitialThinkingMessages,
            priorBranchHistories: priorBranchHistories
        )
        var totalAccumulatedResponse = ""
        var allModifiedRelativePaths: [String] = []
        var executedSteps: [ConversationAgentStepItem] = []

        let effectiveMaxTransitions = SlashCommandExecutionGate.scaledLimit(
            maxGraphTransitions,
            multiplier: iterationMultiplier
        )
        let effectiveExecutionRunner = (iterationMultiplier > SlashCommandTokens.defaultStandardIterationMultiplier)
            ? CognitiveExecutionNodeRunner(
                chainExecutor: chainExecutor,
                foremanEvaluator: foremanEvaluator,
                systemHarnessProvider: systemHarnessProvider,
                maxIterations: SlashCommandExecutionGate.scaledLimit(maxExecutionNodeIterations, multiplier: iterationMultiplier)
            )
            : executionRunner

        let blueprint = systemHarnessProvider.blueprint(for: actorTag)
        let workspaceTools: [AgentToolDefinition] = toolContext?.activeWorkspaceTools(
            from: toolDispatcher.registeredDefinitions,
            blueprint: blueprint
        ) ?? []

        let isExecutionNodeActive = !configuration.executionChain.isEmpty && toolContext != nil
        var thinkingTools: [AgentToolDefinition] = isExecutionNodeActive
            ? workspaceTools.filter { AgentToolKind(rawValue: $0.name)?.isAllowedInThinkingWhenExecutionActive == true }
            : workspaceTools
        if toolContext != nil {
            thinkingTools.append(contentsOf: configuration.mcpThinkingTools)
        }
        if !configuration.decisionChain.isEmpty {
            thinkingTools.append(systemHarnessProvider.cognitiveToolDefinition(for: .consultDecision))
        }
        if isExecutionNodeActive {
            thinkingTools.append(systemHarnessProvider.cognitiveToolDefinition(for: .delegateExecution))
        }
        let executionNodeTools: [AgentToolDefinition] = (toolContext != nil)
            ? (workspaceTools + configuration.mcpExecutionTools)
            : []
        let resolvedSessionID = toolContext?.sessionID ?? UUID()
        var liveContextGraph = toolContext?.contextGraphSnapshot ?? .empty

        for transitionIndex in 1...effectiveMaxTransitions {
            await onActiveModuleChanged?(.thinking)

            let priorResponseSnapshot = totalAccumulatedResponse
            let currentStepsSnapshot = executedSteps
            let hasModifiedSnapshot = !allModifiedRelativePaths.isEmpty

            let stepOutcome = await chainExecutor.executeStepWithFallback(
                sessionID: resolvedSessionID,
                actorTag: actorTag,
                moduleKind: .thinking,
                chain: configuration.thinkingChain,
                messages: branchStore.messages(for: .thinking),
                systemPrompt: configuration.thinkingSystemPrompt,
                tools: thinkingTools,
                contextGraph: liveContextGraph,
                branchIsolatedSavedTokens: branchStore.isolatedSavedTokens(excluding: .thinking),
                priorAccumulatedResponse: priorResponseSnapshot,
                canResetEntireMessageOnFailure: (transitionIndex == 1 && totalAccumulatedResponse.isEmpty && executedSteps.isEmpty),
                emitChunksToChat: true,
                onChunkEmitted: onChunkEmitted,
                onPartialStepReset: onPartialStepReset,
                onLogEmitted: onLogEmitted,
                onStreamingCheckpoint: { partialCombined in
                    await onTurnCheckpointUpdated?(
                        partialCombined,
                        currentStepsSnapshot,
                        CognitiveNodeChainExecutor.elapsedMilliseconds(from: startTime, using: graphClock),
                        hasModifiedSnapshot
                    )
                },
                onStepTelemetryEmitted: onStepTelemetryEmitted
            )

            switch stepOutcome {
            case let .failure(errorMessage):
                if !totalAccumulatedResponse.isEmpty || !executedSteps.isEmpty {
                    let combinedFailureText = CognitiveNodeChainExecutor.combineStepTexts(
                        prior: totalAccumulatedResponse,
                        addition: errorMessage
                    )
                    await onTurnCheckpointUpdated?(
                        combinedFailureText,
                        executedSteps,
                        CognitiveNodeChainExecutor.elapsedMilliseconds(from: startTime, using: graphClock),
                        !allModifiedRelativePaths.isEmpty
                    )
                }
                return .failed(errorMessage: errorMessage)

            case let .success(stepText, toolCalls):
                totalAccumulatedResponse = CognitiveNodeChainExecutor.combineStepTexts(
                    prior: totalAccumulatedResponse,
                    addition: stepText
                )

                let currentDurationMs = CognitiveNodeChainExecutor.elapsedMilliseconds(from: startTime, using: graphClock)
                if !totalAccumulatedResponse.isEmpty || !executedSteps.isEmpty {
                    await onTurnCheckpointUpdated?(
                        totalAccumulatedResponse,
                        executedSteps,
                        currentDurationMs,
                        !allModifiedRelativePaths.isEmpty
                    )
                }

                if toolCalls.isEmpty {
                    return await DecisionConsultationCoordinator.finalizeTurnOutcome(
                        accumulatedResponse: totalAccumulatedResponse,
                        modifiedRelativePaths: allModifiedRelativePaths,
                        executedSteps: executedSteps,
                        totalDurationMilliseconds: currentDurationMs,
                        onChunkEmitted: onChunkEmitted,
                        onTurnCheckpointUpdated: onTurnCheckpointUpdated
                    )
                }

                branchStore.append(
                    LLMChatMessage(
                        role: .agent,
                        content: stepText,
                        toolCalls: toolCalls
                    ),
                    to: .thinking
                )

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
                            CognitiveNodeChainExecutor.elapsedMilliseconds(from: startTime, using: graphClock),
                            !allModifiedRelativePaths.isEmpty
                        )
                        branchStore.append(LLMChatMessage.toolResult(blockedResult), to: .thinking)
                        callIndex += 1
                        continue
                    }

                    if let cognitiveKind = AgentCognitiveToolKind(rawValue: call.toolName) {
                        switch cognitiveKind {
                        case .consultDecision:
                            // AC-2 & AC-4: строгая изоляция цепочки [DEC] (0 фолбэка на thinkingChain, 0 записи в историю ветки .decision)
                            let consultationOutcome = await consultationCoordinator.consult(
                                sessionID: resolvedSessionID,
                                actorTag: actorTag,
                                returnModule: .thinking,
                                toolCall: call,
                                decisionSystemPrompt: configuration.decisionSystemPrompt,
                                decisionChain: configuration.decisionChain,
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
                                let finalDuration = CognitiveNodeChainExecutor.elapsedMilliseconds(from: startTime, using: graphClock)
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
                                branchStore.append(LLMChatMessage.toolResult(resultPayload), to: .thinking)
                            }

                        case .delegateExecution:
                            let execArgs = CognitiveBranchContextStore.decodeExecutionArguments(from: call.argumentsJSON)
                            let activeExecChain = configuration.executionChain.isEmpty
                                ? configuration.thinkingChain
                                : configuration.executionChain

                            await onActiveModuleChanged?(.execution)
                            let execOutcome = await effectiveExecutionRunner.runExecutionNode(
                                sessionID: resolvedSessionID,
                                actorTag: actorTag,
                                arguments: execArgs,
                                priorExecutionHistory: branchStore.messages(for: .execution),
                                executionSystemPrompt: configuration.executionSystemPrompt ?? configuration.thinkingSystemPrompt,
                                executionChain: activeExecChain,
                                decisionChain: configuration.decisionChain,
                                workspaceTools: executionNodeTools,
                                toolContext: toolContext?.withCognitiveRouting(
                                    moduleKind: .execution,
                                    isExecutionModuleActive: true
                                ),
                                branchIsolatedSavedTokens: branchStore.isolatedSavedTokens(excluding: .execution),
                                onActiveModuleChanged: onActiveModuleChanged,
                                onStepStarted: onStepStarted,
                                onStepCompleted: onStepCompleted,
                                onCaptureFileCheckpoint: onCaptureFileCheckpoint,
                                onLogEmitted: onLogEmitted,
                                onStepTelemetryEmitted: onStepTelemetryEmitted
                            )

                            switch execOutcome {
                            case let .failed(errorMessage, partialSteps):
                                executedSteps.append(contentsOf: partialSteps)
                                let combinedFailureText = CognitiveNodeChainExecutor.combineStepTexts(
                                    prior: totalAccumulatedResponse,
                                    addition: errorMessage
                                )
                                await onTurnCheckpointUpdated?(
                                    combinedFailureText,
                                    executedSteps,
                                    CognitiveNodeChainExecutor.elapsedMilliseconds(from: startTime, using: graphClock),
                                    !allModifiedRelativePaths.isEmpty
                                )
                                return .failed(errorMessage: errorMessage)

                            case let .succeeded(report, promptText, rawResponseText, nodeSteps):
                                executedSteps.append(contentsOf: nodeSteps)
                                for path in report.modifiedFiles where !allModifiedRelativePaths.contains(path) {
                                    allModifiedRelativePaths.append(path)
                                }
                                if !report.modifiedFiles.isEmpty,
                                   let toolContext,
                                   toolContext.contextGraphMode.isEnabled {
                                    liveContextGraph = WorkspaceContextGraphScanner().scanContextGraph(
                                        workspaceAuthority: toolContext.workspaceAuthority
                                    )
                                }
                                branchStore.appendBranchExchange(
                                    module: .execution,
                                    requestText: promptText,
                                    responseText: rawResponseText
                                )
                                await onBranchTurnRecorded?(.execution, promptText, rawResponseText)

                                let summaryForThinking = CognitiveBranchContextStore.formatExecutionReportForThinking(report)
                                let resultPayload = AgentToolResult(
                                    toolCallID: call.id,
                                    toolName: call.toolName,
                                    content: summaryForThinking,
                                    isError: report.status == .architecturalBlocker,
                                    modifiedRelativePaths: report.modifiedFiles
                                )
                                branchStore.append(LLMChatMessage.toolResult(resultPayload), to: .thinking)
                            }
                        }
                    } else if let toolContext {
                        if isExecutionNodeActive,
                           let toolKind = AgentToolKind(rawValue: call.toolName),
                           !toolKind.isAllowedInThinkingWhenExecutionActive {
                            let blockedMessage = "\(Messages.blockedToolInThinkingPrefix)\(call.toolName)\(Messages.blockedToolInThinkingSuffix)"
                            let blockedResult = AgentToolResult(
                                toolCallID: call.id,
                                toolName: call.toolName,
                                content: blockedMessage,
                                isError: true
                            )
                            let blockedStep = ConversationAgentStepItem(
                                id: UUID(),
                                kind: .tool(toolKind),
                                title: call.toolName,
                                durationMilliseconds: 0,
                                status: .failed,
                                detailContent: blockedMessage
                            )
                            await onStepStarted?(blockedStep)
                            await onStepCompleted?(blockedStep)
                            executedSteps.append(blockedStep)
                            branchStore.append(LLMChatMessage.toolResult(blockedResult), to: .thinking)
                        } else {
                            let thinkingToolContext = toolContext.withCognitiveRouting(
                                moduleKind: .thinking,
                                isExecutionModuleActive: isExecutionNodeActive
                            ).withContextGraph(liveContextGraph)

                            let chunkOutcome = await chainExecutor.executeNextWorkspaceOrFanOutChunk(
                                toolCalls: toolCalls,
                                startingAt: callIndex,
                                toolContext: thinkingToolContext,
                                systemHarnessProvider: systemHarnessProvider,
                                canIncludeInSubagentBatch: { candidate in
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
                                onLogEmitted: onLogEmitted
                            )

                            for (toolResult, completedStep) in chunkOutcome.outcomes {
                                executedSteps.append(completedStep)
                                CognitiveNodeChainExecutor.appendUniqueModifiedPaths(
                                    from: toolResult,
                                    into: &allModifiedRelativePaths
                                )
                                branchStore.append(LLMChatMessage.toolResult(toolResult), to: .thinking)
                            }
                            if let updatedGraph = chunkOutcome.updatedContextGraph {
                                liveContextGraph = updatedGraph
                            }
                            await onTurnCheckpointUpdated?(
                                totalAccumulatedResponse,
                                executedSteps,
                                CognitiveNodeChainExecutor.elapsedMilliseconds(from: startTime, using: graphClock),
                                !allModifiedRelativePaths.isEmpty
                            )
                            callIndex = chunkOutcome.nextCallIndex
                            continue
                        }
                    }

                    await onTurnCheckpointUpdated?(
                        totalAccumulatedResponse,
                        executedSteps,
                        CognitiveNodeChainExecutor.elapsedMilliseconds(from: startTime, using: graphClock),
                        !allModifiedRelativePaths.isEmpty
                    )
                    callIndex += 1
                }
            }
        }

        let totalDurationMs = CognitiveNodeChainExecutor.elapsedMilliseconds(from: startTime, using: graphClock)
        return await DecisionConsultationCoordinator.finalizeTurnOutcome(
            accumulatedResponse: totalAccumulatedResponse,
            modifiedRelativePaths: allModifiedRelativePaths,
            executedSteps: executedSteps,
            totalDurationMilliseconds: totalDurationMs,
            onChunkEmitted: onChunkEmitted,
            onTurnCheckpointUpdated: onTurnCheckpointUpdated
        )
    }
}
