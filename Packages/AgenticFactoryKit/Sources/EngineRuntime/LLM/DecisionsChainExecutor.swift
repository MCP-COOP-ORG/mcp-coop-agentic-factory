// ABOUTME: EngineRuntime/LLM/DecisionsChainExecutor.swift
// ROLE: Исполнитель негенеративных запросов Decisions API с делегированием ротации/квот/фолбэка в LLMModelFailoverChainRunner.
// BOUNDARIES: Запрещены дублирование стейт-машины ретраев, MainActor, AppStrings и ненулевые выходные токены.
// CONTEXT: Модуль EngineRuntime (LLM) пакета AgenticFactoryKit.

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

/// Единый `Sendable`-сервис обращения к цепочке моделей `[DEC]` по протоколу `Decisions API` поверх
/// `LLMModelFailoverChainRunner`.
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

    // periphery:ignore
    package var rateLimitCoordinator: LLMRateLimitThrottleCoordinator {
        failoverRunner.rateLimitCoordinator
    }

    // periphery:ignore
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

    /// Выполняет оценку `questions` на цепочке моделей `chain` через `LLMModelFailoverChainRunner` с инвариантом
    /// `outputTokens == 0`.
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
        if let earlyFailure = await validateEvaluationPreconditions(
            chain: chain,
            questions: questions,
            actorTag: actorTag,
            onLogEmitted: onLogEmitted
        ) {
            return earlyFailure
        }

        let estimatedInputTokens = Self.estimateInputTokens(inputBlocks: inputBlocks, questions: questions)
        let context = EvaluationContext(
            actorTag: actorTag,
            moduleKind: moduleKind,
            inputBlocks: inputBlocks,
            questions: questions,
            timeoutMilliseconds: timeoutMilliseconds,
            estimatedInputTokens: estimatedInputTokens
        )

        let outcome = await failoverRunner.execute(
            actorTag: actorTag,
            chain: chain,
            estimatedInputTokens: estimatedInputTokens,
            cancelledMessage: Tokens.cancelledMessage,
            emitNoModelLog: false,
            onLogEmitted: onLogEmitted,
            onStepTelemetryEmitted: onStepTelemetryEmitted,
            makeTerminalFailureTelemetry: { failure in
                Self.makeTelemetryReport(
                    TelemetryInput(
                        actorTag: actorTag,
                        moduleKind: moduleKind,
                        model: failure.model,
                        usage: LLMTokenUsage(inputTokens: estimatedInputTokens, outputTokens: 0),
                        durationMilliseconds: failure.durationMilliseconds,
                        finishStatus: failure.isCancelled ? .cancelled : .failed,
                        didFallback: failure.didFallback
                    )
                )
            },
            attemptOperation: { attempt in
                try await self.executeAttempt(attempt: attempt, context: context)
            }
        )

        switch outcome {
        case let .success(response, model, durationMilliseconds, _):
            return .success(response: response, model: model, durationMilliseconds: durationMilliseconds)
        case let .failure(errorMessage, _):
            return .failure(errorMessage: errorMessage)
        }
    }

    private func validateEvaluationPreconditions(
        chain: [LLMModelDescriptor],
        questions: [String: LLMDecisionQuestionPayload],
        actorTag: AgentActorTag,
        onLogEmitted: (@Sendable (AgentRuntimeLogRecord) async -> Void)?
    ) async -> DecisionsChainEvaluationOutcome? {
        if Task.isCancelled {
            return .failure(errorMessage: Tokens.cancelledMessage)
        }
        guard !chain.isEmpty else {
            return .failure(errorMessage: RuntimeDiagnosticCode.llmNoModelConfigured.defaultTechnicalMessage)
        }
        do {
            try DecisionsWireCodec.validateQuestions(questions)
            return nil
        } catch {
            let validationReason = error.errorDescription ?? String(describing: error)
            if let onLogEmitted {
                await onLogEmitted(AgentRuntimeLogRecord(level: .error, actorTag: actorTag, message: validationReason))
            }
            return .failure(errorMessage: validationReason)
        }
    }

    private struct EvaluationContext: Sendable {
        let actorTag: AgentActorTag
        let moduleKind: AgentModelModuleKind
        let inputBlocks: [LLMDecisionInputBlock]
        let questions: [String: LLMDecisionQuestionPayload]
        let timeoutMilliseconds: Int?
        let estimatedInputTokens: Int
    }

    private struct TelemetryInput {
        let actorTag: AgentActorTag
        let moduleKind: AgentModelModuleKind
        let model: LLMModelDescriptor
        let usage: LLMTokenUsage
        let durationMilliseconds: Int
        let finishStatus: AgentTelemetryStepFinishStatus
        let didFallback: Bool
    }

    private func executeAttempt(
        attempt: LLMChainAttemptContext,
        context: EvaluationContext
    ) async throws -> LLMChainAttemptSuccess<LLMDecisionsResponse> {
        guard let rawKey = try keychainStore.loadAPIKey(forModelID: attempt.model.id),
              let apiKey = rawKey.trimmedNonEmpty else {
            throw LLMRuntimeError.missingAPIKey(modelTitle: attempt.model.title)
        }

        let request = LLMDecisionsRequest(
            model: attempt.model,
            apiKey: apiKey,
            inputBlocks: context.inputBlocks,
            questions: context.questions
        )

        let rawResponse = try await performEvaluation(
            request: request,
            timeoutMilliseconds: context.timeoutMilliseconds
        )
        let durationMs = attempt.elapsedMilliseconds()

        let resolvedInputTokens = rawResponse.usage.inputTokens > 0
            ? rawResponse.usage.inputTokens
            : context.estimatedInputTokens
        let resolvedUsage = LLMTokenUsage(
            inputTokens: resolvedInputTokens,
            outputTokens: 0,
            cacheReadInputTokens: rawResponse.usage.cacheReadInputTokens,
            cacheCreationInputTokens: rawResponse.usage.cacheCreationInputTokens,
            reasoningOutputTokens: 0
        )
        let normalizedResponse = LLMDecisionsResponse(answers: rawResponse.answers, usage: resolvedUsage)
        let report = Self.makeTelemetryReport(
            TelemetryInput(
                actorTag: context.actorTag,
                moduleKind: context.moduleKind,
                model: attempt.model,
                usage: resolvedUsage,
                durationMilliseconds: durationMs,
                finishStatus: .completed,
                didFallback: attempt.didFallback
            )
        )
        return LLMChainAttemptSuccess(value: normalizedResponse, usage: resolvedUsage, telemetryReport: report)
    }

    /// Оценивает суммарный входной объём токенов запроса `Decisions API` по входным блокам и вопросам.
    package static func estimateInputTokens(
        inputBlocks: [LLMDecisionInputBlock],
        questions: [String: LLMDecisionQuestionPayload]
    ) -> Int {
        let blocksTokens = inputBlocks.reduce(0) { sum, block in
            switch block {
            case let .text(content):
                sum + HarnessTokens.estimateTokens(for: content)
            case .image:
                sum + Tokens.fallbackImageEstimatedTokens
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

    private static func makeTelemetryReport(_ input: TelemetryInput) -> CognitiveStepTelemetryReport {
        let cacheAnalytics = AgentStepCacheAnalytics(
            windowState: input.usage.cacheReadInputTokens > 0 ? .hot : .coldExpired,
            cacheBustReason: input.didFallback ? .modelFallback : .none
        )
        return CognitiveStepTelemetryReport(
            actorTag: input.actorTag,
            moduleKind: input.moduleKind,
            providerKind: input.model.provider,
            modelID: input.model.modelIdentifier,
            modelDisplayName: input.model.title,
            usage: input.usage,
            systemPromptTokens: 0,
            declaredToolCount: 0,
            toolCallsEmittedCount: 0,
            ttftMilliseconds: input.durationMilliseconds,
            durationMilliseconds: input.durationMilliseconds,
            finishStatus: input.finishStatus,
            cacheAnalytics: cacheAnalytics
        )
    }
}
