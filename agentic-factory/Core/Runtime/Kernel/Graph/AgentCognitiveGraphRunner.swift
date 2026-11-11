//
//  AgentCognitiveGraphRunner.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Kernel/Graph
//  Координатор когнитивного графа состояний [THK] ⇄ [DEC] → [EXC] с тремя изолированными ветками памяти и живым переключением спиннеров плиток моделей (SDD AC-1..AC-8 / SRP / OCP / DIP / Sendable)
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

/// Главный оркестратор когнитивного графа состояний агента (`[THK] ⇄ [DEC] → [EXC]` — `SDD AC-1..AC-8`).
/// Управляет переходами между узлами `[THK]`, `[DEC]` и `[EXC]`, динамически переключает спиннер активной плитки в `Workspace -> Pipeline`,
/// изолирует 3 ветки контекста (`CognitiveBranchContextStore`) и сохраняет обмены веток в `JSONL` для синхронного `Undo`.
nonisolated public struct AgentCognitiveGraphRunner: Sendable {
    private enum Messages {
        static let blockedToolInThinkingPrefix = "Tool '"
        static let blockedToolInThinkingSuffix = "' is disabled in the [THK] Thinking node while [EXC] Execution node is active. You MUST call 'delegate_execution' to delegate new file creation (write_file) or command execution (run_command) to [EXC]."
    }

    private let chainExecutor: CognitiveNodeChainExecutor
    private let decisionRunner: CognitiveDecisionNodeRunner
    private let executionRunner: CognitiveExecutionNodeRunner
    private let toolDispatcher: any AgentToolDispatching
    private let systemHarnessProvider: any SystemHarnessProviding
    private let maxGraphTransitions: Int
    private let maxExecutionNodeIterations: Int

    public init(
        keychainStore: any LLMKeychainStoring,
        llmClient: any LLMStreamingClientProtocol,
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
        self.chainExecutor = sharedExecutor
        self.decisionRunner = CognitiveDecisionNodeRunner(chainExecutor: sharedExecutor)
        self.executionRunner = CognitiveExecutionNodeRunner(
            chainExecutor: sharedExecutor,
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
                    if totalAccumulatedResponse.trimmedNonEmpty == nil, !executedSteps.isEmpty {
                        let fallbackText = CognitiveNodeChainExecutor.fallbackCompletionSummary(
                            modifiedPaths: allModifiedRelativePaths,
                            executedSteps: executedSteps
                        )
                        await onChunkEmitted(fallbackText)
                        totalAccumulatedResponse = fallbackText
                        await onTurnCheckpointUpdated?(
                            totalAccumulatedResponse,
                            executedSteps,
                            currentDurationMs,
                            !allModifiedRelativePaths.isEmpty
                        )
                    }
                    return .succeeded(
                        accumulatedResponse: totalAccumulatedResponse,
                        modifiedRelativePaths: allModifiedRelativePaths,
                        executedSteps: executedSteps,
                        totalDurationMilliseconds: currentDurationMs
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
                    // Контур изоляции Sticky Read-Only: перехват мутирующих инструментов без мутации схем tools (AC-4, AC-5)
                    if let blockedResult = SlashCommandExecutionGate.interceptToolCallIfNeeded(
                        call,
                        blocksMutatingTools: blocksMutatingTools,
                        allowedReadOnlyMCPToolNames: readOnlyMCPToolNames,
                        systemHarnessProvider: systemHarnessProvider
                    ) {
                        let gateStep = ConversationAgentStepItem(
                            id: UUID(),
                            kind: .custom(SlashCommandTokens.processStepReadOnlyGate),
                            title: "",
                            targetLabel: call.toolName,
                            durationMilliseconds: 0,
                            status: .warning,
                            detailContent: blockedResult.content
                        )
                        await onStepStarted?(gateStep)
                        await onStepCompleted?(gateStep)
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
                            let rawDecisionArgs = Self.decodeDecisionArguments(from: call.argumentsJSON)
                            let decisionArgs: ConsultDecisionToolArguments
                            if blocksMutatingTools {
                                let readOnlyNote = SlashCommandExecutionGate.decisionReadOnlyContextNotice
                                let enhancedContext = rawDecisionArgs.contextSummary.isEmpty
                                    ? readOnlyNote
                                    : "\(rawDecisionArgs.contextSummary)\n\(readOnlyNote)"
                                decisionArgs = ConsultDecisionToolArguments(
                                    question: rawDecisionArgs.question,
                                    options: rawDecisionArgs.options,
                                    contextSummary: enhancedContext
                                )
                            } else {
                                decisionArgs = rawDecisionArgs
                            }

                            let activeDecisionChain = configuration.decisionChain.isEmpty
                                ? configuration.thinkingChain
                                : configuration.decisionChain

                            await onActiveModuleChanged?(.decision)
                            let decisionOutcome = await decisionRunner.runDecisionNode(
                                sessionID: resolvedSessionID,
                                actorTag: actorTag,
                                arguments: decisionArgs,
                                priorDecisionHistory: branchStore.messages(for: .decision),
                                decisionSystemPrompt: configuration.decisionSystemPrompt ?? configuration.thinkingSystemPrompt,
                                decisionChain: activeDecisionChain,
                                contextGraph: liveContextGraph,
                                branchIsolatedSavedTokens: branchStore.isolatedSavedTokens(excluding: .decision),
                                onStepStarted: onStepStarted,
                                onStepCompleted: onStepCompleted,
                                onLogEmitted: onLogEmitted,
                                onStepTelemetryEmitted: onStepTelemetryEmitted
                            )

                            switch decisionOutcome {
                            case let .failed(errorMessage, failedStep):
                                executedSteps.append(failedStep)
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

                            case let .succeeded(verdict, promptText, rawResponseText, completedStep):
                                executedSteps.append(completedStep)
                                branchStore.appendBranchExchange(
                                    module: .decision,
                                    requestText: promptText,
                                    responseText: rawResponseText
                                )
                                await onBranchTurnRecorded?(.decision, promptText, rawResponseText)

                                if verdict.resolution == .escalateToUser {
                                    await onActiveModuleChanged?(.thinking)
                                    await onChunkEmitted(
                                        CognitiveNodeChainExecutor.needsParagraphSeparator(
                                            prior: totalAccumulatedResponse,
                                            addition: verdict.answer
                                        ) ? CognitiveNodeChainExecutor.paragraphSeparator + verdict.answer : verdict.answer
                                    )
                                    totalAccumulatedResponse = CognitiveNodeChainExecutor.combineStepTexts(
                                        prior: totalAccumulatedResponse,
                                        addition: verdict.answer
                                    )
                                    let finalDuration = CognitiveNodeChainExecutor.elapsedMilliseconds(from: startTime, using: graphClock)
                                    await onTurnCheckpointUpdated?(
                                        totalAccumulatedResponse,
                                        executedSteps,
                                        finalDuration,
                                        !allModifiedRelativePaths.isEmpty
                                    )
                                    return .succeeded(
                                        accumulatedResponse: totalAccumulatedResponse,
                                        modifiedRelativePaths: allModifiedRelativePaths,
                                        executedSteps: executedSteps,
                                        totalDurationMilliseconds: finalDuration
                                    )
                                }

                                let resultPayload = AgentToolResult(
                                    toolCallID: call.id,
                                    toolName: call.toolName,
                                    content: verdict.answer,
                                    isError: false
                                )
                                branchStore.append(LLMChatMessage.toolResult(resultPayload), to: .thinking)
                            }

                        case .delegateExecution:
                            let execArgs = Self.decodeExecutionArguments(from: call.argumentsJSON)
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
                                workspaceTools: executionNodeTools,
                                toolContext: toolContext?.withCognitiveRouting(
                                    moduleKind: .execution,
                                    isExecutionModuleActive: true
                                ),
                                branchIsolatedSavedTokens: branchStore.isolatedSavedTokens(excluding: .execution),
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
                        } else if CognitiveNodeChainExecutor.isDelegateSubagentCall(call) {
                            var fanOutCalls: [AgentToolCall] = [call]
                            var nextIdx = callIndex + 1
                            while nextIdx < toolCalls.count {
                                let candidate = toolCalls[nextIdx]
                                guard CognitiveNodeChainExecutor.isDelegateSubagentCall(candidate),
                                      SlashCommandExecutionGate.interceptToolCallIfNeeded(
                                          candidate,
                                          blocksMutatingTools: blocksMutatingTools,
                                          allowedReadOnlyMCPToolNames: readOnlyMCPToolNames,
                                          systemHarnessProvider: systemHarnessProvider
                                      ) == nil else {
                                    break
                                }
                                fanOutCalls.append(candidate)
                                nextIdx += 1
                            }

                            let thinkingToolContext = toolContext.withCognitiveRouting(
                                moduleKind: .thinking,
                                isExecutionModuleActive: isExecutionNodeActive
                            ).withContextGraph(liveContextGraph)

                            let batchOutcomes = await chainExecutor.executeSubagentFanOutBatch(
                                calls: fanOutCalls,
                                toolContext: thinkingToolContext,
                                systemHarnessProvider: systemHarnessProvider,
                                onStepStarted: onStepStarted,
                                onStepCompleted: onStepCompleted,
                                onCaptureFileCheckpoint: onCaptureFileCheckpoint,
                                onLogEmitted: onLogEmitted
                            )
                            var didMutateInBatch = false
                            for (toolResult, completedStep) in batchOutcomes {
                                executedSteps.append(completedStep)
                                for path in toolResult.modifiedRelativePaths where !allModifiedRelativePaths.contains(path) {
                                    allModifiedRelativePaths.append(path)
                                }
                                if !toolResult.modifiedRelativePaths.isEmpty {
                                    didMutateInBatch = true
                                }
                                branchStore.append(LLMChatMessage.toolResult(toolResult), to: .thinking)
                            }
                            if didMutateInBatch, toolContext.contextGraphMode.isEnabled {
                                liveContextGraph = WorkspaceContextGraphScanner().scanContextGraph(
                                    workspaceAuthority: toolContext.workspaceAuthority
                                )
                            }
                            await onTurnCheckpointUpdated?(
                                totalAccumulatedResponse,
                                executedSteps,
                                CognitiveNodeChainExecutor.elapsedMilliseconds(from: startTime, using: graphClock),
                                !allModifiedRelativePaths.isEmpty
                            )
                            callIndex = nextIdx
                            continue
                        } else {
                            // Прямой вызов исследовательского, MCP или точечного файлового инструмента в узле [THK] (AC-2, AC-5)
                            let thinkingToolContext = toolContext.withCognitiveRouting(
                                moduleKind: .thinking,
                                isExecutionModuleActive: isExecutionNodeActive
                            ).withContextGraph(liveContextGraph)
                            let (toolResult, completedStep) = await chainExecutor.executeWorkspaceToolCall(
                                call: call,
                                toolContext: thinkingToolContext,
                                onStepStarted: onStepStarted,
                                onStepCompleted: onStepCompleted,
                                onCaptureFileCheckpoint: onCaptureFileCheckpoint,
                                onLogEmitted: onLogEmitted
                            )
                            executedSteps.append(completedStep)
                            for path in toolResult.modifiedRelativePaths where !allModifiedRelativePaths.contains(path) {
                                allModifiedRelativePaths.append(path)
                            }
                            if !toolResult.modifiedRelativePaths.isEmpty,
                               toolContext.contextGraphMode.isEnabled {
                                liveContextGraph = WorkspaceContextGraphScanner().scanContextGraph(
                                    workspaceAuthority: toolContext.workspaceAuthority
                                )
                            }
                            branchStore.append(LLMChatMessage.toolResult(toolResult), to: .thinking)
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
        if totalAccumulatedResponse.trimmedNonEmpty == nil, !executedSteps.isEmpty {
            let fallbackText = CognitiveNodeChainExecutor.fallbackCompletionSummary(
                modifiedPaths: allModifiedRelativePaths,
                executedSteps: executedSteps
            )
            await onChunkEmitted(fallbackText)
            totalAccumulatedResponse = fallbackText
            await onTurnCheckpointUpdated?(
                totalAccumulatedResponse,
                executedSteps,
                totalDurationMs,
                !allModifiedRelativePaths.isEmpty
            )
        }
        return .succeeded(
            accumulatedResponse: totalAccumulatedResponse,
            modifiedRelativePaths: allModifiedRelativePaths,
            executedSteps: executedSteps,
            totalDurationMilliseconds: totalDurationMs
        )
    }

    // MARK: - Парсинг JSON-аргументов когнитивных инструментов

    private static func decodeDecisionArguments(from json: String) -> ConsultDecisionToolArguments {
        guard let dict = try? AgentToolArgumentDecoder.decodeObject(from: json) else {
            return ConsultDecisionToolArguments(question: json)
        }
        let question = (dict[AgentToolTokens.questionParam] as? String)?.trimmedNonEmpty ?? json
        let options = (dict[AgentToolTokens.optionsParam] as? String) ?? ""
        let contextSummary = (dict[AgentToolTokens.contextSummaryParam] as? String) ?? ""
        return ConsultDecisionToolArguments(
            question: question,
            options: options,
            contextSummary: contextSummary
        )
    }

    private static func decodeExecutionArguments(from json: String) -> DelegateExecutionToolArguments {
        guard let dict = try? AgentToolArgumentDecoder.decodeObject(from: json) else {
            return DelegateExecutionToolArguments(taskSpecification: json)
        }
        let spec = (dict[AgentToolTokens.taskSpecificationParam] as? String)?.trimmedNonEmpty ?? json
        let targetFiles = (dict[AgentToolTokens.targetFilesParam] as? String) ?? ""
        let verificationCommand = (dict[AgentToolTokens.verificationCommandParam] as? String)?.trimmedNonEmpty
        return DelegateExecutionToolArguments(
            taskSpecification: spec,
            targetFiles: targetFiles,
            verificationCommand: verificationCommand
        )
    }
}
