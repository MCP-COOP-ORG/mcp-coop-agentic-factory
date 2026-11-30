// ABOUTME: EngineRuntime/LLM/LLMRateLimitThrottleCoordinator.swift
// ROLE: Потокобезопасный координатор минутного окна RPM/TPM, суточного RPD, межзапросного пейсинга, ротации моделей и кулдауна при 429.
// BOUNDARIES: Nonisolated-класс на базе MutexBox; запрещены реальный sleep внутри координатора, сетевые вызовы и зависимость от UI/MainActor.
// CONTEXT: Управляет квотами и приоритизацией цепочки моделей для LLMModelFailoverChainRunner совместно с расширением +DailyQuota и ModelDailyQuotaStore.

package import Domain
package import EngineSandbox
package import Foundation
import CommonFoundation

/// Типизированный каталог констант защиты квот, пейсинга и экономной компакции в режиме `Rate-Limit Mode`.
package enum LLMRateLimitTokens: Sendable {
    package static let slidingWindowSeconds = 60
    package static let defaultSafeRequestsPerMinute = 12
    package static let defaultSafeTokensPerMinute = 24000
    package static let minimumInterRequestPacingMilliseconds = 1500
    package static let minPacingWaitSecondsForLog = 2
    package static let maxCooldownRetriesPerStep = 3
    private static let firstCooldownSeconds = 15
    private static let secondCooldownSeconds = 30
    private static let thirdCooldownSeconds = 60
    package static let retryCooldownScheduleSeconds: [Int] = [
        firstCooldownSeconds,
        secondCooldownSeconds,
        thirdCooldownSeconds
    ]

    package static let rateLimitedCompactionTokenThreshold = 8000
    package static let rateLimitedProtectedRecentMessagesCount = 4
    package static let rateLimitedMinMaskingContentCharacters = 256
    package static let attosecondsPerSecond: Double = 1_000_000_000_000_000_000.0
}

/// Потокобезопасный координатор защиты квот запросов к API провайдеров LLM на базе `MutexBox` и монотонных часов
/// `ContinuousClock`.
package final class LLMRateLimitThrottleCoordinator: Sendable {
    struct RequestEntry: Sendable {
        let id: UUID
        var timestamp: ContinuousClock.Instant
        var tokens: Int
    }

    struct ModelThrottleState: Sendable {
        var entries: [RequestEntry] = []
        var lastRequestInstant: ContinuousClock.Instant?
        var cooldownUntil: ContinuousClock.Instant?
    }

    struct EffectiveQuotaLimits: Sendable {
        let requestsPerMinute: Int?
        let tokensPerMinute: Int?
        let requestsPerDay: Int?
        let minimumPacingMilliseconds: Int
        let isCooldownActive: Bool

        var hasMinuteThrottleRule: Bool {
            requestsPerMinute != nil || tokensPerMinute != nil || minimumPacingMilliseconds > 0 || isCooldownActive
        }
    }

    package let maxRequestsPerMinute: Int
    package let maxTokensPerMinute: Int
    package let minimumPacingMilliseconds: Int
    package let cooldownScheduleSeconds: [Int]
    let dailyQuotaStore: ModelDailyQuotaStore?
    let wallClockProvider: @Sendable () -> Date
    let onQuotaSnapshotUpdated: (@Sendable (LLMProviderRateLimitSnapshot) -> Void)?
    private let nowProvider: @Sendable () -> ContinuousClock.Instant
    private let state: MutexBox<[String: ModelThrottleState]>

    package init(
        maxRequestsPerMinute: Int = LLMRateLimitTokens.defaultSafeRequestsPerMinute,
        maxTokensPerMinute: Int = LLMRateLimitTokens.defaultSafeTokensPerMinute,
        minimumPacingMilliseconds: Int = LLMRateLimitTokens.minimumInterRequestPacingMilliseconds,
        cooldownScheduleSeconds: [Int] = LLMRateLimitTokens.retryCooldownScheduleSeconds,
        nowProvider: @escaping @Sendable () -> ContinuousClock.Instant = { ContinuousClock.now },
        dailyQuotaStore: ModelDailyQuotaStore? = nil,
        wallClockProvider: @escaping @Sendable () -> Date = { Date() },
        onQuotaSnapshotUpdated: (@Sendable (LLMProviderRateLimitSnapshot) -> Void)? = nil
    ) {
        self.maxRequestsPerMinute = maxRequestsPerMinute
        self.maxTokensPerMinute = maxTokensPerMinute
        self.minimumPacingMilliseconds = minimumPacingMilliseconds
        self.cooldownScheduleSeconds = cooldownScheduleSeconds
        self.nowProvider = nowProvider
        self.dailyQuotaStore = dailyQuotaStore
        self.wallClockProvider = wallClockProvider
        self.onQuotaSnapshotUpdated = onQuotaSnapshotUpdated
        self.state = MutexBox([:])
    }

    /// Генерирует детерминированный ключ модели для изоляции квот по провайдеру и идентификатору.
    package static func modelKey(for model: LLMModelDescriptor) -> String {
        LLMModelCapabilitiesTokens.makeModelKey(provider: model.provider, modelID: model.modelIdentifier)
    }

    package func modelKey(for model: LLMModelDescriptor) -> String {
        Self.modelKey(for: model)
    }

    func effectiveLimits(for model: LLMModelDescriptor, mode: AgentAPIRateLimitMode) -> EffectiveQuotaLimits {
        let metadata = model.telemetryMetadata
        return EffectiveQuotaLimits(
            requestsPerMinute: metadata?.rateLimitRequestsPerMinute
                ?? (mode.isRateLimited ? maxRequestsPerMinute : nil),
            tokensPerMinute: metadata?.rateLimitTokensPerMinute
                ?? (mode.isRateLimited ? maxTokensPerMinute : nil),
            requestsPerDay: metadata?.rateLimitRequestsPerDay,
            minimumPacingMilliseconds: mode.isRateLimited ? minimumPacingMilliseconds : 0,
            isCooldownActive: mode.isRateLimited
        )
    }

    /// Вычисляет минимальное время ожидания перед запросом к модели с учётом кулдауна, RPM, TPM и пейсинга.
    package func requiredWaitDuration(
        for model: LLMModelDescriptor,
        estimatedInputTokens: Int,
        mode: AgentAPIRateLimitMode
    ) -> Duration {
        let limits = effectiveLimits(for: model, mode: mode)
        guard limits.hasMinuteThrottleRule else { return .zero }
        return withPrunedModelState(for: model) { states, key, now in
            calculateWaitDurationUnderLock(
                states: states,
                key: key,
                estimatedInputTokens: estimatedInputTokens,
                limits: limits,
                now: now
            )
        }
    }

    /// Приоритезирует модели цепочки фолбэка с подъёмом готовых моделей (`wait == .zero` и без исчерпания `RPD`)
    /// и переносом моделей с исчерпанным `RPD` в конец цепочки.
    package func prioritizeChainForRateLimit(
        _ chain: [LLMModelDescriptor],
        estimatedInputTokens: Int,
        mode: AgentAPIRateLimitMode
    ) -> (prioritizedChain: [LLMModelDescriptor], rotatedFromThrottledModel: LLMModelDescriptor?) {
        guard chain.count > 1 else {
            return (chain, nil)
        }

        var readyModels: [LLMModelDescriptor] = []
        var delayedModels: [(model: LLMModelDescriptor, wait: Duration, originalIndex: Int)] = []
        var dailyExhaustedModels: [LLMModelDescriptor] = []

        for (index, model) in chain.enumerated() {
            if isDailyQuotaExhausted(for: model) {
                dailyExhaustedModels.append(model)
                continue
            }
            let wait = requiredWaitDuration(
                for: model,
                estimatedInputTokens: estimatedInputTokens,
                mode: mode
            )
            if wait > .zero {
                delayedModels.append((model: model, wait: wait, originalIndex: index))
            } else {
                readyModels.append(model)
            }
        }

        guard !delayedModels.isEmpty || !dailyExhaustedModels.isEmpty else {
            return (chain, nil)
        }

        delayedModels.sort { lhs, rhs in
            if lhs.wait != rhs.wait {
                return lhs.wait < rhs.wait
            }
            return lhs.originalIndex < rhs.originalIndex
        }

        let prioritized = readyModels + delayedModels.map(\.model) + dailyExhaustedModels
        let rotatedFrom = (prioritized.first != chain[0]) ? chain[0] : nil
        return (prioritizedChain: prioritized, rotatedFromThrottledModel: rotatedFrom)
    }

    /// Атомарно вычисляет необходимую паузу и резервирует слот запроса в скользящем окне.
    package func acquireSlotAndReserve(
        for model: LLMModelDescriptor,
        estimatedInputTokens: Int,
        mode: AgentAPIRateLimitMode
    ) -> Duration {
        acquireSlotReservation(
            for: model,
            estimatedInputTokens: estimatedInputTokens,
            mode: mode
        ).wait
    }

    /// Атомарно резервирует слот запроса и возвращает `(wait, reservationID)` для отката при отмене ожидания.
    func acquireSlotReservation(
        for model: LLMModelDescriptor,
        estimatedInputTokens: Int,
        mode: AgentAPIRateLimitMode
    ) -> (wait: Duration, reservationID: UUID?) {
        let limits = effectiveLimits(for: model, mode: mode)
        guard limits.hasMinuteThrottleRule else { return (.zero, nil) }
        return withPrunedModelState(for: model) { states, key, now in
            let wait = calculateWaitDurationUnderLock(
                states: states,
                key: key,
                estimatedInputTokens: estimatedInputTokens,
                limits: limits,
                now: now
            )

            let reservationID = UUID()
            let reservationInstant = now + wait
            let safeTokens = max(1, estimatedInputTokens)

            var modelState = states[key] ?? ModelThrottleState()
            modelState.entries.append(RequestEntry(
                id: reservationID,
                timestamp: reservationInstant,
                tokens: safeTokens
            ))
            modelState.lastRequestInstant = reservationInstant
            states[key] = modelState

            return (wait, reservationID)
        }
    }

    /// Освобождает ранее зарезервированный слот, если задача была отменена во время ожидания пейсинга.
    func releaseReservedSlot(for model: LLMModelDescriptor, reservationID: UUID?) {
        guard let reservationID else { return }
        let key = modelKey(for: model)
        state.withLock { states in
            guard var modelState = states[key] else { return }
            modelState.entries.removeAll { $0.id == reservationID }
            modelState.lastRequestInstant = modelState.entries.map(\.timestamp).max()
            states[key] = modelState
        }
    }

    /// Уточняет фактический расход токенов завершённого запроса и сбрасывает активный кулдаун.
    package func recordCompletedUsage(for model: LLMModelDescriptor, actualTotalTokens: Int) {
        let key = modelKey(for: model)
        state.withLock { states in
            guard var modelState = states[key] else { return }
            if !modelState.entries.isEmpty {
                let lastIndex = modelState.entries.count - 1
                modelState.entries[lastIndex].tokens = max(1, actualTotalTokens)
            }
            modelState.cooldownUntil = nil
            states[key] = modelState
        }
    }

    /// Регистрирует ответ `429 Too Many Requests` и активирует ступенчатый дедлайн кулдауна.
    package func recordRateLimitHit(
        for model: LLMModelDescriptor,
        retryAttempt: Int,
        mode: AgentAPIRateLimitMode
    ) -> Duration {
        guard mode.isRateLimited, !cooldownScheduleSeconds.isEmpty else {
            return .zero
        }

        let key = modelKey(for: model)
        let now = nowProvider()
        let clampedIndex = max(0, min(retryAttempt, cooldownScheduleSeconds.count - 1))
        let cooldownSeconds = cooldownScheduleSeconds[clampedIndex]
        let cooldownDuration = Duration.seconds(cooldownSeconds)

        state.withLock { states in
            var modelState = states[key] ?? ModelThrottleState()
            modelState.cooldownUntil = now + cooldownDuration
            states[key] = modelState
        }

        return cooldownDuration
    }

    /// Сбрасывает активный кулдаун и резерв последнего отменённого слота после ожидания `Retry-Cooldown`.
    package func clearCooldownAfterRetryWait(for model: LLMModelDescriptor) {
        let key = modelKey(for: model)
        state.withLock { states in
            guard var modelState = states[key] else { return }
            modelState.cooldownUntil = nil
            modelState.lastRequestInstant = nil
            if !modelState.entries.isEmpty {
                modelState.entries.removeLast()
            }
            states[key] = modelState
        }
    }

    package func recordedEntriesCount(for model: LLMModelDescriptor) -> Int {
        withPrunedModelState(for: model) { states, key, _ in
            states[key]?.entries.count ?? 0
        }
    }

    package func recordedWindowTokens(for model: LLMModelDescriptor) -> Int {
        withPrunedModelState(for: model) { states, key, _ in
            states[key]?.entries.reduce(0) { $0 + $1.tokens } ?? 0
        }
    }

    func withPrunedModelState<T: Sendable>(
        for model: LLMModelDescriptor,
        body: (inout [String: ModelThrottleState], String, ContinuousClock.Instant) -> sending T
    ) -> T {
        let key = modelKey(for: model)
        let now = nowProvider()
        return state.withLock { states in
            pruneExpiredEntriesUnderLock(&states, key: key, now: now)
            return body(&states, key, now)
        }
    }

    private func pruneExpiredEntriesUnderLock(
        _ states: inout [String: ModelThrottleState],
        key: String,
        now: ContinuousClock.Instant
    ) {
        guard var modelState = states[key] else { return }
        let windowDuration = Duration.seconds(LLMRateLimitTokens.slidingWindowSeconds)
        modelState.entries.removeAll { $0.timestamp + windowDuration <= now }

        if let cooldownUntil = modelState.cooldownUntil, cooldownUntil <= now {
            modelState.cooldownUntil = nil
        }

        states[key] = modelState
    }

    private func calculateWaitDurationUnderLock(
        states: [String: ModelThrottleState],
        key: String,
        estimatedInputTokens: Int,
        limits: EffectiveQuotaLimits,
        now: ContinuousClock.Instant
    ) -> Duration {
        guard let modelState = states[key] else { return .zero }

        let windowDuration = Duration.seconds(LLMRateLimitTokens.slidingWindowSeconds)
        let waitCooldown = (limits.isCooldownActive ? modelState.cooldownUntil : nil)
            .flatMap { $0 > now ? ($0 - now) : nil } ?? .zero

        let waitRPM = calculateRPMWait(
            entries: modelState.entries,
            requestsPerMinute: limits.requestsPerMinute,
            windowDuration: windowDuration,
            now: now
        )
        let waitTPM = calculateTPMWait(
            entries: modelState.entries,
            estimatedInputTokens: estimatedInputTokens,
            tokensPerMinute: limits.tokensPerMinute,
            windowDuration: windowDuration,
            now: now
        )
        let waitPacing = calculatePacingWait(
            lastRequestInstant: modelState.lastRequestInstant,
            minimumPacingMilliseconds: limits.minimumPacingMilliseconds,
            now: now
        )

        return max(.zero, max(waitCooldown, max(waitRPM, max(waitTPM, waitPacing))))
    }

    private func calculateRPMWait(
        entries: [RequestEntry],
        requestsPerMinute: Int?,
        windowDuration: Duration,
        now: ContinuousClock.Instant
    ) -> Duration {
        guard let rpm = requestsPerMinute, entries.count >= rpm else { return .zero }
        let blockingIndex = entries.count - rpm
        let freeInstant = entries[blockingIndex].timestamp + windowDuration
        return freeInstant > now ? (freeInstant - now) : .zero
    }

    private func calculateTPMWait(
        entries: [RequestEntry],
        estimatedInputTokens: Int,
        tokensPerMinute: Int?,
        windowDuration: Duration,
        now: ContinuousClock.Instant
    ) -> Duration {
        guard let tpm = tokensPerMinute, !entries.isEmpty else { return .zero }
        let safeEstimatedTokens = max(1, estimatedInputTokens)
        let currentWindowTokens = entries.reduce(0) { $0 + $1.tokens }
        guard currentWindowTokens + safeEstimatedTokens > tpm else { return .zero }

        var remainingTokens = currentWindowTokens
        var neededFreeInstant: ContinuousClock.Instant?
        for entry in entries {
            remainingTokens -= entry.tokens
            if remainingTokens + safeEstimatedTokens <= tpm {
                neededFreeInstant = entry.timestamp + windowDuration
                break
            }
        }
        let candidateInstant = neededFreeInstant ?? entries.last.map { $0.timestamp + windowDuration }
        guard let candidateInstant, candidateInstant > now else { return .zero }
        return candidateInstant - now
    }

    private func calculatePacingWait(
        lastRequestInstant: ContinuousClock.Instant?,
        minimumPacingMilliseconds: Int,
        now: ContinuousClock.Instant
    ) -> Duration {
        guard minimumPacingMilliseconds > 0, let lastRequestInstant else { return .zero }
        let allowedInstant = lastRequestInstant + Duration.milliseconds(minimumPacingMilliseconds)
        return allowedInstant > now ? (allowedInstant - now) : .zero
    }
}
