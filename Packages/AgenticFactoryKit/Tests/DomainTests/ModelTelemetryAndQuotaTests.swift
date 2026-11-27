// ABOUTME: DomainTests/ModelTelemetryAndQuotaTests.swift
// ROLE: Юнит-тесты метаданных моделей LLM, суточной квоты RPD, снимков rate-limit и обратной совместимости Codable.
// BOUNDARIES: Тестирует исключительно чистые неизолированные типы Domain без UI и файловой системы.
// CONTEXT: Тестовый сьют DomainTests для проверки доменных структур телеметрии моделей, суточных квот RPD и лимитов провайдеров.

@testable import Domain
import Foundation
import Testing

@Suite("LLM Model Telemetry Metadata & Rate Limit Snapshot")
struct ModelTelemetryAndQuotaTests {
    @Test
    func `LLMModelTelemetryMetadata декодирует legacy JSON без rateLimitRequestsPerDay и вычисляет hasAnyConfiguredMetric`(
    ) throws {
        let emptyMetadata = LLMModelTelemetryMetadata()
        #expect(!emptyMetadata.hasAnyConfiguredMetric)

        let withDailyOnly = LLMModelTelemetryMetadata(rateLimitRequestsPerDay: 0)
        #expect(withDailyOnly.rateLimitRequestsPerDay == 1)
        #expect(withDailyOnly.hasAnyConfiguredMetric)

        let legacyJSON = """
        {
          "contextWindowTokens": 200000,
          "rateLimitRequestsPerMinute": 60
        }
        """
        let decodedLegacy = try JSONDecoder().decode(
            LLMModelTelemetryMetadata.self,
            from: Data(legacyJSON.utf8)
        )
        #expect(decodedLegacy.contextWindowTokens == 200_000)
        #expect(decodedLegacy.rateLimitRequestsPerMinute == 60)
        #expect(decodedLegacy.rateLimitTokensPerMinute == nil)
        #expect(decodedLegacy.rateLimitRequestsPerDay == nil)
        #expect(decodedLegacy.pricingPerMillionTokens == nil)
        #expect(decodedLegacy.hasAnyConfiguredMetric)

        let full = LLMModelTelemetryMetadata(
            contextWindowTokens: 128_000,
            rateLimitRequestsPerMinute: 40,
            rateLimitTokensPerMinute: 120_000,
            rateLimitRequestsPerDay: 500,
            pricingPerMillionTokens: LLMModelTokenPricing(
                uncachedInputUSD: 1.5,
                cacheReadInputUSD: 0.15,
                cacheCreationInputUSD: 2.0,
                outputUSD: 6.0
            )
        )
        let roundTripData = try JSONEncoder().encode(full)
        let roundTrip = try JSONDecoder().decode(LLMModelTelemetryMetadata.self, from: roundTripData)
        #expect(roundTrip == full)
        #expect(roundTrip.rateLimitRequestsPerDay == 500)
        #expect(roundTrip.hasAnyConfiguredMetric)
    }

    @Test
    func `LLMProviderRateLimitSnapshot сохраняет суточные поля RPD и нормализует границы`() {
        let resetAt = Date(timeIntervalSince1970: 1_800_000_000)
        let snapshot = LLMProviderRateLimitSnapshot(
            modelKey: "openai::gpt-5",
            requestsLimit: 50,
            requestsRemaining: 42,
            dailyRequestsLimit: 0,
            dailyRequestsRemaining: -5,
            dailyRequestsResetAt: resetAt,
            isDailyQuotaExhausted: true,
            source: .localThrottleWindow
        )

        #expect(snapshot.dailyRequestsLimit == 1)
        #expect(snapshot.dailyRequestsRemaining == 0)
        #expect(snapshot.dailyRequestsResetAt == resetAt)
        #expect(snapshot.isDailyQuotaExhausted)

        let defaultSnapshot = LLMProviderRateLimitSnapshot(
            modelKey: "openai::gpt-5",
            source: .sessionShareFallback
        )
        #expect(defaultSnapshot.dailyRequestsLimit == nil)
        #expect(defaultSnapshot.dailyRequestsRemaining == nil)
        #expect(defaultSnapshot.dailyRequestsResetAt == nil)
        #expect(!defaultSnapshot.isDailyQuotaExhausted)
    }

    @Test
    func `mergingIncomingUpdate сохраняет приоритет .providerHTTPHeaders поверх .localThrottleWindow`() {
        let httpReset = Date(timeIntervalSince1970: 1_800_000_060)
        let dailyReset = Date(timeIntervalSince1970: 1_800_086_400)
        let cooldown = Date(timeIntervalSince1970: 1_800_000_030)

        let httpSnapshot = LLMProviderRateLimitSnapshot(
            modelKey: "openai::gpt-5",
            updatedAt: Date(timeIntervalSince1970: 1_800_000_000),
            requestsLimit: 500, requestsRemaining: 420, requestsResetAt: httpReset,
            tokensLimit: 200_000, tokensRemaining: 150_000, tokensResetAt: httpReset,
            failoverCount: 1, source: .providerHTTPHeaders
        )
        let localUpdate = LLMProviderRateLimitSnapshot(
            modelKey: "openai::gpt-5",
            updatedAt: Date(timeIntervalSince1970: 1_800_000_005),
            requestsLimit: 12, requestsRemaining: 10,
            tokensLimit: 24000, tokensRemaining: 20000,
            dailyRequestsLimit: 100, dailyRequestsRemaining: 95, dailyRequestsResetAt: dailyReset,
            isDailyQuotaExhausted: false, cooldownUntil: cooldown, isRateLimited429: true,
            failoverCount: 2, source: .localThrottleWindow
        )

        let merged = httpSnapshot.mergingIncomingUpdate(localUpdate)
        #expect(merged.source == .providerHTTPHeaders)
        #expect(merged.requestsLimit == 500)
        #expect(merged.requestsRemaining == 420)
        #expect(merged.requestsResetAt == httpReset)
        #expect(merged.tokensLimit == 200_000)
        #expect(merged.tokensRemaining == 150_000)
        #expect(merged.tokensResetAt == httpReset)
        #expect(merged.dailyRequestsLimit == 100)
        #expect(merged.dailyRequestsRemaining == 95)
        #expect(merged.dailyRequestsResetAt == dailyReset)
        #expect(!merged.isDailyQuotaExhausted)
        #expect(merged.cooldownUntil == cooldown)
        #expect(merged.isRateLimited429)
        #expect(merged.failoverCount == 2)
    }

    @Test
    func `mergingIncomingUpdate при входящем HTTP сохраняет локальный RPD и очищает его при удалении`() {
        let dailyReset = Date(timeIntervalSince1970: 1_800_086_400)
        let existing = LLMProviderRateLimitSnapshot(
            modelKey: "openai::gpt-5",
            updatedAt: Date(timeIntervalSince1970: 1_800_000_005),
            requestsLimit: 500, requestsRemaining: 420,
            tokensLimit: 200_000, tokensRemaining: 150_000,
            dailyRequestsLimit: 100, dailyRequestsRemaining: 95, dailyRequestsResetAt: dailyReset,
            failoverCount: 2, source: .providerHTTPHeaders
        )
        let nextHTTP = LLMProviderRateLimitSnapshot(
            modelKey: "openai::gpt-5",
            updatedAt: Date(timeIntervalSince1970: 1_800_000_010),
            requestsLimit: 500, requestsRemaining: 419,
            tokensLimit: 200_000, tokensRemaining: 148_000,
            source: .providerHTTPHeaders
        )

        let mergedHTTP = existing.mergingIncomingUpdate(nextHTTP)
        #expect(mergedHTTP.source == .providerHTTPHeaders)
        #expect(mergedHTTP.requestsRemaining == 419)
        #expect(mergedHTTP.tokensRemaining == 148_000)
        #expect(mergedHTTP.dailyRequestsLimit == 100)
        #expect(mergedHTTP.dailyRequestsRemaining == 95)
        #expect(mergedHTTP.dailyRequestsResetAt == dailyReset)
        #expect(mergedHTTP.failoverCount == 2)

        let clearedLocalRPD = LLMProviderRateLimitSnapshot(
            modelKey: "openai::gpt-5",
            updatedAt: Date(timeIntervalSince1970: 1_800_000_020),
            isDailyQuotaExhausted: false, source: .localThrottleWindow
        )
        let afterRPDClear = mergedHTTP.mergingIncomingUpdate(clearedLocalRPD)
        #expect(afterRPDClear.source == .providerHTTPHeaders)
        #expect(afterRPDClear.requestsRemaining == 419)
        #expect(afterRPDClear.dailyRequestsLimit == nil)
        #expect(afterRPDClear.dailyRequestsRemaining == nil)
        #expect(!afterRPDClear.isDailyQuotaExhausted)
    }
}
