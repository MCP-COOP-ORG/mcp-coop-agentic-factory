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
}
