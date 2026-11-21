// ABOUTME: EngineRuntime/LLM/LLMModelFailoverChainRunner.swift
// ROLE: Единый DRY-движок ротации цепочки моделей, пейсинга, 429-кулдауна, фолбэка и отчётов CognitiveStepTelemetryReport.
// BOUNDARIES: Запрещены MainActor, AppStrings, прямые вызовы провайдеров и привязка к конкретному протоколу SSE/Decisions.
// CONTEXT: Модуль EngineRuntime (LLM) пакета AgenticFactoryKit.

package import Domain
import Foundation

/// Атомарный отчёт телеметрии одного завершённого обращения к LLM (общий контракт между `DecisionsChainExecutor` и
/// `CognitiveNodeChainExecutor`).
package struct CognitiveStepTelemetryReport: Sendable, Equatable {
    package let actorTag: AgentActorTag
    package let moduleKind: AgentModelModuleKind
    package let providerKind: String
    package let modelID: String
    package let modelDisplayName: String
    package let usage: LLMTokenUsage
    package let systemPromptTokens: Int
    package let declaredToolCount: Int
    package let toolCallsEmittedCount: Int
    package let ttftMilliseconds: Int
    package let durationMilliseconds: Int
    package let finishStatus: AgentTelemetryStepFinishStatus
    package let cacheAnalytics: AgentStepCacheAnalytics
    package let toolExecutionDurationMilliseconds: Int?
    package let toolFailuresCount: Int?
    package let wasFailoverAttempt: Bool?

    package init(
        actorTag: AgentActorTag,
        moduleKind: AgentModelModuleKind,
        providerKind: String,
        modelID: String,
        modelDisplayName: String,
        usage: LLMTokenUsage,
        systemPromptTokens: Int,
        declaredToolCount: Int,
        toolCallsEmittedCount: Int,
        ttftMilliseconds: Int,
        durationMilliseconds: Int,
        finishStatus: AgentTelemetryStepFinishStatus,
        cacheAnalytics: AgentStepCacheAnalytics = .zero,
        toolExecutionDurationMilliseconds: Int? = nil,
        toolFailuresCount: Int? = nil,
        wasFailoverAttempt: Bool? = nil
    ) {
        let clamp: (Int) -> Int = { max(0, $0) }
        self.actorTag = actorTag
        self.moduleKind = moduleKind
        self.providerKind = providerKind
        self.modelID = modelID
        self.modelDisplayName = modelDisplayName
        self.usage = usage
        self.systemPromptTokens = clamp(systemPromptTokens)
        self.declaredToolCount = clamp(declaredToolCount)
        self.toolCallsEmittedCount = clamp(toolCallsEmittedCount)
        self.ttftMilliseconds = clamp(ttftMilliseconds)
        self.durationMilliseconds = clamp(durationMilliseconds)
        self.finishStatus = finishStatus
        self.cacheAnalytics = cacheAnalytics
        self.toolExecutionDurationMilliseconds = toolExecutionDurationMilliseconds.map(clamp)
        self.toolFailuresCount = toolFailuresCount.map(clamp)
        self.wasFailoverAttempt = wasFailoverAttempt
    }
}

/// Контекст одной попытки обращения к конкретной модели внутри `LLMModelFailoverChainRunner`.
package struct LLMChainAttemptContext: Sendable {
    package let model: LLMModelDescriptor
    package let modelIndex: Int
    package let didFallback: Bool
    package let cooldownRetryAttempt: Int
    package let stepStartTime: ContinuousClock.Instant
    private let clock: ContinuousClock

    package init(
        model: LLMModelDescriptor,
        modelIndex: Int,
        cooldownRetryAttempt: Int,
        stepStartTime: ContinuousClock.Instant,
        clock: ContinuousClock = ContinuousClock()
    ) {
        self.model = model
        self.modelIndex = modelIndex
        self.didFallback = modelIndex > 0
        self.cooldownRetryAttempt = cooldownRetryAttempt
        self.stepStartTime = stepStartTime
        self.clock = clock
    }

    package func elapsedMilliseconds() -> Int {
        LLMModelFailoverChainRunner.elapsedMilliseconds(from: stepStartTime, using: clock)
    }
}

/// Успешный результат одной попытки обращения к модели внутри `LLMModelFailoverChainRunner`.
package struct LLMChainAttemptSuccess<Value: Sendable>: Sendable {
    package let value: Value
    package let usage: LLMTokenUsage
    package let telemetryReport: CognitiveStepTelemetryReport?

    package init(
        value: Value,
        usage: LLMTokenUsage,
        telemetryReport: CognitiveStepTelemetryReport? = nil
    ) {
        self.value = value
        self.usage = usage
        self.telemetryReport = telemetryReport
    }
}

/// Контекст ошибки попытки обращения к модели (для частичного сброса стрима или финальной телеметрии).
package struct LLMChainFailureContext: Sendable {
    package let model: LLMModelDescriptor
    package let modelIndex: Int
    package let didFallback: Bool
    package let durationMilliseconds: Int
    package let reason: String
    package let isCancelled: Bool
    package let willRetryOrFallback: Bool

    package init(
        model: LLMModelDescriptor,
        modelIndex: Int,
        durationMilliseconds: Int,
        reason: String,
        isCancelled: Bool,
        willRetryOrFallback: Bool
    ) {
        self.model = model
        self.modelIndex = modelIndex
        self.didFallback = modelIndex > 0
        self.durationMilliseconds = max(0, durationMilliseconds)
        self.reason = reason
        self.isCancelled = isCancelled
        self.willRetryOrFallback = willRetryOrFallback
    }
}

/// Обобщённый итог прохождения цепочки моделей `LLMModelFailoverChainRunner`.
package enum LLMChainExecutionOutcome<Value: Sendable>: Sendable {
    case success(
        value: Value,
        model: LLMModelDescriptor,
        durationMilliseconds: Int,
        didFallback: Bool
    )
    case failure(
        errorMessage: String,
        isCancelled: Bool
    )
}

/// Переиспользуемый `Sendable`-движок исполнения запроса по цепочке моделей с умной ротацией квот, межзапросным
/// пейсингом, ступенчатым 429-кулдауном и фолбэком.
package struct LLMModelFailoverChainRunner: Sendable {
    private enum Tokens {
        static let millisecondsPerSecond: Int64 = 1000
        static let attosecondsPerMillisecond: Int64 = 1_000_000_000_000_000
        static let minDisplayedWaitSeconds = 1
        static let defaultCancelledMessage = "LLM request was cancelled."
    }

    package let rateLimitCoordinator: LLMRateLimitThrottleCoordinator
    package let rateLimitMode: AgentAPIRateLimitMode
    package let sleepProvider: @Sendable (Duration) async throws -> Void

    package init(
        rateLimitCoordinator: LLMRateLimitThrottleCoordinator = LLMRateLimitThrottleCoordinator(),
        rateLimitMode: AgentAPIRateLimitMode = .unlimited,
        sleepProvider: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.rateLimitCoordinator = rateLimitCoordinator
        self.rateLimitMode = rateLimitMode
        self.sleepProvider = sleepProvider
    }

    /// Выполняет операцию по приоритезированной цепочке `chain` с эмиссией типизированных логов
    /// `RuntimeDiagnosticCode`.
    package func execute<Value: Sendable>(
        actorTag: AgentActorTag,
        chain: [LLMModelDescriptor],
        estimatedInputTokens: Int,
        cancelledMessage: String? = nil,
        emitNoModelLog: Bool = false,
        onLogEmitted: (@Sendable (AgentRuntimeLogRecord) async -> Void)? = nil,
        onStepTelemetryEmitted: (@Sendable (CognitiveStepTelemetryReport) async -> Void)? = nil,
        onAttemptFailed: (@Sendable (LLMChainFailureContext) async -> Void)? = nil,
        makeTerminalFailureTelemetry: (@Sendable (LLMChainFailureContext) -> CognitiveStepTelemetryReport?)? = nil,
        attemptOperation: @Sendable (LLMChainAttemptContext) async throws -> LLMChainAttemptSuccess<Value>
    ) async -> LLMChainExecutionOutcome<Value> {
        let resolvedCancelledMessage = cancelledMessage ?? Tokens.defaultCancelledMessage
        if Task.isCancelled {
            return .failure(errorMessage: resolvedCancelledMessage, isCancelled: true)
        }

        guard !chain.isEmpty else {
            let noModelMessage = RuntimeDiagnosticCode.llmNoModelConfigured.defaultTechnicalMessage
            if emitNoModelLog {
                await Self.emitLog(
                    level: .error,
                    actorTag: actorTag,
                    code: .llmNoModelConfigured,
                    onLogEmitted: onLogEmitted
                )
            }
            return .failure(errorMessage: noModelMessage, isCancelled: false)
        }

        let (prioritizedChain, rotatedFromThrottledModel) = rateLimitCoordinator.prioritizeChainForRateLimit(
            chain,
            estimatedInputTokens: estimatedInputTokens,
            mode: rateLimitMode
        )

        if let rotatedFromThrottledModel, let readyPrimary = prioritizedChain.first {
            await Self.emitLog(
                level: .info,
                actorTag: actorTag,
                code: .llmRateLimitChainRotated(
                    throttledModel: rotatedFromThrottledModel.title,
                    readyModel: readyPrimary.title
                ),
                onLogEmitted: onLogEmitted
            )
        }

        let stepClock = ContinuousClock()

        for (index, model) in prioritizedChain.enumerated() {
            var cooldownRetryAttempt = 0

            while true {
                if Task.isCancelled {
                    return .failure(errorMessage: resolvedCancelledMessage, isCancelled: true)
                }

                let pacingWait = rateLimitCoordinator.acquireSlotAndReserve(
                    for: model,
                    estimatedInputTokens: estimatedInputTokens,
                    mode: rateLimitMode
                )
                if pacingWait > .zero {
                    let waitSeconds = max(Tokens.minDisplayedWaitSeconds, Int(pacingWait.components.seconds))
                    if waitSeconds >= LLMRateLimitTokens.minPacingWaitSecondsForLog {
                        await Self.emitLog(
                            level: .info,
                            actorTag: actorTag,
                            code: .llmRateLimitPacingWait(modelTitle: model.title, seconds: waitSeconds),
                            onLogEmitted: onLogEmitted
                        )
                    }
                    do {
                        try await sleepProvider(pacingWait)
                    } catch {
                        if Task.isCancelled || Self.isCancellationError(error) {
                            return .failure(errorMessage: resolvedCancelledMessage, isCancelled: true)
                        }
                    }
                }

                let stepStartTime = stepClock.now
                let attemptContext = LLMChainAttemptContext(
                    model: model,
                    modelIndex: index,
                    cooldownRetryAttempt: cooldownRetryAttempt,
                    stepStartTime: stepStartTime,
                    clock: stepClock
                )

                do {
                    let success = try await attemptOperation(attemptContext)
                    let durationMs = Self.elapsedMilliseconds(from: stepStartTime, using: stepClock)

                    rateLimitCoordinator.recordCompletedUsage(
                        for: model,
                        actualTotalTokens: success.usage.totalTokens
                    )

                    if let report = success.telemetryReport {
                        await onStepTelemetryEmitted?(report)
                    }

                    return .success(
                        value: success.value,
                        model: model,
                        durationMilliseconds: durationMs,
                        didFallback: index > 0
                    )
                } catch {
                    let durationMs = Self.elapsedMilliseconds(from: stepStartTime, using: stepClock)
                    let isCancelled = Task.isCancelled || Self.isCancellationError(error)
                    let reason = Self.describeError(error)
                    let isRateLimitError = if case .rateLimitedOrQuotaExhausted = error as? LLMRuntimeError {
                        true
                    } else {
                        false
                    }
                    let canFallback = !isCancelled && ((error as? LLMRuntimeError)?.shouldTriggerFallback ?? true)
                    let hasNextModelInChain = (index + 1 < prioritizedChain.count)
                    let canRetrySameModelOnCooldown = isRateLimitError
                        && rateLimitMode.isRateLimited
                        && !hasNextModelInChain
                        && cooldownRetryAttempt < LLMRateLimitTokens.maxCooldownRetriesPerStep
                        && !isCancelled
                    let willFallbackToNext = !canRetrySameModelOnCooldown && canFallback && hasNextModelInChain

                    let failureContext = LLMChainFailureContext(
                        model: model,
                        modelIndex: index,
                        durationMilliseconds: durationMs,
                        reason: reason,
                        isCancelled: isCancelled,
                        willRetryOrFallback: canRetrySameModelOnCooldown || willFallbackToNext
                    )
                    await onAttemptFailed?(failureContext)

                    if isRateLimitError, rateLimitMode.isRateLimited {
                        let cooldownWait = rateLimitCoordinator.recordRateLimitHit(
                            for: model,
                            retryAttempt: cooldownRetryAttempt,
                            mode: rateLimitMode
                        )
                        if canRetrySameModelOnCooldown {
                            cooldownRetryAttempt += 1
                            let waitSecs = max(Tokens.minDisplayedWaitSeconds, Int(cooldownWait.components.seconds))
                            await Self.emitLog(
                                level: .info,
                                actorTag: actorTag,
                                code: .llmRateLimitCooldownRetry(
                                    modelTitle: model.title,
                                    waitSeconds: waitSecs,
                                    attempt: cooldownRetryAttempt,
                                    maxAttempts: LLMRateLimitTokens.maxCooldownRetriesPerStep
                                ),
                                category: .llmResilience,
                                onLogEmitted: onLogEmitted
                            )
                            do {
                                try await sleepProvider(cooldownWait)
                            } catch {
                                if Task.isCancelled || Self.isCancellationError(error) {
                                    return .failure(errorMessage: resolvedCancelledMessage, isCancelled: true)
                                }
                            }
                            rateLimitCoordinator.clearCooldownAfterRetryWait(for: model)
                            if !Task.isCancelled {
                                continue
                            }
                        }
                    }

                    if willFallbackToNext {
                        let nextModel = prioritizedChain[index + 1]
                        await Self.emitLog(
                            level: .info,
                            actorTag: actorTag,
                            code: .llmFallbackTriggered(
                                failedModel: model.title,
                                nextModel: nextModel.title,
                                reason: reason
                            ),
                            category: .llmResilience,
                            details: reason,
                            onLogEmitted: onLogEmitted
                        )
                        break
                    }

                    if let terminalReport = makeTerminalFailureTelemetry?(failureContext) {
                        await onStepTelemetryEmitted?(terminalReport)
                    }

                    let failedCode = RuntimeDiagnosticCode.llmRequestFailed(modelTitle: model.title, reason: reason)
                    await Self.emitLog(
                        level: .error,
                        actorTag: actorTag,
                        code: failedCode,
                        category: .agentError,
                        details: reason,
                        onLogEmitted: onLogEmitted
                    )
                    return .failure(
                        errorMessage: failedCode.defaultTechnicalMessage,
                        isCancelled: isCancelled
                    )
                }
            }
        }

        return .failure(
            errorMessage: RuntimeDiagnosticCode.llmNoModelConfigured.defaultTechnicalMessage,
            isCancelled: false
        )
    }

    /// Проверяет, вызвана ли ошибка отменой Swift Concurrency `Task` или `URLSession`.
    package static func isCancellationError(_ error: any Error) -> Bool {
        if error is CancellationError {
            return true
        }
        if let urlError = error as? URLError, urlError.code == .cancelled {
            return true
        }
        let nsError = error as NSError
        return nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled
    }

    /// Вычисляет прошедшее время в миллисекундах по монотонным часам `ContinuousClock`.
    package static func elapsedMilliseconds(
        from start: ContinuousClock.Instant,
        using clock: ContinuousClock = ContinuousClock()
    ) -> Int {
        let elapsed = clock.now - start
        let ms = elapsed.components.seconds * Tokens.millisecondsPerSecond
            + elapsed.components.attoseconds / Tokens.attosecondsPerMillisecond
        return max(0, Int(ms))
    }

    /// Формирует человекочитаемое техническое описание произвольной ошибки без локализации через UI.
    package static func describeError(_ error: any Error) -> String {
        if let localized = (error as? any LocalizedError)?.errorDescription, !localized.isEmpty {
            return localized
        }
        return String(describing: error)
    }

    private static func emitLog(
        level: AgentLogLevel,
        actorTag: AgentActorTag,
        code: RuntimeDiagnosticCode,
        category: AgentLogCategory = .llmResilience,
        details: String? = nil,
        onLogEmitted: (@Sendable (AgentRuntimeLogRecord) async -> Void)?
    ) async {
        guard let onLogEmitted else { return }
        let activityLogger = AgentActivityLogger()
        let record: AgentRuntimeLogRecord = if level == .error {
            activityLogger.makeLLMFailureRecord(
                actorTag: actorTag,
                code: code,
                technicalDetails: details
            )
        } else {
            activityLogger.makeLLMResilienceRecord(
                actorTag: actorTag,
                code: code,
                details: details
            )
        }
        await onLogEmitted(record)
    }
}
