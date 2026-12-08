// ABOUTME: PresentationStateTests/TelemetryQuotaRingsProjectionTests.swift
// ROLE: Юнит-тесты адаптивных 2–3 колец моделей, выбора узкого горлышка (RPM/TPM/RPD) и 3-барной разбивки квот.
// BOUNDARIES: Тестирует исключительно чистую проекцию TelemetryObservatoryProjectionEngine без UI и файлового I/O.
// CONTEXT: Гарантирует корректный выбор минимального остатка квот, отсутствие дублирования Context Window и честный Reset RPD.

@testable import Domain
import Foundation
@testable import PresentationState
import Testing

@Suite("Telemetry Adaptive Quota Rings & Breakdown Projections")
struct TelemetryQuotaRingsProjectionTests {
    @Test
    func `Picks tightest bottleneck across HTTP RPM, TPM, and daily RPD for outer ring`() throws {
        let model = makeGeminiModel()
        let key = LLMModelCapabilitiesTokens.makeModelKey(provider: model.provider, modelID: model.modelIdentifier)
        let resetAt = Date(timeIntervalSince1970: 1_764_288_000)

        let rpdCard = try #require(projectBottleneckCard(
            model,
            rateLimit: LLMProviderRateLimitSnapshot(
                modelKey: key, requestsLimit: 50, requestsRemaining: 45,
                tokensLimit: 100_000, tokensRemaining: 80000,
                dailyRequestsLimit: 100, dailyRequestsRemaining: 10, dailyRequestsResetAt: resetAt,
                source: .providerHTTPHeaders
            )
        ))
        #expect(abs(rpdCard.outerRingRatio - 0.10) < 0.0001)
        #expect(rpdCard.outerRingHealth == .critical)
        #expect(rpdCard.outerRingSource == .localThrottleWindow)
        #expect(rpdCard.outerRingDetailLabel == "10 / 100 RPD")

        let tpmCard = try #require(projectBottleneckCard(
            model,
            rateLimit: LLMProviderRateLimitSnapshot(
                modelKey: key, requestsLimit: 60, requestsRemaining: 30,
                tokensLimit: 100_000, tokensRemaining: 10000,
                dailyRequestsLimit: 100, dailyRequestsRemaining: 90,
                source: .localThrottleWindow
            )
        ))
        #expect(abs(tpmCard.outerRingRatio - 0.10) < 0.0001)
        #expect(tpmCard.outerRingDetailLabel == "10K / 100K TPM")

        let rpmCard = try #require(projectBottleneckCard(
            model,
            rateLimit: LLMProviderRateLimitSnapshot(
                modelKey: key, requestsLimit: 50, requestsRemaining: 10,
                tokensLimit: 100_000, tokensRemaining: 90000,
                dailyRequestsLimit: 100, dailyRequestsRemaining: 80,
                source: .providerHTTPHeaders
            )
        ))
        #expect(abs(rpmCard.outerRingRatio - 0.20) < 0.0001)
        #expect(rpmCard.outerRingHealth == .warning)
        #expect(rpmCard.outerRingSource == .providerHTTPHeaders)
        #expect(rpmCard.outerRingDetailLabel == "10 / 50 RPM")
    }

    @Test
    func `Adapts between 2 and 3 concentric rings and avoids duplicating Context Window`() throws {
        let modelWithBoth = makeSonnetVariant(contextWindow: 200_000, rpm: 100, rpd: 1000)
        let sessionID = UUID()
        let step = makeStep(for: modelWithBoth, sessionID: sessionID, input: 50000, output: 1000, cached: 25000)

        // Квота + Context Window -> 3 кольца (среднее кольцо показывает 75% остатка контекста)
        let threeRingCard = try #require(
            projectSingleModel(modelWithBoth, rateLimit: nil, sessionID: sessionID, steps: [step]).modelRings.first
        )
        #expect(threeRingCard.outerRingSource == .localThrottleWindow)
        #expect(threeRingCard.outerRingDetailLabel == "100 / 100 RPM")
        let middleRatio = try #require(threeRingCard.middleRingRatio)
        #expect(abs(middleRatio - 0.75) < 0.0001)
        #expect(threeRingCard.middleRingHealth == .healthy)
        #expect(threeRingCard.quotaBreakdown.rpm?.formattedUsedLimit == "0 / 100")
        #expect(threeRingCard.quotaBreakdown.rpd?.formattedUsedLimit == "0 / 1K")
        #expect(threeRingCard.quotaBreakdown.contextWindow?.formattedUsedLimit == "50K / 200K")
        #expect(threeRingCard.quotaBreakdown.canResetDailyQuota == false)

        // Только Context Window без квот -> 2 кольца (middleRingRatio == nil, нет дубля контекста)
        let contextOnly = makeSonnetVariant(contextWindow: 200_000, rpm: nil, rpd: nil)
        let contextCard = try #require(
            projectSingleModel(contextOnly, rateLimit: nil, sessionID: sessionID, steps: [step]).modelRings.first
        )
        #expect(contextCard.outerRingSource == .contextWindowMetadata)
        #expect(contextCard.middleRingRatio == nil)
        #expect(contextCard.middleRingHealth == nil)
        #expect(contextCard.quotaBreakdown.contextWindow?.formattedUsedLimit == "50K / 200K")

        // Только квоты без Context Window -> 2 кольца (middleRingRatio == nil)
        let quotaOnly = makeSonnetVariant(contextWindow: nil, rpm: 60, rpd: nil)
        let quotaCard = try #require(
            projectSingleModel(quotaOnly, rateLimit: nil, sessionID: sessionID, steps: [step]).modelRings.first
        )
        #expect(quotaCard.outerRingSource == .localThrottleWindow)
        #expect(quotaCard.middleRingRatio == nil)
        #expect(quotaCard.middleRingHealth == nil)
    }

    @Test
    func `Computes quota bar health thresholds, formatted counts, and canResetDailyQuota`() throws {
        let model = makeBreakdownFixtureModel()
        let key = LLMModelCapabilitiesTokens.makeModelKey(provider: model.provider, modelID: model.modelIdentifier)
        let resetAt = Date(timeIntervalSince1970: 1_764_288_000)
        let snapshotRateLimit = LLMProviderRateLimitSnapshot(
            modelKey: key,
            requestsLimit: 50, requestsRemaining: 25,
            tokensLimit: 200_000, tokensRemaining: 40000,
            dailyRequestsLimit: 1000, dailyRequestsRemaining: 0,
            dailyRequestsResetAt: resetAt, isDailyQuotaExhausted: true,
            source: .localThrottleWindow
        )
        let sessionID = UUID()
        let step = makeStep(for: model, sessionID: sessionID, input: 110_000, output: 2000, cached: 55000)

        let breakdown = try #require(
            projectSingleModel(model, rateLimit: snapshotRateLimit, sessionID: sessionID, steps: [step])
                .modelRings.first?.quotaBreakdown
        )

        #expect(breakdown.rpm?.used == 25)
        #expect(breakdown.rpm?.health == .healthy)
        #expect(breakdown.rpm?.formattedUsedLimit == "25 / 50")
        // 160K / 200K = 80% использовано -> .warning
        #expect(breakdown.tpm?.used == 160_000)
        #expect(breakdown.tpm?.health == .warning)
        #expect(breakdown.tpm?.formattedUsedLimit == "160K / 200K")
        // 1000 / 1000 = 100% использовано -> .critical
        #expect(breakdown.rpd?.used == 1000)
        #expect(breakdown.rpd?.health == .critical)
        #expect(breakdown.rpd?.formattedUsedLimit == "1K / 1K")
        #expect(breakdown.canResetDailyQuota == true)
        #expect(breakdown.dailyResetAt == resetAt)
        // 110K / 128K ≈ 85.9% использовано -> .warning
        #expect(breakdown.contextWindow?.health == .warning)
        #expect(breakdown.contextWindow?.formattedUsedLimit == "110K / 128K")
        #expect(breakdown.cacheHitPercentage == 50)
        #expect(breakdown.estimatedCostUSD != nil)
    }

    @Test
    func `Respects providerHTTPHeaders over edited metadata, recalculates local limits from metadata, and drops removed RPD`(
    ) throws {
        let model = makeSonnetVariant(contextWindow: 200_000, rpm: 200, rpd: nil)
        let key = LLMModelCapabilitiesTokens.makeModelKey(provider: model.provider, modelID: model.modelIdentifier)

        // При source == .providerHTTPHeaders приоритет всегда у живых HTTP-лимитов, а удалённый RPD (nil) не залипает
        let httpWithStaleRPD = LLMProviderRateLimitSnapshot(
            modelKey: key,
            requestsLimit: 50,
            requestsRemaining: 25,
            dailyRequestsLimit: 100,
            dailyRequestsRemaining: 0,
            isDailyQuotaExhausted: true,
            source: .providerHTTPHeaders
        )
        let httpCard = try #require(projectBottleneckCard(model, rateLimit: httpWithStaleRPD))
        #expect(httpCard.outerRingSource == .providerHTTPHeaders)
        #expect(httpCard.outerRingDetailLabel == "25 / 50 RPM")
        #expect(httpCard.quotaBreakdown.rpd == nil)
        #expect(httpCard.quotaBreakdown.canResetDailyQuota == false)

        // При source == .localThrottleWindow используется обновлённый metaLimit (used = 100 - 85 = 15; rem = 200 - 15 =
        // 185)
        let localSnapshot = LLMProviderRateLimitSnapshot(
            modelKey: key,
            requestsLimit: 100,
            requestsRemaining: 85,
            dailyRequestsLimit: 500,
            dailyRequestsRemaining: 400,
            isDailyQuotaExhausted: false,
            source: .localThrottleWindow
        )
        let localCard = try #require(projectBottleneckCard(model, rateLimit: localSnapshot))
        #expect(localCard.outerRingSource == .localThrottleWindow)
        #expect(localCard.outerRingDetailLabel == "185 / 200 RPM")
        #expect(localCard.quotaBreakdown.rpd == nil)

        // Для contextWindowMetadata форматирование унифицировано через formatCompactCount (200K, без .0)
        let contextOnlyModel = makeSonnetVariant(contextWindow: 200_000, rpm: nil, rpd: nil)
        let sessionID = UUID()
        let step = makeStep(for: contextOnlyModel, sessionID: sessionID, input: 50000, output: 1000, cached: 0)
        let contextCard = try #require(
            projectSingleModel(contextOnlyModel, rateLimit: nil, sessionID: sessionID, steps: [step]).modelRings.first
        )
        #expect(contextCard.outerRingSource == .contextWindowMetadata)
        #expect(contextCard.outerRingDetailLabel == "150K / 200K ctx")
    }

    private func projectBottleneckCard(
        _ model: LLMModelDescriptor,
        rateLimit: LLMProviderRateLimitSnapshot
    ) -> TelemetryModelRingCardProjection? {
        projectSingleModel(model, rateLimit: rateLimit, steps: []).modelRings.first
    }

    private func makeGeminiModel() -> LLMModelDescriptor {
        LLMModelDescriptor(
            title: "Gemini Flash",
            provider: "Google",
            modelIdentifier: "gemini-2.5-flash",
            telemetryMetadata: LLMModelTelemetryMetadata(
                contextWindowTokens: 1_000_000,
                rateLimitRequestsPerMinute: 60,
                rateLimitTokensPerMinute: 100_000,
                rateLimitRequestsPerDay: 100
            )
        )
    }

    private func makeBreakdownFixtureModel() -> LLMModelDescriptor {
        LLMModelDescriptor(
            title: "QuotaModel",
            provider: "OpenAI",
            modelIdentifier: "gpt-4.1",
            telemetryMetadata: LLMModelTelemetryMetadata(
                contextWindowTokens: 128_000,
                rateLimitRequestsPerMinute: 50,
                rateLimitTokensPerMinute: 200_000,
                rateLimitRequestsPerDay: 1000,
                pricingPerMillionTokens: LLMModelTokenPricing(
                    uncachedInputUSD: 2.0,
                    cacheReadInputUSD: 0.5,
                    cacheCreationInputUSD: 2.0,
                    outputUSD: 8.0
                )
            )
        )
    }

    private func projectSingleModel(
        _ model: LLMModelDescriptor,
        rateLimit: LLMProviderRateLimitSnapshot?,
        sessionID: UUID = UUID(),
        steps: [AgentTelemetryStepRecord]
    ) -> TelemetryObservatorySnapshot {
        let key = LLMModelCapabilitiesTokens.makeModelKey(provider: model.provider, modelID: model.modelIdentifier)
        let telemetry: [AgentActorTag: AgentSessionTelemetrySnapshot] = steps.isEmpty
            ? [:]
            : [.defaultRoot: AgentSessionTelemetrySnapshot.rebuilding(
                sessionID: sessionID,
                agentActor: .defaultRoot,
                from: steps
            )]
        let rateLimits = rateLimit.map { [key: $0] } ?? [:]

        return TelemetryObservatoryProjectionEngine.project(
            .init(
                telemetryByAgent: telemetry,
                boundModelsBySlot: [.thinking: model],
                allModels: [model],
                rateLimitsByModelKey: rateLimits,
                groupingMode: .byModel,
                selectedTurnID: nil,
                selectedModelKey: nil,
                undoRollbacksCount: 0
            )
        )
    }

    private func makeSonnetVariant(contextWindow: Int?, rpm: Int?, rpd: Int?) -> LLMModelDescriptor {
        LLMModelDescriptor(
            title: "Sonnet",
            provider: "Anthropic",
            modelIdentifier: "claude-sonnet-4",
            telemetryMetadata: LLMModelTelemetryMetadata(
                contextWindowTokens: contextWindow,
                rateLimitRequestsPerMinute: rpm,
                rateLimitRequestsPerDay: rpd
            )
        )
    }

    private func makeStep(
        for model: LLMModelDescriptor,
        sessionID: UUID,
        input: Int,
        output: Int,
        cached: Int
    ) -> AgentTelemetryStepRecord {
        AgentTelemetryStepRecord(
            projectName: "test",
            sessionID: sessionID,
            turnID: UUID(),
            turnIndex: 1,
            promptPreview: "Prompt",
            stepIndex: 1,
            agentActor: .defaultRoot,
            engineeringMode: .loop,
            moduleKind: .thinking,
            providerKind: model.provider,
            modelID: model.modelIdentifier,
            modelDisplayName: model.title,
            usage: LLMTokenUsage(inputTokens: input, outputTokens: output, cacheReadInputTokens: cached),
            systemPromptTokens: 200,
            declaredToolCount: 4,
            toolCallsEmittedCount: 1,
            ttftMilliseconds: 150,
            durationMilliseconds: 900,
            finishStatus: .completed
        )
    }
}
