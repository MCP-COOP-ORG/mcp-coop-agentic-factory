//
//  AgentReActLoopRunner.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Kernel
//  Изолированный раннер многошагового цикла ReAct (Think -> Tool Call -> PreToolUse -> Execute -> PostToolUse -> Observe) с маршрутизацией [THK] -> [EXC] и фолбэком моделей (SDD AC-6, AC-7 / SRP / DIP / Sendable / Zero Magic)
//

import Foundation

/// Результат выполнения полного многошагового цикла `ReAct` (`AC-4`, `AC-5`, `AC-7`).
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

/// Изолированный сервис выполнения многошагового цикла `ReAct` для кодинг-агента (`AC-7`).
nonisolated public struct AgentReActLoopRunner: Sendable {
    private static let newlineString = "\n"
    private static let paragraphSeparator = "\n\n"
    private static let minimumDurationMilliseconds = 1
    private static let millisecondsPerSecond: Int64 = 1_000
    private static let attosecondsPerMillisecond: Int64 = 1_000_000_000_000_000

    private let keychainStore: any LLMKeychainStoring
    private let llmClient: any LLMStreamingClientProtocol
    private let toolDispatcher: any AgentToolDispatching
    private let systemHarnessProvider: any SystemHarnessProviding
    private let maxIterationsOverride: Int?

    public init(
        keychainStore: any LLMKeychainStoring,
        llmClient: any LLMStreamingClientProtocol,
        toolDispatcher: any AgentToolDispatching = AgentToolDispatcher(),
        systemHarnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared,
        maxIterations: Int? = nil
    ) {
        self.keychainStore = keychainStore
        self.llmClient = llmClient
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
        onChunkEmitted: @MainActor @Sendable (String) -> Void,
        onPartialStepReset: @MainActor @Sendable () -> Void,
        onLogEmitted: @Sendable (AgentRuntimeLogRecord) async -> Void,
        onStepStarted: (@MainActor @Sendable (ConversationAgentStepItem) -> Void)? = nil,
        onStepCompleted: (@MainActor @Sendable (ConversationAgentStepItem) -> Void)? = nil,
        onCaptureFileCheckpoint: (@Sendable (String) async -> Void)? = nil,
        onTurnCheckpointUpdated: (@Sendable (String, [ConversationAgentStepItem], Int, Bool) async -> Void)? = nil
    ) async -> AgentReActLoopOutcome {
        let loopClock = ContinuousClock()
        let loopStartTime = loopClock.now
        var conversationMessages = initialMessages
        var totalAccumulatedResponse = ""
        var allModifiedRelativePaths: [String] = []
        var executedSteps: [ConversationAgentStepItem] = []

        let blueprint = systemHarnessProvider.blueprint(for: actorTag)
        let routePolicy = blueprint.routePolicy
        let effectiveMaxIterations = max(
            SystemHarnessCognitiveRoutePolicy.initialStepIndex,
            maxIterationsOverride ?? routePolicy.maxReActIterations
        )

        let allowedToolNames = Set(blueprint.allowedToolKinds.map(\.rawValue))
        let activeTools: [AgentToolDefinition] = (toolContext != nil)
            ? toolDispatcher.registeredDefinitions.filter { allowedToolNames.contains($0.name) }
            : []

        for iteration in SystemHarnessCognitiveRoutePolicy.initialStepIndex...effectiveMaxIterations {
            let activeChain = resolveStepChain(
                for: iteration,
                routePolicy: routePolicy,
                thinkingChain: thinkingChain,
                executionChain: executionChain
            )

            let priorResponseSnapshot = totalAccumulatedResponse
            let currentStepsSnapshot = executedSteps
            let hasModifiedPathsSnapshot = !allModifiedRelativePaths.isEmpty

            let stepResult = await executeSingleStepWithFallback(
                actorTag: actorTag,
                chain: activeChain,
                messages: conversationMessages,
                systemPrompt: systemPrompt,
                tools: activeTools,
                priorAccumulatedResponse: priorResponseSnapshot,
                canResetEntireMessageOnFailure: (iteration == SystemHarnessCognitiveRoutePolicy.initialStepIndex && totalAccumulatedResponse.isEmpty),
                onChunkEmitted: onChunkEmitted,
                onPartialStepReset: onPartialStepReset,
                onLogEmitted: onLogEmitted,
                onStreamingCheckpoint: { partialCombinedResponse in
                    await onTurnCheckpointUpdated?(
                        partialCombinedResponse,
                        currentStepsSnapshot,
                        Self.elapsedMilliseconds(from: loopStartTime, using: loopClock),
                        hasModifiedPathsSnapshot
                    )
                }
            )

            switch stepResult {
            case let .failure(errorMessage):
                return .failed(errorMessage: errorMessage)

            case let .success(stepText, toolCalls):
                totalAccumulatedResponse = Self.combineStepTexts(
                    prior: totalAccumulatedResponse,
                    addition: stepText
                )

                let loopTotalDurationMs = Self.elapsedMilliseconds(from: loopStartTime, using: loopClock)
                if !totalAccumulatedResponse.isEmpty || !executedSteps.isEmpty {
                    await onTurnCheckpointUpdated?(
                        totalAccumulatedResponse,
                        executedSteps,
                        loopTotalDurationMs,
                        !allModifiedRelativePaths.isEmpty
                    )
                }

                if toolCalls.isEmpty {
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

                // Записываем сообщение ассистента с вызовами инструментов в контекст цикла
                conversationMessages.append(
                    LLMChatMessage(
                        role: .agent,
                        content: stepText,
                        toolCalls: toolCalls
                    )
                )

                // Выполняем каждый запрошенный инструмент через AgentToolDispatcher (PreToolUse -> Exec -> PostToolUse)
                for call in toolCalls {
                    let summary = toolDispatcher.summarizeArguments(for: call)
                    let isFileMutation = (call.toolName == AgentToolKind.writeFile.rawValue || call.toolName == AgentToolKind.editFile.rawValue)
                    let isFileRead = (call.toolName == AgentToolKind.readFile.rawValue)
                    let isFileTool = isFileMutation || isFileRead
                    let targetPath = summary.isEmpty ? nil : summary

                    if isFileMutation, let targetPath {
                        await onCaptureFileCheckpoint?(targetPath)
                    }

                    var oldContent: String? = nil
                    if isFileMutation, let targetPath {
                        let fileURL = toolContext.workspaceAuthority.rootDirectoryURL.appendingPathComponent(targetPath)
                        oldContent = try? String(contentsOf: fileURL, encoding: .utf8)
                    }

                    let stepID = UUID()
                    let processKind: ConversationProcessKind
                    if let toolKind = AgentToolKind(rawValue: call.toolName) {
                        processKind = .tool(toolKind)
                    } else {
                        processKind = .custom(call.toolName)
                    }

                    let runningStep = ConversationAgentStepItem(
                        id: stepID,
                        kind: processKind,
                        title: call.toolName,
                        targetLabel: targetPath,
                        filePath: isFileTool ? targetPath : nil,
                        status: .running
                    )
                    await onStepStarted?(runningStep)

                    let toolClock = ContinuousClock()
                    let toolStartTime = toolClock.now

                    let outcome = await toolDispatcher.dispatch(call: call, context: toolContext)
                    let toolDurationMs = Self.elapsedMilliseconds(from: toolStartTime, using: toolClock)

                    var diffStat: AgentDiffLineStat? = nil
                    if isFileMutation, let targetPath {
                        let fileURL = toolContext.workspaceAuthority.rootDirectoryURL.appendingPathComponent(targetPath)
                        let newContent = (try? String(contentsOf: fileURL, encoding: .utf8)) ?? ""
                        diffStat = ConversationContentParser.computeLineDiffStat(oldText: oldContent, newText: newContent)
                    }

                    let completedStep = ConversationAgentStepItem(
                        id: stepID,
                        kind: processKind,
                        title: call.toolName,
                        targetLabel: targetPath,
                        filePath: isFileTool ? targetPath : nil,
                        diffStat: diffStat,
                        durationMilliseconds: toolDurationMs,
                        status: outcome.result.isError ? .failed : .succeeded,
                        detailContent: outcome.result.content
                    )
                    executedSteps.append(completedStep)
                    await onStepCompleted?(completedStep)

                    for log in outcome.emittedLogs {
                        await onLogEmitted(log)
                    }

                    for modifiedPath in outcome.result.modifiedRelativePaths where !allModifiedRelativePaths.contains(modifiedPath) {
                        allModifiedRelativePaths.append(modifiedPath)
                    }

                    await onTurnCheckpointUpdated?(
                        totalAccumulatedResponse,
                        executedSteps,
                        Self.elapsedMilliseconds(from: loopStartTime, using: loopClock),
                        !allModifiedRelativePaths.isEmpty
                    )

                    conversationMessages.append(LLMChatMessage.toolResult(outcome.result))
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

        let loopTotalDurationMs = Self.elapsedMilliseconds(from: loopStartTime, using: loopClock)

        return .succeeded(
            accumulatedResponse: totalAccumulatedResponse,
            modifiedRelativePaths: allModifiedRelativePaths,
            executedSteps: executedSteps,
            totalDurationMilliseconds: loopTotalDurationMs
        )
    }

    // MARK: - Маршрутизация цепочки моделей по политике графа и одиночный шаг запроса

    private func resolveStepChain(
        for iteration: Int,
        routePolicy: SystemHarnessCognitiveRoutePolicy,
        thinkingChain: [LLMModelDescriptor],
        executionChain: [LLMModelDescriptor]
    ) -> [LLMModelDescriptor] {
        let isInitialStep = (iteration == SystemHarnessCognitiveRoutePolicy.initialStepIndex)
        let targetModule = isInitialStep ? routePolicy.initialStepModule : routePolicy.toolContinuationModule
        let primaryChain = (targetModule == .execution) ? executionChain : thinkingChain
        if !primaryChain.isEmpty {
            return primaryChain
        }
        guard routePolicy.fallbackToInitialModule else {
            return []
        }
        return (routePolicy.initialStepModule == .execution) ? executionChain : thinkingChain
    }

    private enum SingleStepResult: Sendable {
        case success(text: String, toolCalls: [AgentToolCall])
        case failure(errorMessage: String)
    }

    private func executeSingleStepWithFallback(
        actorTag: AgentActorTag,
        chain: [LLMModelDescriptor],
        messages: [LLMChatMessage],
        systemPrompt: String?,
        tools: [AgentToolDefinition],
        priorAccumulatedResponse: String,
        canResetEntireMessageOnFailure: Bool,
        onChunkEmitted: @MainActor @Sendable (String) -> Void,
        onPartialStepReset: @MainActor @Sendable () -> Void,
        onLogEmitted: @Sendable (AgentRuntimeLogRecord) async -> Void,
        onStreamingCheckpoint: @Sendable (String) async -> Void
    ) async -> SingleStepResult {
        for (index, model) in chain.enumerated() {
            let startMessage = await MainActor.run {
                AppStrings.runtimeLLMRequestStarted(
                    modelTitle: model.title,
                    provider: model.provider,
                    modelID: model.modelIdentifier
                )
            }
            await onLogEmitted(AgentRuntimeLogRecord(level: .info, actorTag: actorTag, message: startMessage))

            do {
                guard let rawKey = try keychainStore.loadAPIKey(forModelID: model.id),
                      let apiKey = rawKey.trimmedNonEmpty else {
                    throw LLMRuntimeError.missingAPIKey(modelTitle: model.title)
                }

                let request = LLMChatRequest(
                    model: model,
                    apiKey: apiKey,
                    messages: messages,
                    systemPrompt: systemPrompt,
                    tools: tools
                )

                var stepText = ""
                var stepToolCalls: [AgentToolCall] = []
                var lastCheckpointedLength = 0

                for try await event in llmClient.streamChatEvents(request: request) {
                    switch event {
                    case let .textDelta(chunk):
                        guard !chunk.isEmpty else { continue }
                        if stepText.isEmpty && Self.needsParagraphSeparator(prior: priorAccumulatedResponse, addition: chunk) {
                            await onChunkEmitted(Self.paragraphSeparator)
                        }
                        stepText += chunk
                        await onChunkEmitted(chunk)

                        if stepText.count - lastCheckpointedLength >= SandboxTokens.streamingPersistenceCheckpointCharacterInterval {
                            lastCheckpointedLength = stepText.count
                            let combined = Self.combineStepTexts(prior: priorAccumulatedResponse, addition: stepText)
                            await onStreamingCheckpoint(combined)
                        }

                    case let .toolCall(call):
                        stepToolCalls.append(call)
                    }
                }

                let successMessage = await MainActor.run {
                    AppStrings.runtimeLLMRequestSucceeded(modelTitle: model.title)
                }
                await onLogEmitted(AgentRuntimeLogRecord(level: .success, actorTag: actorTag, message: successMessage))
                return .success(text: stepText, toolCalls: stepToolCalls)
            } catch {
                if canResetEntireMessageOnFailure {
                    await onPartialStepReset()
                }
                let reason = (error as? LocalizedError)?.errorDescription ?? String(describing: error)
                let canFallback = (error as? LLMRuntimeError)?.shouldTriggerFallback ?? true

                if canFallback, index + 1 < chain.count {
                    let nextModel = chain[index + 1]
                    let fallbackMessage = await MainActor.run {
                        AppStrings.runtimeLLMFallbackTriggered(
                            failedModel: model.title,
                            nextModel: nextModel.title,
                            reason: reason
                        )
                    }
                    await onLogEmitted(AgentRuntimeLogRecord(level: .warning, actorTag: actorTag, message: fallbackMessage))
                    continue
                } else {
                    let failedMessage = await MainActor.run {
                        AppStrings.runtimeLLMRequestFailed(modelTitle: model.title, reason: reason)
                    }
                    await onLogEmitted(AgentRuntimeLogRecord(level: .error, actorTag: actorTag, message: failedMessage))
                    return .failure(errorMessage: failedMessage)
                }
            }
        }

        let noModelMsg = await MainActor.run { AppStrings.runtimeLLMNoModelConfigured }
        return .failure(errorMessage: noModelMsg)
    }

    private static func elapsedMilliseconds(from start: ContinuousClock.Instant, using clock: ContinuousClock) -> Int {
        let duration = clock.now - start
        return max(
            minimumDurationMilliseconds,
            Int(duration.components.seconds * millisecondsPerSecond + duration.components.attoseconds / attosecondsPerMillisecond)
        )
    }

    private static func needsParagraphSeparator(prior: String, addition: String) -> Bool {
        !prior.isEmpty && !addition.isEmpty && !prior.hasSuffix(newlineString) && !addition.hasPrefix(newlineString)
    }

    private static func combineStepTexts(prior: String, addition: String) -> String {
        guard !addition.isEmpty else { return prior }
        guard !prior.isEmpty else { return addition }
        if needsParagraphSeparator(prior: prior, addition: addition) {
            return prior + paragraphSeparator + addition
        }
        return prior + addition
    }
}
