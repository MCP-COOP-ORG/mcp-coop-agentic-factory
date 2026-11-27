// ABOUTME: Domain/ValueObjects/LLMProviderRateLimitSnapshot.swift
// ROLE: Иммутабельный снимок live-лимитов провайдера LLM, состояния кулдауна 429 и источника измерения квоты.
// BOUNDARIES: Чистая доменная модель без HTTP-клиентов, парсинга заголовков и файловой персистенции.
// CONTEXT: Передаётся из EngineRuntime через эфемерный канал AgentEventBus в PresentationState для колец моделей.

package import Foundation

/// Источник измерения внешнего кольца карточки модели.
package enum LLMQuotaMeasurementSource: String, Sendable, Equatable, Hashable, Codable {
    /// Точные HTTP-заголовки провайдера (`x-ratelimit-*`, `anthropic-ratelimit-*`).
    case providerHTTPHeaders = "provider_http_headers"
    /// Локальное минутное окно троттлера рантайма.
    case localThrottleWindow = "local_throttle_window"
    /// Размер контекстного окна из метаданных модели (`LLMModelDescriptor.telemetryMetadata`).
    case contextWindowMetadata = "context_window_metadata"
    /// Честная доля модели в токенах текущей сессии (когда квоты и размер контекста не заданы).
    case sessionShareFallback = "session_share_fallback"
}

/// Эфемерный снимок квот и лимитов конкретной модели LLM.
package struct LLMProviderRateLimitSnapshot: Sendable, Equatable, Hashable {
    package let modelKey: String
    package let updatedAt: Date
    package let requestsLimit: Int?
    package let requestsRemaining: Int?
    package let requestsResetAt: Date?
    package let tokensLimit: Int?
    package let tokensRemaining: Int?
    package let tokensResetAt: Date?
    package let dailyRequestsLimit: Int?
    package let dailyRequestsRemaining: Int?
    package let dailyRequestsResetAt: Date?
    package let isDailyQuotaExhausted: Bool
    package let cooldownUntil: Date?
    package let isRateLimited429: Bool
    package let failoverCount: Int
    package let source: LLMQuotaMeasurementSource

    package init(
        modelKey: String,
        updatedAt: Date = Date(),
        requestsLimit: Int? = nil,
        requestsRemaining: Int? = nil,
        requestsResetAt: Date? = nil,
        tokensLimit: Int? = nil,
        tokensRemaining: Int? = nil,
        tokensResetAt: Date? = nil,
        dailyRequestsLimit: Int? = nil,
        dailyRequestsRemaining: Int? = nil,
        dailyRequestsResetAt: Date? = nil,
        isDailyQuotaExhausted: Bool = false,
        cooldownUntil: Date? = nil,
        isRateLimited429: Bool = false,
        failoverCount: Int = 0,
        source: LLMQuotaMeasurementSource
    ) {
        self.modelKey = modelKey
        self.updatedAt = updatedAt
        self.requestsLimit = requestsLimit.map { max(1, $0) }
        self.requestsRemaining = requestsRemaining.map { max(0, $0) }
        self.requestsResetAt = requestsResetAt
        self.tokensLimit = tokensLimit.map { max(1, $0) }
        self.tokensRemaining = tokensRemaining.map { max(0, $0) }
        self.tokensResetAt = tokensResetAt
        self.dailyRequestsLimit = dailyRequestsLimit.map { max(1, $0) }
        self.dailyRequestsRemaining = dailyRequestsRemaining.map { max(0, $0) }
        self.dailyRequestsResetAt = dailyRequestsResetAt
        self.isDailyQuotaExhausted = isDailyQuotaExhausted
        self.cooldownUntil = cooldownUntil
        self.isRateLimited429 = isRateLimited429
        self.failoverCount = max(0, failoverCount)
        self.source = source
    }

    /// Остаток секунд кулдауна относительно переданного времени (или `nil`, если кулдаун не активен).
    package func cooldownRemainingSeconds(at referenceDate: Date = Date()) -> Int? {
        guard let cooldownUntil else { return nil }
        let delta = Int(ceil(cooldownUntil.timeIntervalSince(referenceDate)))
        return delta > 0 ? delta : nil
    }

    /// Объединяет текущий снимок квот с новым live-обновлением, сохраняя приоритет HTTP-заголовков,
    /// накопленный `failoverCount` и локальные лимиты `RPD`.
    package func mergingIncomingUpdate(_ incoming: LLMProviderRateLimitSnapshot) -> LLMProviderRateLimitSnapshot {
        if source == .providerHTTPHeaders, incoming.source == .localThrottleWindow {
            return mergingHTTPWithLocalUpdate(incoming)
        }
        if incoming.source == .providerHTTPHeaders {
            return mergingIncomingHTTPUpdate(incoming)
        }
        return LLMProviderRateLimitSnapshot(
            modelKey: incoming.modelKey,
            updatedAt: incoming.updatedAt,
            requestsLimit: incoming.requestsLimit,
            requestsRemaining: incoming.requestsRemaining,
            requestsResetAt: incoming.requestsResetAt,
            tokensLimit: incoming.tokensLimit,
            tokensRemaining: incoming.tokensRemaining,
            tokensResetAt: incoming.tokensResetAt,
            dailyRequestsLimit: incoming.dailyRequestsLimit,
            dailyRequestsRemaining: incoming.dailyRequestsRemaining,
            dailyRequestsResetAt: incoming.dailyRequestsResetAt,
            isDailyQuotaExhausted: incoming.isDailyQuotaExhausted,
            cooldownUntil: incoming.cooldownUntil,
            isRateLimited429: incoming.isRateLimited429,
            failoverCount: max(failoverCount, incoming.failoverCount),
            source: incoming.source
        )
    }

    private func mergingHTTPWithLocalUpdate(_ incoming: LLMProviderRateLimitSnapshot) -> LLMProviderRateLimitSnapshot {
        LLMProviderRateLimitSnapshot(
            modelKey: incoming.modelKey,
            updatedAt: max(updatedAt, incoming.updatedAt),
            requestsLimit: requestsLimit ?? incoming.requestsLimit,
            requestsRemaining: requestsRemaining ?? incoming.requestsRemaining,
            requestsResetAt: requestsResetAt ?? incoming.requestsResetAt,
            tokensLimit: tokensLimit ?? incoming.tokensLimit,
            tokensRemaining: tokensRemaining ?? incoming.tokensRemaining,
            tokensResetAt: tokensResetAt ?? incoming.tokensResetAt,
            dailyRequestsLimit: incoming.dailyRequestsLimit,
            dailyRequestsRemaining: incoming.dailyRequestsRemaining,
            dailyRequestsResetAt: incoming.dailyRequestsResetAt,
            isDailyQuotaExhausted: incoming.isDailyQuotaExhausted,
            cooldownUntil: incoming.cooldownUntil ?? cooldownUntil,
            isRateLimited429: incoming.isRateLimited429 || isRateLimited429,
            failoverCount: max(failoverCount, incoming.failoverCount),
            source: .providerHTTPHeaders
        )
    }

    private func mergingIncomingHTTPUpdate(_ incoming: LLMProviderRateLimitSnapshot) -> LLMProviderRateLimitSnapshot {
        LLMProviderRateLimitSnapshot(
            modelKey: incoming.modelKey,
            updatedAt: incoming.updatedAt,
            requestsLimit: incoming.requestsLimit ?? requestsLimit,
            requestsRemaining: incoming.requestsRemaining ?? requestsRemaining,
            requestsResetAt: incoming.requestsResetAt ?? requestsResetAt,
            tokensLimit: incoming.tokensLimit ?? tokensLimit,
            tokensRemaining: incoming.tokensRemaining ?? tokensRemaining,
            tokensResetAt: incoming.tokensResetAt ?? tokensResetAt,
            dailyRequestsLimit: incoming.dailyRequestsLimit ?? dailyRequestsLimit,
            dailyRequestsRemaining: incoming.dailyRequestsRemaining ?? dailyRequestsRemaining,
            dailyRequestsResetAt: incoming.dailyRequestsResetAt ?? dailyRequestsResetAt,
            isDailyQuotaExhausted: incoming.dailyRequestsLimit != nil
                ? incoming.isDailyQuotaExhausted
                : isDailyQuotaExhausted,
            cooldownUntil: incoming.cooldownUntil,
            isRateLimited429: incoming.isRateLimited429,
            failoverCount: max(failoverCount, incoming.failoverCount),
            source: .providerHTTPHeaders
        )
    }

    /// Объединяет приоритетные HTTP-заголовки текущего снимка со свежим локальным baseline-снимком `RPD`.
    package func mergingSeedBaseline(_ baseline: LLMProviderRateLimitSnapshot) -> LLMProviderRateLimitSnapshot {
        LLMProviderRateLimitSnapshot(
            modelKey: modelKey,
            updatedAt: max(updatedAt, baseline.updatedAt),
            requestsLimit: requestsLimit ?? baseline.requestsLimit,
            requestsRemaining: requestsRemaining ?? baseline.requestsRemaining,
            requestsResetAt: requestsResetAt ?? baseline.requestsResetAt,
            tokensLimit: tokensLimit ?? baseline.tokensLimit,
            tokensRemaining: tokensRemaining ?? baseline.tokensRemaining,
            tokensResetAt: tokensResetAt ?? baseline.tokensResetAt,
            dailyRequestsLimit: baseline.dailyRequestsLimit,
            dailyRequestsRemaining: baseline.dailyRequestsRemaining,
            dailyRequestsResetAt: baseline.dailyRequestsResetAt,
            isDailyQuotaExhausted: baseline.isDailyQuotaExhausted,
            cooldownUntil: cooldownUntil ?? baseline.cooldownUntil,
            isRateLimited429: isRateLimited429 || baseline.isRateLimited429,
            failoverCount: max(failoverCount, baseline.failoverCount),
            source: source
        )
    }

    /// Возвращает снимок со сброшенным суточным счётчиком `RPD`, либо `nil`, если `dailyRequestsLimit` не задан.
    package func resettingDailyQuota(at resetTimestamp: Date = Date()) -> LLMProviderRateLimitSnapshot? {
        guard let dailyRequestsLimit else { return nil }
        return LLMProviderRateLimitSnapshot(
            modelKey: modelKey,
            updatedAt: resetTimestamp,
            requestsLimit: requestsLimit,
            requestsRemaining: requestsRemaining,
            requestsResetAt: requestsResetAt,
            tokensLimit: tokensLimit,
            tokensRemaining: tokensRemaining,
            tokensResetAt: tokensResetAt,
            dailyRequestsLimit: dailyRequestsLimit,
            dailyRequestsRemaining: dailyRequestsLimit,
            dailyRequestsResetAt: dailyRequestsResetAt,
            isDailyQuotaExhausted: false,
            cooldownUntil: cooldownUntil,
            isRateLimited429: isRateLimited429,
            failoverCount: failoverCount,
            source: source
        )
    }
}
