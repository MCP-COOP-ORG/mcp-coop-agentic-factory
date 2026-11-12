//
//  DecisionsChainExecutor.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/LLM
//  Единый Sendable-исполнитель негенеративных запросов Decisions API с ротацией цепочки фолбэка, защитой квот RPM/TPM, кулдаунами при 429, опциональным таймаутом и телеметрией 0 выходных токенов (SDD con-runtime-decisions-api AC-1, AC-4, AC-6, AC-7 / 100% DRY / SRP / Sendable)
//

import Foundation

/// Результат выполнения негенеративной оценки вопросов по цепочке моделей `Decisions API`.
nonisolated public enum DecisionsChainEvaluationOutcome: Sendable, Equatable {
    case success(
        response: LLMDecisionsResponse,
        model: LLMModelDescriptor,
        durationMilliseconds: Int
    )
    case failure(errorMessage: String)
}

/// Единый `Sendable`-сервис обращения к цепочке моделей `[DEC]` по протоколу `Decisions API` (`100% DRY` для `CognitiveDecisionNodeRunner`, `StatelessCommandSafetyClassifier` и `CognitiveLoopForemanEvaluator`).
nonisolated public struct DecisionsChainExecutor: Sendable {
    private enum Tokens {
        static let cancelledMessage = "Decisions API evaluation was cancelled."
        static let timeoutPrefix = "Decisions API evaluation "
        static let timeoutSuffix = " ms."
        static let fallbackImageEstimatedTokens = 256
    }

    private struct EvaluationTimeoutError: Error, LocalizedError, Sendable {
        let milliseconds: Int

        var errorDescription: String? {
            "\(Tokens.timeoutPrefix)\(DecisionsAPITokens.timeoutErrorMarker) \(milliseconds)\(Tokens.timeoutSuffix)"
        }
    }

    private let keychainStore: any LLMKeychainStoring
    private let decisionsClient: any LLMDecisionsClientProtocol
    public let rateLimitCoordinator: LLMRateLimitThrottleCoordinator
    public let rateLimitMode: AgentAPIRateLimitMode
    private let sleepProvider: @Sendable (Duration) async throws -> Void

    public init(
        keychainStore: any LLMKeychainStoring,
        decisionsClient: any LLMDecisionsClientProtocol = URLSessionLLMDecisionsClient(),
        rateLimitCoordinator: LLMRateLimitThrottleCoordinator = LLMRateLimitThrottleCoordinator(),
        rateLimitMode: AgentAPIRateLimitMode = .unlimited,
        sleepProvider: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.keychainStore = keychainStore
        self.decisionsClient = decisionsClient
        self.rateLimitCoordinator = rateLimitCoordinator
        self.rateLimitMode = rateLimitMode
        self.sleepProvider = sleepProvider
    }

    /// Удобная перегрузка для оценки текстового входного состояния (`inputBlocks = [.text(inputText)]`).
    public func evaluateWithFallback(
        sessionID: UUID = UUID(),
        actorTag: AgentActorTag = .mainAgent,
        moduleKind: AgentModelModuleKind = .decision,
        chain: [LLMModelDescriptor],
        inputText: String,
        questions: [String: LLMDecisionQuestionPayload],
        timeoutMilliseconds: Int? = nil,
        onLogEmitted: (@Sendable (AgentRuntimeLogRecord) async -> Void)? = nil,
        onStepTelemetryEmitted: (@Sendable (CognitiveStepTelemetryReport) async -> Void)? = nil
    ) async -> DecisionsChainEvaluationOutcome {
        await evaluateWithFallback(
            sessionID: sessionID,
            actorTag: actorTag,
            moduleKind: moduleKind,
            chain: chain,
            inputBlocks: [.text(inputText)],
            questions: questions,
            timeoutMilliseconds: timeoutMilliseconds,
            onLogEmitted: onLogEmitted,
            onStepTelemetryEmitted: onStepTelemetryEmitted
        )
    }

    /// Выполняет оценку `questions` на цепочке моделей `chain` с поддержкой `LLMRateLimitThrottleCoordinator`, автоматического failover, таймаута и отчёта `CognitiveStepTelemetryReport` (`outputTokens == 0`).
    public func evaluateWithFallback(
        sessionID: UUID = UUID(),
        actorTag: AgentActorTag = .mainAgent,
        moduleKind: AgentModelModuleKind = .decision,
        chain: [LLMModelDescriptor],
        inputBlocks: [LLMDecisionInputBlock],
        questions: [String: LLMDecisionQuestionPayload],
        timeoutMilliseconds: Int? = nil,
        onLogEmitted: (@Sendable (AgentRuntimeLogRecord) async -> Void)? = nil,
        onStepTelemetryEmitted: (@Sendable (CognitiveStepTelemetryReport) async -> Void)? = nil
    ) async -> DecisionsChainEvaluationOutcome {
        let _ = sessionID
        if Task.isCancelled {
            return .failure(errorMessage: Tokens.cancelledMessage)
        }

        guard !chain.isEmpty else {
            let noModelMessage = await MainActor.run { AppStrings.runtimeLLMNoModelConfigured }
            return .failure(errorMessage: noModelMessage)
        }

        do {
            try DecisionsWireCodec.validateQuestions(questions)
        } catch {
            let validationReason = error.errorDescription ?? String(describing: error)
            if let onLogEmitted {
                await onLogEmitted(AgentRuntimeLogRecord(level: .error, actorTag: actorTag, message: validationReason))
            }
            return .failure(errorMessage: validationReason)
        }

        let estimatedInputTokens = Self.estimateInputTokens(inputBlocks: inputBlocks, questions: questions)
        let (prioritizedChain, rotatedFromThrottledModel) = rateLimitCoordinator.prioritizeChainForRateLimit(
            chain,
            estimatedInputTokens: estimatedInputTokens,
            mode: rateLimitMode
        )

        if let rotatedFromThrottledModel, let readyPrimary = prioritizedChain.first {
            await Self.emitLogIfNeeded(level: .info, actorTag: actorTag, onLogEmitted: onLogEmitted) {
                AppStrings.runtimeLLMRateLimitChainRotated(
                    throttledModel: rotatedFromThrottledModel.title,
                    readyModel: readyPrimary.title
                )
            }
        }

        for (index, model) in prioritizedChain.enumerated() {
            var cooldownRetryAttempt = 0
            while true {
                if Task.isCancelled {
                    return .failure(errorMessage: Tokens.cancelledMessage)
                }

                let pacingWait = rateLimitCoordinator.acquireSlotAndReserve(
                    for: model,
                    estimatedInputTokens: estimatedInputTokens,
                    mode: rateLimitMode
                )
                if pacingWait > .zero {
                    let waitSeconds = max(1, Int(pacingWait.components.seconds))
                    if waitSeconds >= LLMRateLimitTokens.minPacingWaitSecondsForLog {
                        await Self.emitLogIfNeeded(level: .info, actorTag: actorTag, onLogEmitted: onLogEmitted) {
                            AppStrings.runtimeLLMRateLimitPacingWait(modelTitle: model.title, seconds: waitSeconds)
                        }
                    }
                    do {
                        try await sleepProvider(pacingWait)
                    } catch {
                        if Task.isCancelled || CognitiveNodeChainExecutor.isCancellationError(error) {
                            return .failure(errorMessage: Tokens.cancelledMessage)
                        }
                    }
                }

                await Self.emitLogIfNeeded(level: .info, actorTag: actorTag, onLogEmitted: onLogEmitted) {
                    AppStrings.runtimeLLMRequestStarted(
                        modelTitle: model.title,
                        provider: model.provider,
                        modelID: model.modelIdentifier
                    )
                }

                let stepClock = ContinuousClock()
                let stepStartTime = stepClock.now

                do {
                    guard let rawKey = try keychainStore.loadAPIKey(forModelID: model.id),
                          let apiKey = rawKey.trimmedNonEmpty else {
                        throw LLMRuntimeError.missingAPIKey(modelTitle: model.title)
                    }

                    let request = LLMDecisionsRequest(
                        model: model,
                        apiKey: apiKey,
                        inputBlocks: inputBlocks,
                        questions: questions
                    )

                    let rawResponse = try await performEvaluation(
                        request: request,
                        timeoutMilliseconds: timeoutMilliseconds
                    )
                    let durationMs = CognitiveNodeChainExecutor.elapsedMilliseconds(from: stepStartTime, using: stepClock)

                    let resolvedInputTokens = rawResponse.usage.inputTokens > 0
                        ? rawResponse.usage.inputTokens
                        : estimatedInputTokens
                    let resolvedUsage = LLMTokenUsage(
                        inputTokens: resolvedInputTokens,
                        outputTokens: 0,
                        cacheReadInputTokens: rawResponse.usage.cacheReadInputTokens,
                        cacheCreationInputTokens: rawResponse.usage.cacheCreationInputTokens,
                        reasoningOutputTokens: 0
                    )
                    let normalizedResponse = LLMDecisionsResponse(
                        answers: rawResponse.answers,
                        usage: resolvedUsage
                    )

                    rateLimitCoordinator.recordCompletedUsage(
                        for: model,
                        actualTotalTokens: resolvedUsage.totalTokens
                    )

                    await onStepTelemetryEmitted?(
                        Self.makeTelemetryReport(
                            actorTag: actorTag,
                            moduleKind: moduleKind,
                            model: model,
                            usage: resolvedUsage,
                            durationMilliseconds: durationMs,
                            finishStatus: .completed,
                            didFallback: index > 0
                        )
                    )

                    let telemetrySummary = AgentTelemetryTokens.formatStepLogSummary(usage: resolvedUsage)
                    await Self.emitLogIfNeeded(level: .success, actorTag: actorTag, onLogEmitted: onLogEmitted) {
                        AppStrings.runtimeLLMRequestSucceeded(modelTitle: model.title) + telemetrySummary
                    }

                    return .success(
                        response: normalizedResponse,
                        model: model,
                        durationMilliseconds: durationMs
                    )
                } catch {
                    let isCancelled = Task.isCancelled || CognitiveNodeChainExecutor.isCancellationError(error)
                    let reason = (error as? LocalizedError)?.errorDescription ?? String(describing: error)
                    let isRateLimitError: Bool = if case .rateLimitedOrQuotaExhausted = error as? LLMRuntimeError {
                        true
                    } else {
                        false
                    }
                    let canFallback = !isCancelled && ((error as? LLMRuntimeError)?.shouldTriggerFallback ?? true)
                    let hasNextModelInChain = (index + 1 < prioritizedChain.count)

                    if isRateLimitError, rateLimitMode.isRateLimited {
                        let cooldownWait = rateLimitCoordinator.recordRateLimitHit(
                            for: model,
                            retryAttempt: cooldownRetryAttempt,
                            mode: rateLimitMode
                        )
                        if !hasNextModelInChain,
                           cooldownRetryAttempt < LLMRateLimitTokens.maxCooldownRetriesPerStep,
                           !Task.isCancelled {
                            cooldownRetryAttempt += 1
                            let currentAttempt = cooldownRetryAttempt
                            let waitSecs = max(1, Int(cooldownWait.components.seconds))
                            await Self.emitLogIfNeeded(level: .warning, actorTag: actorTag, onLogEmitted: onLogEmitted) {
                                AppStrings.runtimeLLMRateLimitCooldownRetry(
                                    modelTitle: model.title,
                                    waitSeconds: waitSecs,
                                    attempt: currentAttempt,
                                    maxAttempts: LLMRateLimitTokens.maxCooldownRetriesPerStep
                                )
                            }
                            try? await sleepProvider(cooldownWait)
                            rateLimitCoordinator.clearCooldownAfterRetryWait(for: model)
                            if !Task.isCancelled {
                                continue
                            }
                        }
                    }

                    if canFallback, hasNextModelInChain {
                        let nextModel = prioritizedChain[index + 1]
                        await Self.emitLogIfNeeded(level: .warning, actorTag: actorTag, onLogEmitted: onLogEmitted) {
                            AppStrings.runtimeLLMFallbackTriggered(
                                failedModel: model.title,
                                nextModel: nextModel.title,
                                reason: reason
                            )
                        }
                        break
                    } else {
                        let durationMs = CognitiveNodeChainExecutor.elapsedMilliseconds(from: stepStartTime, using: stepClock)
                        let fallbackUsage = LLMTokenUsage(
                            inputTokens: estimatedInputTokens,
                            outputTokens: 0
                        )
                        await onStepTelemetryEmitted?(
                            Self.makeTelemetryReport(
                                actorTag: actorTag,
                                moduleKind: moduleKind,
                                model: model,
                                usage: fallbackUsage,
                                durationMilliseconds: durationMs,
                                finishStatus: isCancelled ? .cancelled : .failed,
                                didFallback: index > 0
                            )
                        )
                        let failedMessage = await MainActor.run {
                            AppStrings.runtimeLLMRequestFailed(modelTitle: model.title, reason: reason)
                        }
                        if let onLogEmitted {
                            await onLogEmitted(AgentRuntimeLogRecord(level: .error, actorTag: actorTag, message: failedMessage))
                        }
                        return .failure(errorMessage: failedMessage)
                    }
                }
            }
        }

        let noModelMessage = await MainActor.run { AppStrings.runtimeLLMNoModelConfigured }
        return .failure(errorMessage: noModelMessage)
    }

    // MARK: - Внутренние помощники таймаута, оценки токенов и телеметрии

    private func performEvaluation(
        request: LLMDecisionsRequest,
        timeoutMilliseconds: Int?
    ) async throws -> LLMDecisionsResponse {
        guard let timeoutMilliseconds, timeoutMilliseconds > 0 else {
            return try await decisionsClient.evaluateDecisions(request: request)
        }

        let client = decisionsClient
        return try await withThrowingTaskGroup(of: LLMDecisionsResponse.self) { group in
            group.addTask {
                try Task.checkCancellation()
                return try await client.evaluateDecisions(request: request)
            }
            group.addTask {
                try await Task.sleep(for: .milliseconds(timeoutMilliseconds))
                try Task.checkCancellation()
                throw EvaluationTimeoutError(milliseconds: timeoutMilliseconds)
            }

            guard let winner = try await group.next() else {
                throw CancellationError()
            }
            group.cancelAll()
            return winner
        }
    }

    /// Оценивает суммарный входной объём токенов запроса `Decisions API` по входным блокам и вопросам (`outputTokens == 0`).
    public static func estimateInputTokens(
        inputBlocks: [LLMDecisionInputBlock],
        questions: [String: LLMDecisionQuestionPayload]
    ) -> Int {
        let blocksTokens = inputBlocks.reduce(0) { sum, block in
            switch block {
            case let .text(content):
                return sum + HarnessRuleParser.estimateTokens(for: content)
            case .image:
                return sum + Tokens.fallbackImageEstimatedTokens
            }
        }

        let questionsTokens = questions.reduce(0) { sum, entry in
            let (key, payload) = entry
            var subtotal = HarnessRuleParser.estimateTokens(for: key + payload.instructions)
            switch payload {
            case let .noul(_, trueDescription, falseDescription):
                if let trueDescription {
                    subtotal += HarnessRuleParser.estimateTokens(for: trueDescription)
                }
                if let falseDescription {
                    subtotal += HarnessRuleParser.estimateTokens(for: falseDescription)
                }
            case let .choice(_, criteria):
                for (optKey, optDesc) in criteria {
                    subtotal += HarnessRuleParser.estimateTokens(for: optKey + optDesc)
                }
            case let .score(_, criteria):
                for level in criteria {
                    subtotal += HarnessRuleParser.estimateTokens(for: level)
                }
            }
            return sum + subtotal
        }

        return max(1, blocksTokens + questionsTokens)
    }

    private static func makeTelemetryReport(
        actorTag: AgentActorTag,
        moduleKind: AgentModelModuleKind,
        model: LLMModelDescriptor,
        usage: LLMTokenUsage,
        durationMilliseconds: Int,
        finishStatus: AgentTelemetryStepFinishStatus,
        didFallback: Bool
    ) -> CognitiveStepTelemetryReport {
        let cacheAnalytics = AgentStepCacheAnalytics(
            windowState: usage.cacheReadInputTokens > 0 ? .hot : .coldExpired,
            cacheBustReason: didFallback ? .modelFallback : .none
        )
        return CognitiveStepTelemetryReport(
            actorTag: actorTag,
            moduleKind: moduleKind,
            providerKind: model.provider,
            modelID: model.modelIdentifier,
            modelDisplayName: model.title,
            usage: usage,
            systemPromptTokens: 0,
            declaredToolCount: 0,
            toolCallsEmittedCount: 0,
            ttftMilliseconds: durationMilliseconds,
            durationMilliseconds: durationMilliseconds,
            finishStatus: finishStatus,
            cacheAnalytics: cacheAnalytics
        )
    }

    private static func emitLogIfNeeded(
        level: AgentLogLevel,
        actorTag: AgentActorTag,
        onLogEmitted: (@Sendable (AgentRuntimeLogRecord) async -> Void)?,
        messageBuilder: @MainActor @Sendable () -> String
    ) async {
        guard let onLogEmitted else { return }
        let message = await MainActor.run(body: messageBuilder)
        await onLogEmitted(AgentRuntimeLogRecord(level: level, actorTag: actorTag, message: message))
    }
}
