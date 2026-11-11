//
//  AgentReActLoopRunner.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Kernel
//  Изолированный раннер многошагового цикла ReAct (Loop Engineering: Think -> Tool Call -> PreToolUse -> Execute -> PostToolUse -> Observe) с маршрутизацией [THK] -> [EXC] и фолбэком моделей (SDD AC-6, AC-7 / SRP / DIP / DRY / Sendable / Zero Magic)
//

import Foundation

/// Результат выполнения полного многошагового цикла `ReAct` или когнитивного графа (`AC-4`, `AC-5`, `AC-7`).
nonisolated public enum AgentReActLoopOutcome: Sendable, Equatable {
    case succeeded(
        accumulatedResponse: String,
        modifiedRelativePaths: [String],
        executedSteps: [ConversationAgentStepItem] = [],
        totalDurationMilliseconds: Int = 0
    )
    case failed(errorMessage: String)

    public var accumulatedResponse: String? {
        if case let .succeeded(resp, _, _, _) = self { return resp }
        return nil
    }

    public var modifiedRelativePaths: [String]? {
        if case let .succeeded(_, paths, _, _) = self { return paths }
        return nil
    }

    public var executedSteps: [ConversationAgentStepItem] {
        if case let .succeeded(_, _, steps, _) = self { return steps }
        return []
    }

    public var totalDurationMilliseconds: Int {
        if case let .succeeded(_, _, _, dur) = self { return dur }
        return 0
    }
}

/// Изолированный сервис выполнения линейного многошагового цикла `ReAct` (`Loop Engineering` — `AC-7`).
/// Переиспользует `CognitiveNodeChainExecutor` для потоковых вызовов LLM и файловых инструментов (`100% DRY`).
nonisolated public struct AgentReActLoopRunner: Sendable {
    private let chainExecutor: CognitiveNodeChainExecutor
    private let toolDispatcher: any AgentToolDispatching
    private let systemHarnessProvider: any SystemHarnessProviding
    private let maxIterationsOverride: Int?

    public init(
        keychainStore: any LLMKeychainStoring,
        llmClient: any LLMStreamingClientProtocol,
        toolDispatcher: any AgentToolDispatching = AgentToolDispatcher(),
        systemHarnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared,
        promptCacheCoordinator: BranchPromptCacheCoordinator = BranchPromptCacheCoordinator(),
        readCacheStore: ToolOutputReadCacheStore = ToolOutputReadCacheStore(),
        rateLimitCoordinator: LLMRateLimitThrottleCoordinator = LLMRateLimitThrottleCoordinator(),
        rateLimitMode: AgentAPIRateLimitMode = .unlimited,
        maxIterations: Int? = nil
    ) {
        self.chainExecutor = CognitiveNodeChainExecutor(
            keychainStore: keychainStore,
            llmClient: llmClient,
            toolDispatcher: toolDispatcher,
            promptCacheCoordinator: promptCacheCoordinator,
            readCacheStore: readCacheStore,
            rateLimitCoordinator: rateLimitCoordinator,
            rateLimitMode: rateLimitMode
        )
        self.toolDispatcher = toolDispatcher
        self.systemHarnessProvider = systemHarnessProvider
        self.maxIterationsOverride = maxIterations
    }

    /// Запускает цикл `ReAct` (до `effectiveMaxIterations` шагов) с маршрутизацией шага 1 через `[THK]` и шагов `2+` через `[EXC]` (с фолбэком на `[THK]`).
    public func run(
        actorTag: AgentActorTag,
        initialMessages: [LLMChatMessage],
        systemPrompt: String?,
        thinkingChain: [LLMModelDescriptor],
        executionChain: [LLMModelDescriptor],
        toolContext: AgentToolExecutionContext?,
        mcpToolsByModule: [AgentModelModuleKind: [AgentToolDefinition]] = [:],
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
        onTurnCheckpointUpdated: (@Sendable (String, [ConversationAgentStepItem], Int, Bool) async -> Void)? = nil,
        onStepTelemetryEmitted: (@Sendable (CognitiveStepTelemetryReport) async -> Void)? = nil,
        onWorkspaceToolCompleted: (@Sendable (AgentToolCall, AgentToolResult) async -> Void)? = nil
    ) async -> AgentReActLoopOutcome {
        let loopClock = ContinuousClock()
        let loopStartTime = loopClock.now
        var conversationMessages = BranchPromptCacheCoordinator.appendingContextDeltaIfNeeded(
            nil,
            slashCommandDirectiveBlock: slashCommandDirectiveXML,
            to: initialMessages
        )
        var totalAccumulatedResponse = ""
        var allModifiedRelativePaths: [String] = []
        var executedSteps: [ConversationAgentStepItem] = []

        let blueprint = systemHarnessProvider.blueprint(for: actorTag)
        let routePolicy = blueprint.routePolicy
        let baseMaxIterations = maxIterationsOverride ?? routePolicy.maxReActIterations
        let effectiveMaxIterations = max(
            SystemHarnessCognitiveRoutePolicy.initialStepIndex,
            SlashCommandExecutionGate.scaledLimit(baseMaxIterations, multiplier: iterationMultiplier)
        )

        let baseWorkspaceTools: [AgentToolDefinition] = toolContext?.activeWorkspaceTools(
            from: toolDispatcher.registeredDefinitions,
            blueprint: blueprint
        ) ?? []
        let hasSeparateExecutionChain = !executionChain.isEmpty && (executionChain != thinkingChain)
        let resolvedSessionID = toolContext?.sessionID ?? UUID()
        var liveContextGraph = toolContext?.contextGraphSnapshot ?? .empty

        for iteration in SystemHarnessCognitiveRoutePolicy.initialStepIndex...effectiveMaxIterations {
            let (activeModule, activeChain) = resolveStepModuleAndChain(
                for: iteration,
                routePolicy: routePolicy,
                thinkingChain: thinkingChain,
                executionChain: executionChain
            )
            await onActiveModuleChanged?(activeModule)

            let moduleMCPTools = (toolContext != nil) ? (mcpToolsByModule[activeModule] ?? []) : []
            let activeTools = baseWorkspaceTools + moduleMCPTools

            let priorResponseSnapshot = totalAccumulatedResponse
            let currentStepsSnapshot = executedSteps
            let hasModifiedPathsSnapshot = !allModifiedRelativePaths.isEmpty

            let stepResult = await chainExecutor.executeStepWithFallback(
                sessionID: resolvedSessionID,
                actorTag: actorTag,
                moduleKind: activeModule,
                chain: activeChain,
                messages: conversationMessages,
                systemPrompt: systemPrompt,
                tools: activeTools,
                contextGraph: liveContextGraph,
                priorAccumulatedResponse: priorResponseSnapshot,
                canResetEntireMessageOnFailure: (iteration == SystemHarnessCognitiveRoutePolicy.initialStepIndex && totalAccumulatedResponse.isEmpty && executedSteps.isEmpty),
                emitChunksToChat: true,
                onChunkEmitted: onChunkEmitted,
                onPartialStepReset: onPartialStepReset,
                onLogEmitted: onLogEmitted,
                onStreamingCheckpoint: { partialCombinedResponse in
                    await onTurnCheckpointUpdated?(
                        partialCombinedResponse,
                        currentStepsSnapshot,
                        CognitiveNodeChainExecutor.elapsedMilliseconds(from: loopStartTime, using: loopClock),
                        hasModifiedPathsSnapshot
                    )
                },
                onStepTelemetryEmitted: onStepTelemetryEmitted
            )

            switch stepResult {
            case let .failure(errorMessage):
                if !totalAccumulatedResponse.isEmpty || !executedSteps.isEmpty {
                    let combinedFailureText = CognitiveNodeChainExecutor.combineStepTexts(
                        prior: totalAccumulatedResponse,
                        addition: errorMessage
                    )
                    await onTurnCheckpointUpdated?(
                        combinedFailureText,
                        executedSteps,
                        CognitiveNodeChainExecutor.elapsedMilliseconds(from: loopStartTime, using: loopClock),
                        !allModifiedRelativePaths.isEmpty
                    )
                }
                return .failed(errorMessage: errorMessage)

            case let .success(stepText, toolCalls):
                totalAccumulatedResponse = CognitiveNodeChainExecutor.combineStepTexts(
                    prior: totalAccumulatedResponse,
                    addition: stepText
                )

                let loopTotalDurationMs = CognitiveNodeChainExecutor.elapsedMilliseconds(from: loopStartTime, using: loopClock)
                if !totalAccumulatedResponse.isEmpty || !executedSteps.isEmpty {
                    await onTurnCheckpointUpdated?(
                        totalAccumulatedResponse,
                        executedSteps,
                        loopTotalDurationMs,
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
                            loopTotalDurationMs,
                            !allModifiedRelativePaths.isEmpty
                        )
                    }
                    return .succeeded(
                        accumulatedResponse: totalAccumulatedResponse,
                        modifiedRelativePaths: allModifiedRelativePaths,
                        executedSteps: executedSteps,
                        totalDurationMilliseconds: loopTotalDurationMs
                    )
                }

                guard let toolContext else {
                    return .succeeded(
                        accumulatedResponse: totalAccumulatedResponse,
                        modifiedRelativePaths: allModifiedRelativePaths,
                        executedSteps: executedSteps,
                        totalDurationMilliseconds: loopTotalDurationMs
                    )
                }

                conversationMessages.append(
                    LLMChatMessage(
                        role: .agent,
                        content: stepText,
                        toolCalls: toolCalls
                    )
                )

                var callIndex = 0
                while callIndex < toolCalls.count {
                    let call = toolCalls[callIndex]
                    // Контур изоляции Sticky Read-Only: перехват мутирующих инструментов без изменения wire-схемы tools (AC-4, AC-5)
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
                            CognitiveNodeChainExecutor.elapsedMilliseconds(from: loopStartTime, using: loopClock),
                            !allModifiedRelativePaths.isEmpty
                        )

                        conversationMessages.append(LLMChatMessage.toolResult(blockedResult))
                        callIndex += 1
                        continue
                    }

                    let stepToolContext = toolContext.withCognitiveRouting(
                        moduleKind: activeModule,
                        isExecutionModuleActive: hasSeparateExecutionChain
                    ).withContextGraph(liveContextGraph)

                    if CognitiveNodeChainExecutor.isDelegateSubagentCall(call) {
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

                        let batchOutcomes = await chainExecutor.executeSubagentFanOutBatch(
                            calls: fanOutCalls,
                            toolContext: stepToolContext,
                            systemHarnessProvider: systemHarnessProvider,
                            onStepStarted: onStepStarted,
                            onStepCompleted: onStepCompleted,
                            onCaptureFileCheckpoint: onCaptureFileCheckpoint,
                            onLogEmitted: onLogEmitted,
                            onWorkspaceToolCompleted: onWorkspaceToolCompleted
                        )
                        var didMutateInBatch = false
                        for (toolResult, completedStep) in batchOutcomes {
                            executedSteps.append(completedStep)
                            for modifiedPath in toolResult.modifiedRelativePaths where !allModifiedRelativePaths.contains(modifiedPath) {
                                allModifiedRelativePaths.append(modifiedPath)
                            }
                            if !toolResult.modifiedRelativePaths.isEmpty {
                                didMutateInBatch = true
                            }
                            conversationMessages.append(LLMChatMessage.toolResult(toolResult))
                        }
                        if didMutateInBatch, toolContext.contextGraphMode.isEnabled {
                            liveContextGraph = WorkspaceContextGraphScanner().scanContextGraph(
                                workspaceAuthority: toolContext.workspaceAuthority
                            )
                        }
                        await onTurnCheckpointUpdated?(
                            totalAccumulatedResponse,
                            executedSteps,
                            CognitiveNodeChainExecutor.elapsedMilliseconds(from: loopStartTime, using: loopClock),
                            !allModifiedRelativePaths.isEmpty
                        )
                        callIndex = nextIdx
                        continue
                    }

                    let (toolResult, completedStep) = await chainExecutor.executeWorkspaceToolCall(
                        call: call,
                        toolContext: stepToolContext,
                        onStepStarted: onStepStarted,
                        onStepCompleted: onStepCompleted,
                        onCaptureFileCheckpoint: onCaptureFileCheckpoint,
                        onLogEmitted: onLogEmitted,
                        onWorkspaceToolCompleted: onWorkspaceToolCompleted
                    )
                    executedSteps.append(completedStep)

                    for modifiedPath in toolResult.modifiedRelativePaths where !allModifiedRelativePaths.contains(modifiedPath) {
                        allModifiedRelativePaths.append(modifiedPath)
                    }
                    if !toolResult.modifiedRelativePaths.isEmpty,
                       toolContext.contextGraphMode.isEnabled {
                        liveContextGraph = WorkspaceContextGraphScanner().scanContextGraph(
                            workspaceAuthority: toolContext.workspaceAuthority
                        )
                    }

                    await onTurnCheckpointUpdated?(
                        totalAccumulatedResponse,
                        executedSteps,
                        CognitiveNodeChainExecutor.elapsedMilliseconds(from: loopStartTime, using: loopClock),
                        !allModifiedRelativePaths.isEmpty
                    )

                    conversationMessages.append(LLMChatMessage.toolResult(toolResult))
                    callIndex += 1
                }

                if iteration == effectiveMaxIterations {
                    await onLogEmitted(
                        AgentRuntimeLogRecord(
                            level: .warning,
                            actorTag: actorTag,
                            message: systemHarnessProvider.maxReActIterationsReachedNotice
                        )
                    )
                }
            }
        }

        let loopTotalDurationMs = CognitiveNodeChainExecutor.elapsedMilliseconds(from: loopStartTime, using: loopClock)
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
                loopTotalDurationMs,
                !allModifiedRelativePaths.isEmpty
            )
        }
        return .succeeded(
            accumulatedResponse: totalAccumulatedResponse,
            modifiedRelativePaths: allModifiedRelativePaths,
            executedSteps: executedSteps,
            totalDurationMilliseconds: loopTotalDurationMs
        )
    }

    private func resolveStepModuleAndChain(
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
