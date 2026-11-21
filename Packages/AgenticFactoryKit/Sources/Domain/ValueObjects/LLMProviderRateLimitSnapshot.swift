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
}
