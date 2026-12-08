// ABOUTME: EngineRuntimeTests/LLMRateLimitAndFailoverChainTests.swift
// ROLE: Модульные тесты троттлинга RPM/TPM, ротации цепочки моделей, 429-кулдауна и фолбэка с виртуальными часами (0мс реального сна).
// BOUNDARIES: Запрещены реальные вызовы Task.sleep и сетевые обращения; все задержки перехватываются инжектируемыми замыканиями.
// CONTEXT: Тестовый сьют EngineRuntimeTests пакета AgenticFactoryKit.

import CommonFoundation
import Domain
@testable import EngineRuntime
import Foundation
import Testing

private struct StubKeychainStore: LLMKeychainStoring {
    let keysByModelID: [UUID: String]

    func saveAPIKey(_ apiKey: String, forModelID modelID: UUID) throws {}
    func deleteAPIKey(forModelID modelID: UUID) throws {}

    func loadAPIKey(forModelID modelID: UUID) throws -> String? {
        keysByModelID[modelID]
    }
}

private struct ScriptedDecisionsClient: LLMDecisionsClientProtocol {
    let handler: @Sendable (LLMDecisionsRequest) async throws -> LLMDecisionsResponse

    func evaluateDecisions(request: LLMDecisionsRequest) async throws -> LLMDecisionsResponse {
        try await handler(request)
    }
}

@Suite("LLM Rate Limit Coordinator, DRY Failover Runner & DecisionsChainExecutor")
struct LLMRateLimitAndFailoverChainTests {
    private static let modelPrimary = LLMModelDescriptor(
        id: UUID(uuidString: "AAAAAAAA-0000-0000-0000-000000000001") ?? UUID(),
        title: "Gemini Decision Primary",
        provider: "Google Gemini",
        modelIdentifier: "gemini-decision-1",
        recommendedTag: .decision
    )

    private static let modelBackup = LLMModelDescriptor(
        id: UUID(uuidString: "BBBBBBBB-0000-0000-0000-000000000002") ?? UUID(),
        title: "OpenRouter Decision Backup",
        provider: "OpenRouter",
        modelIdentifier: "google/gemini-decision-1",
        recommendedTag: .decision
    )

    @Test
    func `Throttle coordinator enforces sliding RPM/TPM window, pacing, and chain rotation`() {
        let clockAnchor = ContinuousClock.now
        let offsetSeconds = MutexBox<Int>(0)
        let coordinator = LLMRateLimitThrottleCoordinator(
            maxRequestsPerMinute: 2,
            maxTokensPerMinute: 1000,
            minimumPacingMilliseconds: 1500,
            cooldownScheduleSeconds: [15, 30, 60],
            nowProvider: {
                clockAnchor.advanced(by: .seconds(offsetSeconds.value))
            }
        )

        let unlimitedWait = coordinator.acquireSlotAndReserve(
            for: Self.modelPrimary,
            estimatedInputTokens: 600,
            mode: .unlimited
        )
        #expect(unlimitedWait == .zero)
        #expect(coordinator.recordedEntriesCount(for: Self.modelPrimary) == 0)

        let firstWait = coordinator.acquireSlotAndReserve(
            for: Self.modelPrimary,
            estimatedInputTokens: 600,
            mode: .rateLimited
        )
        #expect(firstWait == .zero)

        // В пределах той же секунды действует межзапросный пейсинг (1.5s) и превышение TPM (600 + 600 > 1000)
        let tpmWait = coordinator.requiredWaitDuration(
            for: Self.modelPrimary,
            estimatedInputTokens: 600,
            mode: .rateLimited
        )
        #expect(tpmWait == .seconds(60))

        // Умная ротация поднимает свободную резервную модель на первое место без ожидания
        let rotated = coordinator.prioritizeChainForRateLimit(
            [Self.modelPrimary, Self.modelBackup],
            estimatedInputTokens: 600,
            mode: .rateLimited
        )
        #expect(rotated.prioritizedChain == [Self.modelBackup, Self.modelPrimary])
        #expect(rotated.rotatedFromThrottledModel == Self.modelPrimary)

        // После сдвига виртуального окна на 61 секунду квота первичной модели полностью очищается
        _ = offsetSeconds.swap(61)
        #expect(coordinator.recordedEntriesCount(for: Self.modelPrimary) == 0)
        #expect(
            coordinator.requiredWaitDuration(
                for: Self.modelPrimary,
                estimatedInputTokens: 600,
                mode: .rateLimited
            ) == .zero
        )
    }

    @Test
    func `LLMModelFailoverChainRunner performs stepped 429 cooldown retries with mock sleep and zero real delay`(
    ) async {
        let recordedSleeps = MutexBox<[Duration]>([])
        let recordedLogs = MutexBox<[AgentRuntimeLogRecord]>([])
        let attemptCounter = AtomicCounter(0)

        let coordinator = LLMRateLimitThrottleCoordinator(
            minimumPacingMilliseconds: 0,
            cooldownScheduleSeconds: [15, 30, 60]
        )
        let runner = LLMModelFailoverChainRunner(
            rateLimitCoordinator: coordinator,
            rateLimitMode: .rateLimited,
            sleepProvider: { duration in
                recordedSleeps.mutate { $0.append(duration) }
            }
        )

        let outcome = await runner.execute(
            actorTag: .defaultRoot,
            chain: [Self.modelPrimary],
            estimatedInputTokens: 200,
            onLogEmitted: { record in
                recordedLogs.mutate { $0.append(record) }
            },
            attemptOperation: { attempt in
                let count = attemptCounter.increment()
                if count <= 2 {
                    throw LLMRuntimeError.rateLimitedOrQuotaExhausted(statusCode: 429, message: "Quota burst")
                }
                return LLMChainAttemptSuccess(
                    value: "resolved_on_attempt_\(count)_retry_\(attempt.cooldownRetryAttempt)",
                    usage: LLMTokenUsage(inputTokens: 200, outputTokens: 20)
                )
            }
        )

        if case let .success(value, model, _, didFallback) = outcome {
            #expect(value == "resolved_on_attempt_3_retry_2")
            #expect(model == Self.modelPrimary)
            #expect(!didFallback)
        } else {
            Issue.record("Expected cooldown retry to succeed on attempt 3")
        }

        #expect(recordedSleeps.value == [.seconds(15), .seconds(30)])
        let resilienceLogs = recordedLogs.value.filter { $0.level == .info && $0.category == .llmResilience }
        #expect(resilienceLogs.count == 2)
        #expect(!recordedLogs.value.contains { $0.level == .success })
    }

    @Test
    func `DecisionsChainExecutor rotates throttled model, falls back on failure, and enforces timeout`() async {
        let keychain = StubKeychainStore(keysByModelID: [
            Self.modelPrimary.id: "key-primary",
            Self.modelBackup.id: "key-backup"
        ])
        let logs = MutexBox<[AgentRuntimeLogRecord]>([])
        let reports = MutexBox<[CognitiveStepTelemetryReport]>([])

        let fallbackClient = ScriptedDecisionsClient { req in
            if req.model.id == Self.modelPrimary.id {
                throw LLMRuntimeError.serverError(statusCode: 503, message: "Upstream overloaded")
            }
            return LLMDecisionsResponse(
                answers: ["verdict": .noul(probability: 0.91, confidence: 0.95)],
                usage: LLMTokenUsage(inputTokens: 140, outputTokens: 50, cacheReadInputTokens: 100)
            )
        }
        let executor = DecisionsChainExecutor(
            keychainStore: keychain,
            decisionsClient: fallbackClient,
            rateLimitMode: .rateLimited,
            sleepProvider: { _ in }
        )

        let outcome = await executor.evaluateWithFallback(
            actorTag: .defaultRoot,
            moduleKind: .decision,
            chain: [Self.modelPrimary, Self.modelBackup],
            inputText: "Evaluate command safety",
            questions: ["verdict": .noul(instructions: "Safe?")],
            onLogEmitted: { rec in logs.mutate { $0.append(rec) } },
            onStepTelemetryEmitted: { rep in reports.mutate { $0.append(rep) } }
        )

        if case let .success(response, winningModel, _) = outcome {
            #expect(winningModel == Self.modelBackup)
            #expect(response.usage.outputTokens == 0)
            #expect(response.usage.inputTokens == 140)
        } else {
            Issue.record("Expected fallback to backup model to succeed")
        }

        #expect(reports.value.count == 1)
        #expect(reports.value.first?.cacheAnalytics.cacheBustReason == .modelFallback)
        #expect(reports.value.first?.cacheAnalytics.windowState == .hot)
        #expect(logs.value.contains { $0.level == .info && $0.category == .llmResilience })

        await assertDecisionsTimeoutEnforced(keychain: keychain)
    }

    private func assertDecisionsTimeoutEnforced(keychain: StubKeychainStore) async {
        let slowClient = ScriptedDecisionsClient { _ in
            try await Task.sleep(for: .seconds(5))
            return LLMDecisionsResponse(answers: [:], usage: .zero)
        }
        let timeoutExecutor = DecisionsChainExecutor(
            keychainStore: keychain,
            decisionsClient: slowClient,
            sleepProvider: { _ in },
            timeoutSleepProvider: { _ in }
        )
        let timeoutOutcome = await timeoutExecutor.evaluateWithFallback(
            chain: [Self.modelPrimary],
            inputText: "Slow request",
            questions: ["verdict": .noul(instructions: "Safe?")],
            timeoutMilliseconds: 300
        )
        if case let .failure(errorMessage) = timeoutOutcome {
            #expect(errorMessage.contains(DecisionsChainExecutor.timeoutErrorMarker))
        } else {
            Issue.record("Expected timeout failure")
        }
    }

    @Test
    func `Cancelled pacing wait releases reserved slot and prevents snowballing delays`() async {
        let baseInstant = ContinuousClock.now
        let coordinator = LLMRateLimitThrottleCoordinator(
            maxRequestsPerMinute: 12,
            maxTokensPerMinute: 24000,
            minimumPacingMilliseconds: 0,
            nowProvider: { baseInstant }
        )
        _ = coordinator.acquireSlotAndReserve(for: Self.modelPrimary, estimatedInputTokens: 20000, mode: .rateLimited)
        let baselineEntries = coordinator.recordedEntriesCount(for: Self.modelPrimary)
        let baselineWait = coordinator.requiredWaitDuration(
            for: Self.modelPrimary,
            estimatedInputTokens: 10000,
            mode: .rateLimited
        )

        let runner = LLMModelFailoverChainRunner(
            rateLimitCoordinator: coordinator,
            rateLimitMode: .rateLimited,
            sleepProvider: { _ in throw CancellationError() }
        )

        for _ in 0 ..< 3 {
            let outcome: LLMChainExecutionOutcome<String> = await runner.execute(
                actorTag: .defaultRoot,
                chain: [Self.modelPrimary],
                estimatedInputTokens: 10000
            ) { _ in
                LLMChainAttemptSuccess(value: "unexpected", usage: .zero)
            }
            if case let .failure(_, isCancelled) = outcome {
                #expect(isCancelled == true)
            } else {
                Issue.record("Expected cancelled outcome")
            }
        }

        #expect(coordinator.recordedEntriesCount(for: Self.modelPrimary) == baselineEntries)
        let waitAfterCancels = coordinator.requiredWaitDuration(
            for: Self.modelPrimary,
            estimatedInputTokens: 10000,
            mode: .rateLimited
        )
        #expect(waitAfterCancels == baselineWait)
    }
}
