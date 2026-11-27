// ABOUTME: EngineRuntime/LLM/LLMRateLimitThrottleCoordinator+DailyQuota.swift
// ROLE: Расширение координатора лимитов для суточного учёта RPD, ручного сброса и генерации снимков LLMProviderRateLimitSnapshot.
// BOUNDARIES: Запрещены сетевые запросы и UI-зависимости; все операции выполняются синхронно поверх MutexBox и ModelDailyQuotaStoring.
// CONTEXT: Расширение LLMRateLimitThrottleCoordinator для суточных лимитов RPD и публикации телеметрии в AgentEventBus.

package import Domain
package import Foundation
import CommonFoundation

package extension LLMRateLimitThrottleCoordinator {
    /// Истина, если у модели задан суточный предел `RPD` и он уже достигнут в текущие сутки UTC.
    func isDailyQuotaExhausted(for model: LLMModelDescriptor) -> Bool {
        guard let dailyLimit = model.telemetryMetadata?.rateLimitRequestsPerDay,
              let dailyQuotaStore else {
            return false
        }
        let used = dailyQuotaStore.dailyUsedCount(for: modelKey(for: model), at: wallClockProvider())
        return used >= dailyLimit
    }

    /// Возвращает текущее число выполненных запросов за сутки UTC для указанной модели.
    func dailyUsedCount(for model: LLMModelDescriptor) -> Int {
        guard let dailyQuotaStore else { return 0 }
        return dailyQuotaStore.dailyUsedCount(for: modelKey(for: model), at: wallClockProvider())
    }

    /// Инкрементирует персистентный счётчик суточных запросов `RPD` для указанной модели.
    @discardableResult
    func recordDailyRequestUsage(for model: LLMModelDescriptor) -> Int? {
        guard let dailyQuotaStore else { return nil }
        return dailyQuotaStore.incrementDailyUsage(for: modelKey(for: model), at: wallClockProvider())
    }

    /// Сбрасывает суточный счётчик `RPD` по нормализованному ключу модели (`provider::modelID`).
    func resetDailyQuota(forModelKey rawModelKey: String) {
        let normalizedKey = LLMModelCapabilitiesTokens.normalizeModelKey(rawModelKey)
        guard !normalizedKey.isEmpty else { return }
        dailyQuotaStore?.resetDailyUsage(for: normalizedKey, at: wallClockProvider())
    }

    /// Сбрасывает суточный счётчик `RPD` для модели и публикует обновлённый снимок квот.
    func resetDailyQuota(for model: LLMModelDescriptor, mode: AgentAPIRateLimitMode = .unlimited) {
        resetDailyQuota(forModelKey: modelKey(for: model))
        if let snapshot = makeLocalQuotaSnapshot(for: model, mode: mode) {
            onQuotaSnapshotUpdated?(snapshot)
        }
    }

    private struct MinuteWindowStats {
        let usedRPM: Int
        let usedTPM: Int
        let cooldownSeconds: TimeInterval?
        let oldestResetSeconds: TimeInterval?
    }

    /// Формирует эфемерный снимок квот модели (`RPM`, `TPM`, `RPD`, `Cooldown`) для публикации в `AgentEventBus`.
    func makeLocalQuotaSnapshot(
        for model: LLMModelDescriptor,
        mode: AgentAPIRateLimitMode = .unlimited
    ) -> LLMProviderRateLimitSnapshot? {
        let limits = effectiveLimits(for: model, mode: mode)
        let wallNow = wallClockProvider()
        let windowStats = minuteWindowStats(for: model)
        let cooldownDate = windowStats.cooldownSeconds.map { wallNow.addingTimeInterval($0) }
        let windowResetDate = windowStats.oldestResetSeconds.map { wallNow.addingTimeInterval($0) }

        let rpdLimit = limits.requestsPerDay
        let usedRPD = dailyUsedCount(for: model)
        let rpdRemaining = rpdLimit.map { max(0, $0 - usedRPD) }
        let rpdResetDate = rpdLimit != nil ? dailyQuotaStore?.nextUTCResetDate(after: wallNow) : nil
        let isDailyExhausted = rpdLimit.map { usedRPD >= $0 } ?? false

        guard limits.requestsPerMinute != nil
            || limits.tokensPerMinute != nil
            || rpdLimit != nil
            || cooldownDate != nil else {
            return nil
        }

        return LLMProviderRateLimitSnapshot(
            modelKey: modelKey(for: model),
            updatedAt: wallNow,
            requestsLimit: limits.requestsPerMinute,
            requestsRemaining: limits.requestsPerMinute.map { max(0, $0 - windowStats.usedRPM) },
            requestsResetAt: limits.requestsPerMinute != nil ? windowResetDate : nil,
            tokensLimit: limits.tokensPerMinute,
            tokensRemaining: limits.tokensPerMinute.map { max(0, $0 - windowStats.usedTPM) },
            tokensResetAt: limits.tokensPerMinute != nil ? windowResetDate : nil,
            dailyRequestsLimit: rpdLimit,
            dailyRequestsRemaining: rpdRemaining,
            dailyRequestsResetAt: rpdResetDate,
            isDailyQuotaExhausted: isDailyExhausted,
            cooldownUntil: cooldownDate,
            isRateLimited429: cooldownDate != nil,
            failoverCount: 0,
            source: .localThrottleWindow
        )
    }

    private func minuteWindowStats(for model: LLMModelDescriptor) -> MinuteWindowStats {
        let windowDuration = Duration.seconds(LLMRateLimitTokens.slidingWindowSeconds)
        return withPrunedModelState(for: model) { states, key, clockNow -> MinuteWindowStats in
            guard let modelState = states[key] else {
                return MinuteWindowStats(usedRPM: 0, usedTPM: 0, cooldownSeconds: nil, oldestResetSeconds: nil)
            }
            let usedRPM = modelState.entries.count
            let usedTPM = modelState.entries.reduce(0) { $0 + $1.tokens }
            let cooldownSeconds: TimeInterval? = if let cooldownUntil = modelState.cooldownUntil,
                                                    cooldownUntil > clockNow {
                Self.timeIntervalSeconds(cooldownUntil - clockNow)
            } else {
                nil
            }
            let oldestResetSeconds: TimeInterval? = if let oldest = modelState.entries.first {
                max(0, Self.timeIntervalSeconds((oldest.timestamp + windowDuration) - clockNow))
            } else {
                nil
            }
            return MinuteWindowStats(
                usedRPM: usedRPM,
                usedTPM: usedTPM,
                cooldownSeconds: cooldownSeconds,
                oldestResetSeconds: oldestResetSeconds
            )
        }
    }

    private static func timeIntervalSeconds(_ duration: Duration) -> TimeInterval {
        let components = duration.components
        return TimeInterval(components.seconds)
            + TimeInterval(components.attoseconds) / LLMRateLimitTokens.attosecondsPerSecond
    }
}
