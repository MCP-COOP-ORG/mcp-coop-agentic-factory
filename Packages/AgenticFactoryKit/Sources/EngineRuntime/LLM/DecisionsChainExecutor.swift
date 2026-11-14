// ABOUTME: EngineRuntime/LLM/DecisionsChainExecutor.swift
// ROLE: Исполнитель негенеративных запросов Decisions API с делегированием ротации/квот/фолбэка в LLMModelFailoverChainRunner.
// BOUNDARIES: Запрещены дублирование стейт-машины ретраев, MainActor, AppStrings и ненулевые выходные токены.
// CONTEXT: .context/entities/modules/mod-core-runtime.md; spec/phase-2-headless-engine-sdd.md (Section 3.1 #6 & Slice 2.5)

package import Domain
package import Foundation

/// Результат выполнения негенеративной оценки вопросов по цепочке моделей `Decisions API`.
package enum DecisionsChainEvaluationOutcome: Sendable, Equatable {
    case success(
        response: LLMDecisionsResponse,
        model: LLMModelDescriptor,
        durationMilliseconds: Int
    )
    case failure(errorMessage: String)
}

/// Единый `Sendable`-сервис обращения к цепочке моделей `[DEC]` по протоколу `Decisions API` поверх `LLMModelFailoverChainRunner`.
package struct DecisionsChainExecutor: Sendable {
    package static let timeoutErrorMarker = DecisionsWireTokens.timeoutErrorMarker

    private enum Tokens {
        static let cancelledMessage = "Decisions API evaluation was cancelled."
        static let timeoutPrefix = "Decisions API evaluation "
        static let timeoutSuffix = " ms."
        static let fallbackImageEstimatedTokens = 256
    }

    private struct EvaluationTimeoutError: Error, LocalizedError, Sendable {
        let milliseconds: Int

        var errorDescription: String? {
            "\(Tokens.timeoutPrefix)\(DecisionsWireTokens.timeoutErrorMarker) \(milliseconds)\(Tokens.timeoutSuffix)"
        }
    }

    private let keychainStore: any LLMKeychainStoring
    private let decisionsClient: any LLMDecisionsClientProtocol
    package let failoverRunner: LLMModelFailoverChainRunner
    private let timeoutSleepProvider: @Sendable (Duration) async throws -> Void

    package var rateLimitCoordinator: LLMRateLimitThrottleCoordinator {
        failoverRunner.rateLimitCoordinator
    }

    package var rateLimitMode: AgentAPIRateLimitMode {
        failoverRunner.rateLimitMode
    }

    package init(
        keychainStore: any LLMKeychainStoring,
        decisionsClient: any LLMDecisionsClientProtocol = URLSessionLLMDecisionsClient(),
        rateLimitCoordinator: LLMRateLimitThrottleCoordinator = LLMRateLimitThrottleCoordinator(),
        rateLimitMode: AgentAPIRateLimitMode = .unlimited,
        sleepProvider: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        timeoutSleepProvider: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.keychainStore = keychainStore
        self.decisionsClient = decisionsClient
        self.failoverRunner = LLMModelFailoverChainRunner(
            rateLimitCoordinator: rateLimitCoordinator,
            rateLimitMode: rateLimitMode,
            sleepProvider: sleepProvider
        )
        self.timeoutSleepProvider = timeoutSleepProvider
    }

    /// Перегрузка для оценки текстового входного состояния (`inputBlocks = [.text(inputText)]`).
    package func evaluateWithFallback(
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

    /// Выполняет оценку `questions` на цепочке моделей `chain` через `LLMModelFailoverChainRunner` с инвариантом `outputTokens == 0`.
    package func evaluateWithFallback(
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
            return .failure(errorMessage: RuntimeDiagnosticCode.llmNoModelConfigured.defaultTechnicalMessage)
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
        let keychain = keychainStore

        let outcome = await failoverRunner.execute(
            actorTag: actorTag,
            chain: chain,
            estimatedInputTokens: estimatedInputTokens,
            cancelledMessage: Tokens.cancelledMessage,
            emitNoModelLog: false,
            onLogEmitted: onLogEmitted,
            onStepTelemetryEmitted: onStepTelemetryEmitted,
            makeTerminalFailureTelemetry: { failure in
                let fallbackUsage = LLMTokenUsage(inputTokens: estimatedInputTokens, outputTokens: 0)
                return Self.makeTelemetryReport(
                    actorTag: actorTag,
                    moduleKind: moduleKind,
                    model: failure.model,
                    usage: fallbackUsage,
                    durationMilliseconds: failure.durationMilliseconds,
                    finishStatus: failure.isCancelled ? .cancelled : .failed,
                    didFallback: failure.didFallback
                )
            },
            attemptOperation: { attempt in
                guard let rawKey = try keychain.loadAPIKey(forModelID: attempt.model.id),
                      let apiKey = rawKey.trimmedNonEmpty else {
                    throw LLMRuntimeError.missingAPIKey(modelTitle: attempt.model.title)
                }

                let request = LLMDecisionsRequest(
                    model: attempt.model,
                    apiKey: apiKey,
                    inputBlocks: inputBlocks,
                    questions: questions
                )

                let rawResponse = try await performEvaluation(
                    request: request,
                    timeoutMilliseconds: timeoutMilliseconds
                )
                let durationMs = attempt.elapsedMilliseconds()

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
                let report = Self.makeTelemetryReport(
                    actorTag: actorTag,
                    moduleKind: moduleKind,
                    model: attempt.model,
                    usage: resolvedUsage,
                    durationMilliseconds: durationMs,
                    finishStatus: .completed,
                    didFallback: attempt.didFallback
                )
                return LLMChainAttemptSuccess(
                    value: normalizedResponse,
                    usage: resolvedUsage,
                    telemetryReport: report
                )
            }
        )

        switch outcome {
        case let .success(response, model, durationMilliseconds, _):
            return .success(
                response: response,
                model: model,
                durationMilliseconds: durationMilliseconds
            )
        case let .failure(errorMessage, _):
            return .failure(errorMessage: errorMessage)
        }
    }

    /// Оценивает суммарный входной объём токенов запроса `Decisions API` по входным блокам и вопросам.
    package static func estimateInputTokens(
        inputBlocks: [LLMDecisionInputBlock],
        questions: [String: LLMDecisionQuestionPayload]
    ) -> Int {
        let blocksTokens = inputBlocks.reduce(0) { sum, block in
            switch block {
            case let .text(content):
                return sum + HarnessTokens.estimateTokens(for: content)
            case .image:
                return sum + Tokens.fallbackImageEstimatedTokens
            }
        }

        let questionsTokens = questions.reduce(0) { sum, entry in
            let (key, payload) = entry
            var subtotal = HarnessTokens.estimateTokens(for: key + payload.instructions)
            switch payload {
            case let .noul(_, trueDescription, falseDescription):
                if let trueDescription {
                    subtotal += HarnessTokens.estimateTokens(for: trueDescription)
                }
                if let falseDescription {
                    subtotal += HarnessTokens.estimateTokens(for: falseDescription)
                }
            case let .choice(_, criteria):
                for (optKey, optDesc) in criteria {
                    subtotal += HarnessTokens.estimateTokens(for: optKey + optDesc)
                }
            case let .score(_, criteria):
                for level in criteria {
                    subtotal += HarnessTokens.estimateTokens(for: level)
                }
            }
            return sum + subtotal
        }

        return max(1, blocksTokens + questionsTokens)
    }

    private func performEvaluation(
        request: LLMDecisionsRequest,
        timeoutMilliseconds: Int?
    ) async throws -> LLMDecisionsResponse {
        guard let timeoutMilliseconds, timeoutMilliseconds > 0 else {
            return try await decisionsClient.evaluateDecisions(request: request)
        }

        let client = decisionsClient
        let timeoutSleeper = timeoutSleepProvider
        return try await withThrowingTaskGroup(of: LLMDecisionsResponse.self) { group in
            group.addTask {
                try Task.checkCancellation()
                return try await client.evaluateDecisions(request: request)
            }
            group.addTask {
                try await timeoutSleeper(.milliseconds(timeoutMilliseconds))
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
}
