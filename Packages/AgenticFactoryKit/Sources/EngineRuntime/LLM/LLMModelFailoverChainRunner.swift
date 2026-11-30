// ABOUTME: EngineRuntime/LLM/LLMModelFailoverChainRunner.swift
// ROLE: Единый DRY-движок ротации цепочки моделей, пейсинга, 429-кулдауна, фолбэка и отчётов CognitiveStepTelemetryReport.
// BOUNDARIES: Nonisolated Sendable-движок; запрещены MainActor, AppStrings, прямые сетевые вызовы и привязка к протоколу SSE/Decisions.
// CONTEXT: Объединяет логику отказоустойчивости для CognitiveNodeChainExecutor и DecisionsChainExecutor поверх LLMRateLimitThrottleCoordinator.

package import Domain
import Foundation

/// Переиспользуемый `Sendable`-движок исполнения запроса по цепочке моделей с умной ротацией квот, межзапросным
/// пейсингом, ступенчатым 429-кулдауном и фолбэком.
package struct LLMModelFailoverChainRunner: Sendable {
    private enum Tokens {
        static let minDisplayedWaitSeconds = 1
        static let defaultCancelledMessage = "LLM request was cancelled."
    }

    package let rateLimitCoordinator: LLMRateLimitThrottleCoordinator
    package let rateLimitMode: AgentAPIRateLimitMode
    package let sleepProvider: @Sendable (Duration) async throws -> Void
    package let onRateLimitSnapshot: (@Sendable (LLMProviderRateLimitSnapshot) -> Void)?

    package init(
        rateLimitCoordinator: LLMRateLimitThrottleCoordinator = LLMRateLimitThrottleCoordinator(),
        rateLimitMode: AgentAPIRateLimitMode = .unlimited,
        sleepProvider: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        onRateLimitSnapshot: (@Sendable (LLMProviderRateLimitSnapshot) -> Void)? = nil
    ) {
        self.rateLimitCoordinator = rateLimitCoordinator
        self.rateLimitMode = rateLimitMode
        self.sleepProvider = sleepProvider
        self.onRateLimitSnapshot = onRateLimitSnapshot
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
                target: ChainAttemptTarget(model: model, index: index, prioritizedChain: prioritizedChain),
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

    private struct ChainAttemptTarget {
        let model: LLMModelDescriptor
        let index: Int
        let prioritizedChain: [LLMModelDescriptor]
    }

    private func executeModelAttempts<Value: Sendable>(
        target: ChainAttemptTarget,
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
            if let dailyQuotaOutcome: LLMChainExecutionOutcome<Value> = await handleExhaustedDailyQuotaIfNeeded(
                target: target,
                callbacks: callbacks
            ) {
                return dailyQuotaOutcome
            }
            if rateLimitCoordinator.isDailyQuotaExhausted(for: target.model) {
                return nil
            }
            if await waitForPacingSlot(
                model: target.model,
                estimatedInputTokens: estimatedInputTokens,
                callbacks: callbacks
            ) {
                return .failure(errorMessage: callbacks.cancelledMessage, isCancelled: true)
            }
            let action = await runSingleAttemptStep(
                target: target,
                cooldownRetryAttempt: &cooldownRetryAttempt,
                stepClock: stepClock,
                callbacks: callbacks,
                attemptOperation: attemptOperation
            )
            switch action {
            case .retrySameModel: continue
            case .fallbackToNextModel: return nil
            case let .finish(outcome): return outcome
            }
        }
    }

    private func runSingleAttemptStep<Value: Sendable>(
        target: ChainAttemptTarget,
        cooldownRetryAttempt: inout Int,
        stepClock: ContinuousClock,
        callbacks: ChainCallbacks,
        attemptOperation: @Sendable (LLMChainAttemptContext) async throws -> LLMChainAttemptSuccess<Value>
    ) async -> FailureAction<Value> {
        let stepStartTime = stepClock.now
        let attemptContext = LLMChainAttemptContext(
            model: target.model,
            modelIndex: target.index,
            cooldownRetryAttempt: cooldownRetryAttempt,
            stepStartTime: stepStartTime,
            clock: stepClock
        )
        do {
            let success = try await attemptOperation(attemptContext)
            let durationMs = Self.elapsedMilliseconds(from: stepStartTime, using: stepClock)
            rateLimitCoordinator.recordCompletedUsage(
                for: target.model,
                actualTotalTokens: success.usage.totalTokens
            )
            rateLimitCoordinator.recordDailyRequestUsage(for: target.model)
            emitQuotaSnapshot(for: target.model)
            if let report = success.telemetryReport {
                await callbacks.onStepTelemetryEmitted?(report)
            }
            return .finish(.success(
                value: success.value,
                model: target.model,
                durationMilliseconds: durationMs,
                didFallback: target.index > 0
            ))
        } catch {
            return await handleAttemptError(
                error: error,
                target: target,
                cooldownRetryAttempt: &cooldownRetryAttempt,
                durationMs: Self.elapsedMilliseconds(from: stepStartTime, using: stepClock),
                callbacks: callbacks
            )
        }
    }

    private func waitForPacingSlot(
        model: LLMModelDescriptor,
        estimatedInputTokens: Int,
        callbacks: ChainCallbacks
    ) async -> Bool {
        let reservation = rateLimitCoordinator.acquireSlotReservation(
            for: model,
            estimatedInputTokens: estimatedInputTokens,
            mode: rateLimitMode
        )
        guard reservation.wait > .zero else { return false }
        let waitSeconds = max(Tokens.minDisplayedWaitSeconds, Int(reservation.wait.components.seconds))
        if waitSeconds >= LLMRateLimitTokens.minPacingWaitSecondsForLog {
            await Self.emitLog(
                level: .info,
                actorTag: callbacks.actorTag,
                code: .llmRateLimitPacingWait(modelTitle: model.title, seconds: waitSeconds),
                onLogEmitted: callbacks.onLogEmitted
            )
        }
        do {
            try await sleepProvider(reservation.wait)
        } catch {
            if Task.isCancelled || Self.isCancellationError(error) {
                rateLimitCoordinator.releaseReservedSlot(for: model, reservationID: reservation.reservationID)
                return true
            }
        }
        if Task.isCancelled {
            rateLimitCoordinator.releaseReservedSlot(for: model, reservationID: reservation.reservationID)
            return true
        }
        return false
    }

    private func handleAttemptError<Value: Sendable>(
        error: any Error,
        target: ChainAttemptTarget,
        cooldownRetryAttempt: inout Int,
        durationMs: Int,
        callbacks: ChainCallbacks
    ) async -> FailureAction<Value> {
        let model = target.model
        let isCancelled = Task.isCancelled || Self.isCancellationError(error)
        let reason = Self.describeError(error)
        let isRateLimitError = if case .rateLimitedOrQuotaExhausted = error as? LLMRuntimeError {
            true
        } else {
            false
        }
        let canFallback = !isCancelled && ((error as? LLMRuntimeError)?.shouldTriggerFallback ?? true)
        let hasNextModelInChain = (target.index + 1 < target.prioritizedChain.count)
        let canRetrySameModelOnCooldown = isRateLimitError && rateLimitMode.isRateLimited
            && !hasNextModelInChain && cooldownRetryAttempt < LLMRateLimitTokens
            .maxCooldownRetriesPerStep && !isCancelled
        let willFallbackToNext = !canRetrySameModelOnCooldown && canFallback && hasNextModelInChain

        let failureContext = LLMChainFailureContext(
            model: model,
            modelIndex: target.index,
            durationMilliseconds: durationMs,
            reason: reason,
            isCancelled: isCancelled,
            willRetryOrFallback: canRetrySameModelOnCooldown || willFallbackToNext
        )
        await callbacks.onAttemptFailed?(failureContext)
        if !isCancelled, !Self.isLocalPreflightFailure(error) {
            rateLimitCoordinator.recordDailyRequestUsage(for: model)
        }
        if let retryOutcome: FailureAction<Value> = await handleRateLimitHitIfApplicable(
            isRateLimitError: isRateLimitError,
            canRetrySameModelOnCooldown: canRetrySameModelOnCooldown,
            model: model,
            cooldownRetryAttempt: &cooldownRetryAttempt,
            callbacks: callbacks
        ) {
            return retryOutcome
        }
        if willFallbackToNext {
            return await triggerFallbackToNextModel(
                failedModel: model,
                nextModel: target.prioritizedChain[target.index + 1],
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

    private func handleRateLimitHitIfApplicable<Value: Sendable>(
        isRateLimitError: Bool,
        canRetrySameModelOnCooldown: Bool,
        model: LLMModelDescriptor,
        cooldownRetryAttempt: inout Int,
        callbacks: ChainCallbacks
    ) async -> FailureAction<Value>? {
        guard isRateLimitError, rateLimitMode.isRateLimited else {
            emitQuotaSnapshot(for: model)
            return nil
        }
        let cooldownWait = rateLimitCoordinator.recordRateLimitHit(
            for: model,
            retryAttempt: cooldownRetryAttempt,
            mode: rateLimitMode
        )
        emitQuotaSnapshot(for: model)
        guard canRetrySameModelOnCooldown else { return nil }
        return await performCooldownRetry(
            model: model,
            cooldownWait: cooldownWait,
            cooldownRetryAttempt: &cooldownRetryAttempt,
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

    private func handleExhaustedDailyQuotaIfNeeded<Value: Sendable>(
        target: ChainAttemptTarget,
        callbacks: ChainCallbacks
    ) async -> LLMChainExecutionOutcome<Value>? {
        guard rateLimitCoordinator.isDailyQuotaExhausted(for: target.model) else {
            return nil
        }
        emitQuotaSnapshot(for: target.model)
        let dailyLimit = target.model.telemetryMetadata?.rateLimitRequestsPerDay ?? 0
        let diagnostic = RuntimeDiagnosticCode.llmDailyQuotaExhausted(
            modelTitle: target.model.title,
            limit: dailyLimit
        )
        let hasRemainingEligibleModel = target.prioritizedChain
            .dropFirst(target.index + 1)
            .contains { !rateLimitCoordinator.isDailyQuotaExhausted(for: $0) }
        await Self.emitLog(
            level: hasRemainingEligibleModel ? .warning : .error,
            actorTag: callbacks.actorTag,
            code: diagnostic,
            onLogEmitted: callbacks.onLogEmitted
        )
        guard !hasRemainingEligibleModel else {
            return nil
        }
        return .failure(errorMessage: diagnostic.defaultTechnicalMessage, isCancelled: false)
    }

    private func emitQuotaSnapshot(for model: LLMModelDescriptor) {
        guard let snapshot = rateLimitCoordinator.makeLocalQuotaSnapshot(for: model, mode: rateLimitMode) else {
            return
        }
        (onRateLimitSnapshot ?? rateLimitCoordinator.onQuotaSnapshotUpdated)?(snapshot)
    }
}
