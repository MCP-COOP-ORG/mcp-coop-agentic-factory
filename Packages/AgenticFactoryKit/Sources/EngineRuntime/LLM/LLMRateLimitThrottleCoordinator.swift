// ABOUTME: EngineRuntime/LLM/LLMRateLimitThrottleCoordinator.swift
// ROLE: Потокобезопасный координатор минутного окна RPM/TPM, межзапросного пейсинга, ротации моделей и кулдауна при 429.
// BOUNDARIES: Запрещены реальный sleep внутри координатора, сетевые вызовы и зависимость от UI/MainActor.
// CONTEXT: Модуль EngineRuntime (LLM) пакета AgenticFactoryKit.

package import Domain
import CommonFoundation
import Foundation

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
    package static let modelKeySeparator = "::"

    package static let rateLimitedCompactionTokenThreshold = 8000
    package static let rateLimitedProtectedRecentMessagesCount = 4
    package static let rateLimitedMinMaskingContentCharacters = 256
}

/// Потокобезопасный координатор защиты квот запросов к API провайдеров LLM на базе `MutexBox` и монотонных часов
/// `ContinuousClock`.
package final class LLMRateLimitThrottleCoordinator: Sendable {
    private struct RequestEntry: Sendable {
        let id: UUID
        var timestamp: ContinuousClock.Instant
        var tokens: Int
    }

    private struct ModelThrottleState: Sendable {
        var entries: [RequestEntry] = []
        var lastRequestInstant: ContinuousClock.Instant?
        var cooldownUntil: ContinuousClock.Instant?
    }

    package let maxRequestsPerMinute: Int
    package let maxTokensPerMinute: Int
    package let minimumPacingMilliseconds: Int
    package let cooldownScheduleSeconds: [Int]
    private let nowProvider: @Sendable () -> ContinuousClock.Instant
    private let state: MutexBox<[String: ModelThrottleState]>

    package init(
        maxRequestsPerMinute: Int = LLMRateLimitTokens.defaultSafeRequestsPerMinute,
        maxTokensPerMinute: Int = LLMRateLimitTokens.defaultSafeTokensPerMinute,
        minimumPacingMilliseconds: Int = LLMRateLimitTokens.minimumInterRequestPacingMilliseconds,
        cooldownScheduleSeconds: [Int] = LLMRateLimitTokens.retryCooldownScheduleSeconds,
        nowProvider: @escaping @Sendable () -> ContinuousClock.Instant = { ContinuousClock.now }
    ) {
        self.maxRequestsPerMinute = maxRequestsPerMinute
        self.maxTokensPerMinute = maxTokensPerMinute
        self.minimumPacingMilliseconds = minimumPacingMilliseconds
        self.cooldownScheduleSeconds = cooldownScheduleSeconds
        self.nowProvider = nowProvider
        self.state = MutexBox([:])
    }

    /// Генерирует детерминированный ключ модели для изоляции квот по провайдеру и идентификатору.
    package static func modelKey(for model: LLMModelDescriptor) -> String {
        let provider = model.provider.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let identifier = model.modelIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return "\(provider)\(LLMRateLimitTokens.modelKeySeparator)\(identifier)"
    }

    package func modelKey(for model: LLMModelDescriptor) -> String {
        Self.modelKey(for: model)
    }

    /// Вычисляет минимальное время ожидания перед запросом к модели с учётом кулдауна, RPM, TPM и пейсинга.
    package func requiredWaitDuration(
        for model: LLMModelDescriptor,
        estimatedInputTokens: Int,
        mode: AgentAPIRateLimitMode
    ) -> Duration {
        guard mode.isRateLimited else { return .zero }
        return withPrunedModelState(for: model) { states, key, now in
            calculateWaitDurationUnderLock(
                states: states,
                key: key,
                estimatedInputTokens: estimatedInputTokens,
                now: now
            )
        }
    }

    /// Приоритезирует модели цепочки фолбэка с подъёмом готовых моделей (`wait == .zero`) при занятости первичной
    /// модели.
    package func prioritizeChainForRateLimit(
        _ chain: [LLMModelDescriptor],
        estimatedInputTokens: Int,
        mode: AgentAPIRateLimitMode
    ) -> (prioritizedChain: [LLMModelDescriptor], rotatedFromThrottledModel: LLMModelDescriptor?) {
        guard mode.isRateLimited, chain.count > 1 else {
            return (chain, nil)
        }

        let primaryModel = chain[0]
        let primaryWait = requiredWaitDuration(
            for: primaryModel,
            estimatedInputTokens: estimatedInputTokens,
            mode: mode
        )
        guard primaryWait > .zero else {
            return (chain, nil)
        }

        var waits: [(model: LLMModelDescriptor, wait: Duration, originalIndex: Int)] = []
        for (index, model) in chain.enumerated() {
            let wait = (index == 0)
                ? primaryWait
                : requiredWaitDuration(for: model, estimatedInputTokens: estimatedInputTokens, mode: mode)
            waits.append((model: model, wait: wait, originalIndex: index))
        }

        let readyModels = waits.filter { $0.wait == .zero }
        guard !readyModels.isEmpty else {
            return (chain, nil)
        }

        let delayedModels = waits.filter { $0.wait > .zero }
            .sorted { lhs, rhs in
                if lhs.wait != rhs.wait {
                    return lhs.wait < rhs.wait
                }
                return lhs.originalIndex < rhs.originalIndex
            }

        let prioritized = readyModels.map(\.model) + delayedModels.map(\.model)
        return (prioritizedChain: prioritized, rotatedFromThrottledModel: primaryModel)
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
        guard mode.isRateLimited else { return (.zero, nil) }
        return withPrunedModelState(for: model) { states, key, now in
            let wait = calculateWaitDurationUnderLock(
                states: states,
                key: key,
                estimatedInputTokens: estimatedInputTokens,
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

    private func withPrunedModelState<T: Sendable>(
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
        now: ContinuousClock.Instant
    ) -> Duration {
        guard let modelState = states[key] else {
            return .zero
        }

        let windowDuration = Duration.seconds(LLMRateLimitTokens.slidingWindowSeconds)
        var waitCooldown: Duration = .zero
        var waitRPM: Duration = .zero
        var waitTPM: Duration = .zero
        var waitPacing: Duration = .zero

        if let cooldownUntil = modelState.cooldownUntil, cooldownUntil > now {
            waitCooldown = cooldownUntil - now
        }

        if modelState.entries.count >= maxRequestsPerMinute {
            let blockingIndex = modelState.entries.count - maxRequestsPerMinute
            let freeInstant = modelState.entries[blockingIndex].timestamp + windowDuration
            if freeInstant > now {
                waitRPM = freeInstant - now
            }
        }

        let safeEstimatedTokens = max(1, estimatedInputTokens)
        let currentWindowTokens = modelState.entries.reduce(0) { $0 + $1.tokens }
        if !modelState.entries.isEmpty, currentWindowTokens + safeEstimatedTokens > maxTokensPerMinute {
            var remainingTokens = currentWindowTokens
            var neededFreeInstant: ContinuousClock.Instant?
            for entry in modelState.entries {
                remainingTokens -= entry.tokens
                if remainingTokens + safeEstimatedTokens <= maxTokensPerMinute {
                    neededFreeInstant = entry.timestamp + windowDuration
                    break
                }
            }

            let candidateInstant = neededFreeInstant ?? modelState.entries.last.map { $0.timestamp + windowDuration }
            if let candidateInstant, candidateInstant > now {
                waitTPM = candidateInstant - now
            }
        }

        if let lastRequestInstant = modelState.lastRequestInstant {
            let pacingDuration = Duration.milliseconds(minimumPacingMilliseconds)
            let allowedInstant = lastRequestInstant + pacingDuration
            if allowedInstant > now {
                waitPacing = allowedInstant - now
            }
        }

        let candidateWait = max(waitCooldown, max(waitRPM, max(waitTPM, waitPacing)))
        return max(.zero, candidateWait)
    }
}
