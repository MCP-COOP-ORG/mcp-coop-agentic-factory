// ABOUTME: PresentationStateTests/PipelineQuickMetricsTests.swift
// ROLE: Юнит-тесты проекции быстрых числовых метрик PipelineModelQuickMetrics и статуса фолбэка слотов Pipeline.
// BOUNDARIES: Проверяет PresentationState без SwiftUI/UI и файлового ввода-вывода.
// CONTEXT: Верифицирует узкое горлышко квот, честный фолбэк без заглушек, приоритет кулдауна/фолбэка и строку поповера.

@testable import Domain
import Foundation
@testable import PresentationState
import Testing

@Suite("Pipeline Model Quick Metrics Projections")
@MainActor
struct PipelineQuickMetricsTests {
    private struct StepFixture {
        let actor: AgentActorTag
        let stepIndex: Int
        let inputTokens: Int
        let outputTokens: Int
        let cacheReadTokens: Int
        let timestamp: Date
        let wasFailoverAttempt: Bool

        init(
            actor: AgentActorTag = .defaultRoot,
            stepIndex: Int = 1,
            inputTokens: Int,
            outputTokens: Int = 1000,
            cacheReadTokens: Int = 0,
            timestamp: Date = Date(timeIntervalSince1970: 1_764_200_000),
            wasFailoverAttempt: Bool = false
        ) {
            self.actor = actor
            self.stepIndex = stepIndex
            self.inputTokens = inputTokens
            self.outputTokens = outputTokens
            self.cacheReadTokens = cacheReadTokens
            self.timestamp = timestamp
            self.wasFailoverAttempt = wasFailoverAttempt
        }
    }

    @Test
    func `Combines bottleneck quota, context window, and cache hit into one compact monospace line`() {
        let model = makeModel(
            provider: "anthropic",
            modelID: "claude-sonnet-4-5",
            metadata: LLMModelTelemetryMetadata(
                contextWindowTokens: 200_000,
                rateLimitRequestsPerMinute: 100,
                rateLimitRequestsPerDay: 1000
            )
        )
        let sessionID = UUID()
        let step = makeStep(
            for: model,
            sessionID: sessionID,
            fixture: StepFixture(inputTokens: 42000, cacheReadTokens: 35280)
        )
        let store = OrchestrationStore(activeSessionID: sessionID, initialSnapshot: .empty)
        store.applyTelemetry(
            AgentSessionTelemetrySnapshot.rebuilding(sessionID: sessionID, agentActor: .defaultRoot, from: [step])
        )
        store.applyModelRateLimit(
            LLMProviderRateLimitSnapshot(
                modelKey: modelKey(for: model),
                requestsLimit: 100,
                requestsRemaining: 100,
                dailyRequestsLimit: 1000,
                dailyRequestsRemaining: 999,
                source: .localThrottleWindow
            )
        )

        let metrics = store.pipelineModelQuickMetrics(for: model)
        #expect(metrics.compactMetricsLine == "999/1K RPD · 42K/200K · 84%")
        #expect(metrics.popoverStatusText == "999/1K RPD")
        #expect(metrics.isFallbackActive == false)
        #expect(metrics.cooldownRemainingSeconds == nil)
        #expect(metrics.quotaHealth == .healthy)
    }

    @Test
    func `Formats RPM and TPM bottlenecks cleanly using compact count without trailing zeroes`() {
        let model = makeModel(
            provider: "openai",
            modelID: "gpt-5",
            metadata: LLMModelTelemetryMetadata(rateLimitRequestsPerMinute: 100, rateLimitTokensPerMinute: 30000)
        )
        let key = modelKey(for: model)
        let store = OrchestrationStore(activeSessionID: UUID(), initialSnapshot: .empty)

        store.applyModelRateLimit(
            LLMProviderRateLimitSnapshot(
                modelKey: key,
                requestsLimit: 100,
                requestsRemaining: 27,
                tokensLimit: 30000,
                tokensRemaining: 18000,
                source: .providerHTTPHeaders
            )
        )
        let rpmMetrics = store.pipelineModelQuickMetrics(for: model)
        #expect(rpmMetrics.compactMetricsLine == "27/100 RPM")
        #expect(rpmMetrics.popoverStatusText == "27/100 RPM")

        store.applyModelRateLimit(
            LLMProviderRateLimitSnapshot(
                modelKey: key,
                requestsLimit: 100,
                requestsRemaining: 90,
                tokensLimit: 30000,
                tokensRemaining: 18000,
                source: .providerHTTPHeaders
            )
        )
        let tpmMetrics = store.pipelineModelQuickMetrics(for: model)
        #expect(tpmMetrics.compactMetricsLine == "18K/30K TPM")
        #expect(tpmMetrics.popoverStatusText == "18K/30K TPM")
    }

    @Test
    func `Uses honest fallbacks when limits are unconfigured and returns nil on zero telemetry`() {
        let sessionID = UUID()
        let model = makeModel(provider: "gemini", modelID: "gemini-2.5-pro", metadata: nil)

        let store = OrchestrationStore(activeSessionID: sessionID, initialSnapshot: .empty)
        let emptyMetrics = store.pipelineModelQuickMetrics(for: model)
        #expect(emptyMetrics == .empty)
        #expect(emptyMetrics.compactMetricsLine == nil)
        #expect(emptyMetrics.popoverStatusText == nil)

        let uncachedStep = makeStep(
            for: model,
            sessionID: sessionID,
            fixture: StepFixture(inputTokens: 40000, outputTokens: 2000)
        )
        store.applyTelemetry(
            AgentSessionTelemetrySnapshot.rebuilding(
                sessionID: sessionID,
                agentActor: .defaultRoot,
                from: [uncachedStep]
            )
        )
        #expect(store.pipelineModelQuickMetrics(for: model).compactMetricsLine == "42K")
        #expect(store.pipelineModelQuickMetrics(for: model).popoverStatusText == nil)

        let cachedStep = makeStep(
            for: model,
            sessionID: sessionID,
            fixture: StepFixture(stepIndex: 2, inputTokens: 36000, outputTokens: 2000, cacheReadTokens: 33600)
        )
        store.applyTelemetry(
            AgentSessionTelemetrySnapshot.rebuilding(
                sessionID: sessionID,
                agentActor: .defaultRoot,
                from: [uncachedStep, cachedStep]
            )
        )
        // Aggregate: totalTokens = 80_000 (80K), cached/input = 33_600 / 76_000 = 44%
        #expect(store.pipelineModelQuickMetrics(for: model).compactMetricsLine == "80K · 44%")
    }

    @Test
    func `Prioritizes cooldown over quota and context in popover and detects active fallback`() {
        let now = Date(timeIntervalSince1970: 1_764_200_000)
        let model = makeModel(
            provider: "anthropic",
            modelID: "claude-opus-4-1",
            metadata: LLMModelTelemetryMetadata(contextWindowTokens: 200_000, rateLimitRequestsPerDay: 500)
        )
        let store = OrchestrationStore(activeSessionID: UUID(), initialSnapshot: .empty)

        store.applyModelRateLimit(
            LLMProviderRateLimitSnapshot(
                modelKey: modelKey(for: model),
                dailyRequestsLimit: 500,
                dailyRequestsRemaining: 0,
                isDailyQuotaExhausted: true,
                cooldownUntil: now.addingTimeInterval(15),
                isRateLimited429: true,
                failoverCount: 1,
                source: .providerHTTPHeaders
            )
        )

        let activeCooldown = store.pipelineModelQuickMetrics(for: model, referenceDate: now)
        #expect(activeCooldown.cooldownRemainingSeconds == 15)
        #expect(activeCooldown.popoverStatusText == "15s")
        #expect(activeCooldown.isFallbackActive == true)
        #expect(activeCooldown.quotaHealth == .critical)
        #expect(activeCooldown.compactMetricsLine == "0/500 RPD · 200K")

        let afterCooldown = store.pipelineModelQuickMetrics(for: model, referenceDate: now.addingTimeInterval(20))
        #expect(afterCooldown.cooldownRemainingSeconds == nil)
        #expect(afterCooldown.popoverStatusText == "0/500 RPD")
        #expect(afterCooldown.isFallbackActive == true)
        #expect(afterCooldown.quotaHealth == .critical)
    }

    @Test
    func `Shows context capacity in popover and tracks chronological multi-agent steps and slot failover`() {
        let sessionID = UUID()
        let baseDate = Date(timeIntervalSince1970: 1_764_200_000)
        let model = makeModel(
            provider: "openrouter",
            modelID: "deepseek-r1",
            metadata: LLMModelTelemetryMetadata(contextWindowTokens: 128_000)
        )
        let store = OrchestrationStore(activeSessionID: sessionID, initialSnapshot: .empty)

        let initialMetrics = store.pipelineModelQuickMetrics(for: model, referenceDate: baseDate)
        #expect(initialMetrics.compactMetricsLine == "128K")
        #expect(initialMetrics.popoverStatusText == "128K")
        #expect(store.isSlotLatestStepFailover(for: .thinking) == false)

        let earlierMain = makeStep(
            for: model,
            sessionID: sessionID,
            fixture: StepFixture(inputTokens: 20000, timestamp: baseDate)
        )
        let laterMainFailover = makeStep(
            for: model,
            sessionID: sessionID,
            fixture: StepFixture(
                stepIndex: 2,
                inputTokens: 32000,
                timestamp: baseDate.addingTimeInterval(5),
                wasFailoverAttempt: true
            )
        )
        let latestSubagent = makeStep(
            for: model,
            sessionID: sessionID,
            fixture: StepFixture(
                actor: AgentInstanceID(roleSlug: "explorer"),
                inputTokens: 64000,
                timestamp: baseDate.addingTimeInterval(12)
            )
        )
        store.applyTelemetry(
            AgentSessionTelemetrySnapshot.rebuilding(
                sessionID: sessionID,
                agentActor: .defaultRoot,
                from: [earlierMain, laterMainFailover]
            )
        )
        store.applyTelemetry(
            AgentSessionTelemetrySnapshot.rebuilding(
                sessionID: sessionID,
                agentActor: AgentInstanceID(roleSlug: "explorer"),
                from: [latestSubagent]
            )
        )

        let multiAgentMetrics = store.pipelineModelQuickMetrics(for: model, referenceDate: baseDate)
        #expect(multiAgentMetrics.compactMetricsLine == "64K/128K")
        #expect(multiAgentMetrics.popoverStatusText == "128K")
        #expect(store.isSlotLatestStepFailover(for: .thinking) == true)
    }

    @Test
    func `Batch stepsByModelKey matches single-model quick metrics across multi-agent steps and models`() {
        let sessionID = UUID()
        let baseDate = Date(timeIntervalSince1970: 1_764_200_000)
        let modelA = makeModel(
            provider: "anthropic", modelID: "claude-sonnet-4-5",
            metadata: LLMModelTelemetryMetadata(contextWindowTokens: 200_000, rateLimitRequestsPerDay: 500)
        )
        let modelB = makeModel(
            provider: "openai", modelID: "gpt-5",
            metadata: LLMModelTelemetryMetadata(contextWindowTokens: 128_000, rateLimitRequestsPerMinute: 60)
        )
        let modelUnused = makeModel(provider: "google", modelID: "gemini-2.5-flash", metadata: nil)

        let store = OrchestrationStore(activeSessionID: sessionID, initialSnapshot: .empty)
        let mainSteps = [
            makeStep(for: modelA, sessionID: sessionID, fixture: StepFixture(
                stepIndex: 1, inputTokens: 10000, timestamp: baseDate
            )),
            makeStep(for: modelB, sessionID: sessionID, fixture: StepFixture(
                stepIndex: 2, inputTokens: 24000, timestamp: baseDate.addingTimeInterval(3)
            ))
        ]
        let subSteps = [
            makeStep(for: modelA, sessionID: sessionID, fixture: StepFixture(
                actor: AgentInstanceID(roleSlug: "explorer"), stepIndex: 1, inputTokens: 45000, cacheReadTokens: 22500,
                timestamp: baseDate.addingTimeInterval(10), wasFailoverAttempt: true
            ))
        ]
        store.applyTelemetry(AgentSessionTelemetrySnapshot.rebuilding(
            sessionID: sessionID, agentActor: .defaultRoot, from: mainSteps
        ))
        store.applyTelemetry(AgentSessionTelemetrySnapshot.rebuilding(
            sessionID: sessionID, agentActor: AgentInstanceID(roleSlug: "explorer"), from: subSteps
        ))

        let pregrouped = store.pipelineStepsByModelKey()
        for model in [modelA, modelB, modelUnused] {
            let batchMetrics = store.pipelineModelQuickMetrics(
                for: model, pregroupedSteps: pregrouped, referenceDate: baseDate
            )
            let singleMetrics = store.pipelineModelQuickMetrics(for: model, referenceDate: baseDate)
            #expect(batchMetrics == singleMetrics)
        }
        #expect(store.pipelineModelQuickMetrics(for: modelA, pregroupedSteps: pregrouped).isFallbackActive == true)
        #expect(store.pipelineModelQuickMetrics(for: modelA, pregroupedSteps: pregrouped)
            .compactMetricsLine == "500/500 RPD · 45K/200K · 41%")
    }

    // MARK: - Fixtures

    private func modelKey(for model: LLMModelDescriptor) -> String {
        LLMModelCapabilitiesTokens.makeModelKey(provider: model.provider, modelID: model.modelIdentifier)
    }

    private func makeModel(
        provider: String,
        modelID: String,
        metadata: LLMModelTelemetryMetadata?
    ) -> LLMModelDescriptor {
        LLMModelDescriptor(
            id: UUID(),
            title: modelID,
            provider: provider,
            modelIdentifier: modelID,
            recommendedTag: .thinking,
            isDefault: false,
            telemetryMetadata: metadata
        )
    }

    private func makeStep(
        for model: LLMModelDescriptor,
        sessionID: UUID,
        fixture: StepFixture
    ) -> AgentTelemetryStepRecord {
        AgentTelemetryStepRecord(
            timestamp: fixture.timestamp,
            projectName: "test",
            sessionID: sessionID,
            turnID: UUID(),
            turnIndex: 1,
            promptPreview: "Prompt",
            stepIndex: fixture.stepIndex,
            agentActor: fixture.actor,
            engineeringMode: .loop,
            moduleKind: .thinking,
            providerKind: model.provider,
            modelID: model.modelIdentifier,
            modelDisplayName: model.title,
            usage: LLMTokenUsage(
                inputTokens: fixture.inputTokens,
                outputTokens: fixture.outputTokens,
                cacheReadInputTokens: fixture.cacheReadTokens
            ),
            systemPromptTokens: 200,
            declaredToolCount: 2,
            toolCallsEmittedCount: 1,
            ttftMilliseconds: 180,
            durationMilliseconds: 900,
            finishStatus: .completed,
            wasFailoverAttempt: fixture.wasFailoverAttempt
        )
    }
}
