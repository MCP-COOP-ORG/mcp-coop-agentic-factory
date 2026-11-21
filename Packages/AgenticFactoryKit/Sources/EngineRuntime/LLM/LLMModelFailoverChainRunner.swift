// ABOUTME: EngineRuntime/LLM/LLMModelFailoverChainRunner.swift
// ROLE: Единый DRY-движок ротации цепочки моделей, пейсинга, 429-кулдауна, фолбэка и отчётов CognitiveStepTelemetryReport.
// BOUNDARIES: Запрещены MainActor, AppStrings, прямые вызовы провайдеров и привязка к конкретному протоколу SSE/Decisions.
// CONTEXT: Модуль EngineRuntime (LLM) пакета AgenticFactoryKit.

package import Domain
import Foundation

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

    private enum FailureAction<Value: Sendable> {
        case retrySameModel
        case fallbackToNextModel
        case finish(LLMChainExecutionOutcome<Value>)
    }

    private struct ChainCallbacks: Sendable {
        let actorTag: AgentActorTag
        let cancelledMessage: String
        let onLogEmitted: (@Sendable (AgentRuntimeLogRecord) async -> Void)?
        let onStepTelemetryEmitted: (@Sendable (CognitiveStepTelemetryReport) async -> Void)?
        let onAttemptFailed: (@Sendable (LLMChainFailureContext) async -> Void)?
        let makeTerminalFailureTelemetry: (@Sendable (LLMChainFailureContext) -> CognitiveStepTelemetryReport?)?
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
            return await handleEmptyChain(
                actorTag: actorTag,
                emitNoModelLog: emitNoModelLog,
                onLogEmitted: onLogEmitted
            )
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

        let callbacks = ChainCallbacks(
            actorTag: actorTag,
            cancelledMessage: resolvedCancelledMessage,
            onLogEmitted: onLogEmitted,
            onStepTelemetryEmitted: onStepTelemetryEmitted,
            onAttemptFailed: onAttemptFailed,
            makeTerminalFailureTelemetry: makeTerminalFailureTelemetry
        )
        let stepClock = ContinuousClock()
        for (index, model) in prioritizedChain.enumerated() {
            if let outcome = await executeModelAttempts(
                model: model,
                index: index,
                prioritizedChain: prioritizedChain,
                estimatedInputTokens: estimatedInputTokens,
                stepClock: stepClock,
                callbacks: callbacks,
                attemptOperation: attemptOperation
            ) {
                return outcome
            }
        }
        return .failure(
            errorMessage: RuntimeDiagnosticCode.llmNoModelConfigured.defaultTechnicalMessage,
            isCancelled: false
        )
    }

    private func handleEmptyChain<Value: Sendable>(
        actorTag: AgentActorTag,
        emitNoModelLog: Bool,
        onLogEmitted: (@Sendable (AgentRuntimeLogRecord) async -> Void)?
    ) async -> LLMChainExecutionOutcome<Value> {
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

    // swiftlint:disable:next function_parameter_count
    private func executeModelAttempts<Value: Sendable>(
        model: LLMModelDescriptor,
        index: Int,
        prioritizedChain: [LLMModelDescriptor],
        estimatedInputTokens: Int,
        stepClock: ContinuousClock,
        callbacks: ChainCallbacks,
        attemptOperation: @Sendable (LLMChainAttemptContext) async throws -> LLMChainAttemptSuccess<Value>
    ) async -> LLMChainExecutionOutcome<Value>? {
        var cooldownRetryAttempt = 0
        while true {
            if Task.isCancelled {
                return .failure(errorMessage: callbacks.cancelledMessage, isCancelled: true)
            }
            if await waitForPacingSlot(
                model: model,
                estimatedInputTokens: estimatedInputTokens,
                callbacks: callbacks
            ) {
                return .failure(errorMessage: callbacks.cancelledMessage, isCancelled: true)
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
                rateLimitCoordinator.recordCompletedUsage(for: model, actualTotalTokens: success.usage.totalTokens)
                if let report = success.telemetryReport {
                    await callbacks.onStepTelemetryEmitted?(report)
                }
                return .success(
                    value: success.value,
                    model: model,
                    durationMilliseconds: durationMs,
                    didFallback: index > 0
                )
            } catch {
                let action: FailureAction<Value> = await handleAttemptError(
                    error: error,
                    model: model,
                    index: index,
                    prioritizedChain: prioritizedChain,
                    cooldownRetryAttempt: &cooldownRetryAttempt,
                    durationMs: Self.elapsedMilliseconds(from: stepStartTime, using: stepClock),
                    callbacks: callbacks
                )
                switch action {
                case .retrySameModel: continue
                case .fallbackToNextModel: return nil
                case let .finish(outcome): return outcome
                }
            }
        }
    }

    private func waitForPacingSlot(
        model: LLMModelDescriptor,
        estimatedInputTokens: Int,
        callbacks: ChainCallbacks
    ) async -> Bool {
        let pacingWait = rateLimitCoordinator.acquireSlotAndReserve(
            for: model,
            estimatedInputTokens: estimatedInputTokens,
            mode: rateLimitMode
        )
        guard pacingWait > .zero else { return false }
        let waitSeconds = max(Tokens.minDisplayedWaitSeconds, Int(pacingWait.components.seconds))
        if waitSeconds >= LLMRateLimitTokens.minPacingWaitSecondsForLog {
            await Self.emitLog(
                level: .info,
                actorTag: callbacks.actorTag,
                code: .llmRateLimitPacingWait(modelTitle: model.title, seconds: waitSeconds),
                onLogEmitted: callbacks.onLogEmitted
            )
        }
        do {
            try await sleepProvider(pacingWait)
        } catch {
            if Task.isCancelled || Self.isCancellationError(error) {
                return true
            }
        }
        return false
    }

    // swiftlint:disable:next function_parameter_count
    private func handleAttemptError<Value: Sendable>(
        error: any Error,
        model: LLMModelDescriptor,
        index: Int,
        prioritizedChain: [LLMModelDescriptor],
        cooldownRetryAttempt: inout Int,
        durationMs: Int,
        callbacks: ChainCallbacks
    ) async -> FailureAction<Value> {
        let isCancelled = Task.isCancelled || Self.isCancellationError(error)
        let reason = Self.describeError(error)
        let isRateLimitError = if case .rateLimitedOrQuotaExhausted = error as? LLMRuntimeError {
            true
        } else {
            false
        }
        let canFallback = !isCancelled && ((error as? LLMRuntimeError)?.shouldTriggerFallback ?? true)
        let hasNextModelInChain = (index + 1 < prioritizedChain.count)
        let canRetrySameModelOnCooldown = isRateLimitError && rateLimitMode.isRateLimited
            && !hasNextModelInChain && cooldownRetryAttempt < LLMRateLimitTokens
            .maxCooldownRetriesPerStep && !isCancelled
        let willFallbackToNext = !canRetrySameModelOnCooldown && canFallback && hasNextModelInChain

        let failureContext = LLMChainFailureContext(
            model: model,
            modelIndex: index,
            durationMilliseconds: durationMs,
            reason: reason,
            isCancelled: isCancelled,
            willRetryOrFallback: canRetrySameModelOnCooldown || willFallbackToNext
        )
        await callbacks.onAttemptFailed?(failureContext)

        if isRateLimitError, rateLimitMode.isRateLimited {
            let cooldownWait = rateLimitCoordinator.recordRateLimitHit(
                for: model,
                retryAttempt: cooldownRetryAttempt,
                mode: rateLimitMode
            )
            if canRetrySameModelOnCooldown {
                return await performCooldownRetry(
                    model: model,
                    cooldownWait: cooldownWait,
                    cooldownRetryAttempt: &cooldownRetryAttempt,
                    callbacks: callbacks
                )
            }
        }
        if willFallbackToNext {
            return await triggerFallbackToNextModel(
                failedModel: model,
                nextModel: prioritizedChain[index + 1],
                reason: reason,
                callbacks: callbacks
            )
        }
        if let terminalReport = callbacks.makeTerminalFailureTelemetry?(failureContext) {
            await callbacks.onStepTelemetryEmitted?(terminalReport)
        }
        return await emitTerminalFailureOutcome(
            model: model,
            reason: reason,
            isCancelled: isCancelled,
            callbacks: callbacks
        )
    }

    private func triggerFallbackToNextModel<Value: Sendable>(
        failedModel: LLMModelDescriptor,
        nextModel: LLMModelDescriptor,
        reason: String,
        callbacks: ChainCallbacks
    ) async -> FailureAction<Value> {
        await Self.emitLog(
            level: .info,
            actorTag: callbacks.actorTag,
            code: .llmFallbackTriggered(failedModel: failedModel.title, nextModel: nextModel.title, reason: reason),
            category: .llmResilience,
            details: reason,
            onLogEmitted: callbacks.onLogEmitted
        )
        return .fallbackToNextModel
    }

    private func emitTerminalFailureOutcome<Value: Sendable>(
        model: LLMModelDescriptor,
        reason: String,
        isCancelled: Bool,
        callbacks: ChainCallbacks
    ) async -> FailureAction<Value> {
        let failedCode = RuntimeDiagnosticCode.llmRequestFailed(modelTitle: model.title, reason: reason)
        await Self.emitLog(
            level: .error,
            actorTag: callbacks.actorTag,
            code: failedCode,
            category: .agentError,
            details: reason,
            onLogEmitted: callbacks.onLogEmitted
        )
        return .finish(.failure(errorMessage: failedCode.defaultTechnicalMessage, isCancelled: isCancelled))
    }

    private func performCooldownRetry<Value: Sendable>(
        model: LLMModelDescriptor,
        cooldownWait: Duration,
        cooldownRetryAttempt: inout Int,
        callbacks: ChainCallbacks
    ) async -> FailureAction<Value> {
        cooldownRetryAttempt += 1
        let waitSecs = max(Tokens.minDisplayedWaitSeconds, Int(cooldownWait.components.seconds))
        await Self.emitLog(
            level: .info,
            actorTag: callbacks.actorTag,
            code: .llmRateLimitCooldownRetry(
                modelTitle: model.title,
                waitSeconds: waitSecs,
                attempt: cooldownRetryAttempt,
                maxAttempts: LLMRateLimitTokens.maxCooldownRetriesPerStep
            ),
            category: .llmResilience,
            onLogEmitted: callbacks.onLogEmitted
        )
        do {
            try await sleepProvider(cooldownWait)
        } catch {
            if Task.isCancelled || Self.isCancellationError(error) {
                return .finish(.failure(errorMessage: callbacks.cancelledMessage, isCancelled: true))
            }
        }
        rateLimitCoordinator.clearCooldownAfterRetryWait(for: model)
        return Task.isCancelled
            ? .finish(.failure(errorMessage: callbacks.cancelledMessage, isCancelled: true))
            : .retrySameModel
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

    // periphery:ignore:parameters category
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
