//
//  AgentReActLoopRunner.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Kernel
//  Изолированный раннер многошагового цикла ReAct (Think -> Tool Call -> PreToolUse -> Execute -> PostToolUse -> Observe) с маршрутизацией [THK] -> [EXC] и фолбэком моделей (SDD AC-6, AC-7 / SRP / DIP / Sendable / Zero Magic)
//

import Foundation

/// Результат выполнения полного многошагового цикла `ReAct` (`AC-7`).
nonisolated public enum AgentReActLoopOutcome: Sendable, Equatable {
    case succeeded(accumulatedResponse: String, modifiedRelativePaths: [String])
    case failed(errorMessage: String)
}

/// Изолированный сервис выполнения многошагового цикла `ReAct` для кодинг-агента (`AC-7`).
nonisolated public struct AgentReActLoopRunner: Sendable {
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
        onLogEmitted: @Sendable (AgentRuntimeLogRecord) async -> Void
    ) async -> AgentReActLoopOutcome {
        var conversationMessages = initialMessages
        var totalAccumulatedResponse = ""
        var allModifiedRelativePaths: [String] = []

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

            let stepResult = await executeSingleStepWithFallback(
                actorTag: actorTag,
                chain: activeChain,
                messages: conversationMessages,
                systemPrompt: systemPrompt,
                tools: activeTools,
                canResetEntireMessageOnFailure: (iteration == SystemHarnessCognitiveRoutePolicy.initialStepIndex && totalAccumulatedResponse.isEmpty),
                onChunkEmitted: onChunkEmitted,
                onPartialStepReset: onPartialStepReset,
                onLogEmitted: onLogEmitted
            )

            switch stepResult {
            case let .failure(errorMessage):
                return .failed(errorMessage: errorMessage)

            case let .success(stepText, toolCalls):
                totalAccumulatedResponse += stepText

                guard !toolCalls.isEmpty, let toolContext else {
                    return .succeeded(
                        accumulatedResponse: totalAccumulatedResponse,
                        modifiedRelativePaths: allModifiedRelativePaths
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
                    let outcome = await toolDispatcher.dispatch(call: call, context: toolContext)
                    let inlineStatus = AgentToolTokens.formatInlineChatStatus(
                        toolName: call.toolName,
                        argumentSummary: outcome.argumentSummary
                    )
                    totalAccumulatedResponse += inlineStatus
                    await onChunkEmitted(inlineStatus)

                    for log in outcome.emittedLogs {
                        await onLogEmitted(log)
                    }

                    for modifiedPath in outcome.result.modifiedRelativePaths where !allModifiedRelativePaths.contains(modifiedPath) {
                        allModifiedRelativePaths.append(modifiedPath)
                    }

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

        return .succeeded(
            accumulatedResponse: totalAccumulatedResponse,
            modifiedRelativePaths: allModifiedRelativePaths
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
        canResetEntireMessageOnFailure: Bool,
        onChunkEmitted: @MainActor @Sendable (String) -> Void,
        onPartialStepReset: @MainActor @Sendable () -> Void,
        onLogEmitted: @Sendable (AgentRuntimeLogRecord) async -> Void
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

                for try await event in llmClient.streamChatEvents(request: request) {
                    switch event {
                    case let .textDelta(chunk):
                        guard !chunk.isEmpty else { continue }
                        stepText += chunk
                        await onChunkEmitted(chunk)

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
}
