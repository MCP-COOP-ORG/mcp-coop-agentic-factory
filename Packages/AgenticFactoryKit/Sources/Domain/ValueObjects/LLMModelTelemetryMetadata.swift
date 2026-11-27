// ABOUTME: Domain/ValueObjects/LLMModelTelemetryMetadata.swift
// ROLE: Доменные структуры тарифов и опциональных метаданных квот/контекста модели LLM.
// BOUNDARIES: Чистая доменная модель без захардкоженных таблиц тарифов, угадывания по префиксам, сетевых вызовов и UI.
// CONTEXT: Единый источник истины для честного расчёта стоимости токенов и экономии серверного кэша при заданных метаданных модели.

import Foundation

/// Типизированные константы расчёта стоимости и ключей моделей.
package enum LLMModelCapabilitiesTokens: Sendable {
    package static let tokensPerMillion: Double = 1_000_000.0
    package static let modelKeySeparator = "::"

    package static func normalizeModelKey(_ rawKey: String) -> String {
        rawKey.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    package static func makeModelKey(provider: String, modelID: String) -> String {
        let normalizedProvider = normalizeModelKey(provider)
        let normalizedModel = normalizeModelKey(modelID)
        return "\(normalizedProvider)\(modelKeySeparator)\(normalizedModel)"
    }
}

/// Тарифы модели LLM в USD за 1 миллион токенов.
package struct LLMModelTokenPricing: Sendable, Equatable, Hashable, Codable {
    package let uncachedInputUSD: Double
    package let cacheReadInputUSD: Double
    package let cacheCreationInputUSD: Double
    package let outputUSD: Double
    package let reasoningOutputUSD: Double?

    package init(
        uncachedInputUSD: Double,
        cacheReadInputUSD: Double,
        cacheCreationInputUSD: Double,
        outputUSD: Double,
        reasoningOutputUSD: Double? = nil
    ) {
        self.uncachedInputUSD = max(0, uncachedInputUSD)
        self.cacheReadInputUSD = max(0, cacheReadInputUSD)
        self.cacheCreationInputUSD = max(0, cacheCreationInputUSD)
        self.outputUSD = max(0, outputUSD)
        self.reasoningOutputUSD = reasoningOutputUSD.map { max(0, $0) }
    }

    /// Детерминированно оценивает стоимость расхода токенов в USD.
    package func estimateCostUSD(for usage: LLMTokenUsage) -> Double {
        let divisor = LLMModelCapabilitiesTokens.tokensPerMillion
        let uncachedCost = (Double(usage.uncachedInputTokens) / divisor) * uncachedInputUSD
        let cacheReadCost = (Double(usage.cacheReadInputTokens) / divisor) * cacheReadInputUSD
        let cacheCreationCost = (Double(usage.cacheCreationInputTokens) / divisor) * cacheCreationInputUSD

        let nonReasoningOutputTokens = max(0, usage.outputTokens - usage.reasoningOutputTokens)
        let standardOutputCost = (Double(nonReasoningOutputTokens) / divisor) * outputUSD
        let reasoningRate = reasoningOutputUSD ?? outputUSD
        let reasoningCost = (Double(usage.reasoningOutputTokens) / divisor) * reasoningRate

        return uncachedCost + cacheReadCost + cacheCreationCost + standardOutputCost + reasoningCost
    }

    /// Оценивает реальную экономию в USD от серверного кэша (`cacheReadInputTokens`).
    package func estimateCacheSavingsUSD(for usage: LLMTokenUsage) -> Double {
        let divisor = LLMModelCapabilitiesTokens.tokensPerMillion
        let serverReadDeltaPerToken = max(0, uncachedInputUSD - cacheReadInputUSD)
        return (Double(usage.cacheReadInputTokens) / divisor) * serverReadDeltaPerToken
    }
}

/// Опциональные телеметрические метаданные модели (размер контекстного окна, квоты, тарифы).
package struct LLMModelTelemetryMetadata: Codable, Sendable, Equatable, Hashable {
    package var contextWindowTokens: Int?
    package var rateLimitRequestsPerMinute: Int?
    package var rateLimitTokensPerMinute: Int?
    package var rateLimitRequestsPerDay: Int?
    package var pricingPerMillionTokens: LLMModelTokenPricing?

    private enum CodingKeys: String, CodingKey {
        case contextWindowTokens
        case rateLimitRequestsPerMinute
        case rateLimitTokensPerMinute
        case rateLimitRequestsPerDay
        case pricingPerMillionTokens
    }

    package init(
        contextWindowTokens: Int? = nil,
        rateLimitRequestsPerMinute: Int? = nil,
        rateLimitTokensPerMinute: Int? = nil,
        rateLimitRequestsPerDay: Int? = nil,
        pricingPerMillionTokens: LLMModelTokenPricing? = nil
    ) {
        self.contextWindowTokens = contextWindowTokens.map { max(1, $0) }
        self.rateLimitRequestsPerMinute = rateLimitRequestsPerMinute.map { max(1, $0) }
        self.rateLimitTokensPerMinute = rateLimitTokensPerMinute.map { max(1, $0) }
        self.rateLimitRequestsPerDay = rateLimitRequestsPerDay.map { max(1, $0) }
        self.pricingPerMillionTokens = pricingPerMillionTokens
    }

    package init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.contextWindowTokens = try container.decodeIfPresent(Int.self, forKey: .contextWindowTokens)
            .map { max(1, $0) }
        self.rateLimitRequestsPerMinute = try container.decodeIfPresent(Int.self, forKey: .rateLimitRequestsPerMinute)
            .map { max(1, $0) }
        self.rateLimitTokensPerMinute = try container.decodeIfPresent(Int.self, forKey: .rateLimitTokensPerMinute)
            .map { max(1, $0) }
        self.rateLimitRequestsPerDay = try container.decodeIfPresent(Int.self, forKey: .rateLimitRequestsPerDay)
            .map { max(1, $0) }
        self.pricingPerMillionTokens = try container.decodeIfPresent(
            LLMModelTokenPricing.self,
            forKey: .pricingPerMillionTokens
        )
    }

    /// Истина, если задано хотя бы одно поле телеметрии, квот или тарифов модели.
    package var hasAnyConfiguredMetric: Bool {
        contextWindowTokens != nil
            || rateLimitRequestsPerMinute != nil
            || rateLimitTokensPerMinute != nil
            || rateLimitRequestsPerDay != nil
            || pricingPerMillionTokens != nil
    }
}
