// ABOUTME: EngineRuntimeTests/PersonalQuotaAndDailyRPDTests.swift
// ROLE: Юнит-тесты персональных лимитов RPM/TPM при .unlimited, суточных квот RPD, авто-ротации и честного отказа без 429.
// BOUNDARIES: Запрещены реальные сетевые запросы, реальный sleep и запись в профиль ~/.mcp-coop.
// CONTEXT: Тестовый сьют EngineRuntimeTests для проверки соблюдения пользовательских квот моделей в харнессе.

import CommonFoundation
import Domain
@testable import EngineRuntime
import EngineSandbox
import Foundation
import Testing

@Suite("Personal Model Quotas & Daily RPD Enforcement Tests")
struct PersonalQuotaAndDailyRPDTests {
    private static func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("afkit-rpd-runtime-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static func makeModel(
        idSuffix: String,
        title: String,
        provider: String,
        modelIdentifier: String,
        metadata: LLMModelTelemetryMetadata? = nil
    ) -> LLMModelDescriptor {
        LLMModelDescriptor(
            id: UUID(uuidString: "CCCCCCCC-0000-0000-0000-0000000000\(idSuffix)") ?? UUID(),
            title: title,
            provider: provider,
            modelIdentifier: modelIdentifier,
            recommendedTag: .thinking,
            telemetryMetadata: metadata
        )
    }

    @Test
    func `Персональные лимиты RPM и TPM применяются всегда даже при глобальном режиме .unlimited`() {
        let anchor = ContinuousClock.now
        let offsetSeconds = MutexBox<Int>(0)
        let coordinator = LLMRateLimitThrottleCoordinator(
            maxRequestsPerMinute: 12,
            maxTokensPerMinute: 24000,
            minimumPacingMilliseconds: 1500,
            nowProvider: { anchor.advanced(by: .seconds(offsetSeconds.value)) }
        )

        let strictPersonalModel = Self.makeModel(
            idSuffix: "01",
            title: "Strict Model",
            provider: "OpenAI",
            modelIdentifier: "gpt-5-mini",
            metadata: LLMModelTelemetryMetadata(
                rateLimitRequestsPerMinute: 1,
                rateLimitTokensPerMinute: 1000
            )
        )
        let unboundedModel = Self.makeModel(
            idSuffix: "02",
            title: "Unbounded Backup",
            provider: "OpenRouter",
            modelIdentifier: "backup-free",
            metadata: nil
        )

        // Модель без персональных лимитов при .unlimited не резервирует окно
        #expect(coordinator
            .acquireSlotAndReserve(for: unboundedModel, estimatedInputTokens: 500, mode: .unlimited) == .zero)
        #expect(coordinator.recordedEntriesCount(for: unboundedModel) == 0)

        // Персональный лимит RPM=1 действует даже в .unlimited
        #expect(coordinator.acquireSlotAndReserve(
            for: strictPersonalModel,
            estimatedInputTokens: 300,
            mode: .unlimited
        ) == .zero)
        #expect(coordinator.recordedEntriesCount(for: strictPersonalModel) == 1)

        let secondWait = coordinator.requiredWaitDuration(
            for: strictPersonalModel,
            estimatedInputTokens: 300,
            mode: .unlimited
        )
        #expect(secondWait == .seconds(60))

        // При занятой первичной модели ротация в .unlimited поднимает свободную резервную модель
        let rotation = coordinator.prioritizeChainForRateLimit(
            [strictPersonalModel, unboundedModel],
            estimatedInputTokens: 300,
            mode: .unlimited
        )
        #expect(rotation.prioritizedChain == [unboundedModel, strictPersonalModel])
        #expect(rotation.rotatedFromThrottledModel == strictPersonalModel)

        _ = offsetSeconds.swap(61)
        #expect(coordinator
            .requiredWaitDuration(for: strictPersonalModel, estimatedInputTokens: 300, mode: .unlimited) == .zero)
    }

    @Test
    func `При 100% RPD мгновенно ротирует на резервную модель без сетевого вызова к исчерпанной модели`() async throws {
        let tempDir = try Self.makeTempDir()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fixedNow = Date(timeIntervalSince1970: 1_764_260_000)
        let dailyStore = ModelDailyQuotaStore(telemetryRootURL: tempDir)
        let primary = Self.makeModel(
            idSuffix: "10", title: "Primary RPD-2", provider: "Google", modelIdentifier: "gemini-pro",
            metadata: LLMModelTelemetryMetadata(rateLimitRequestsPerDay: 2)
        )
        let backup = Self.makeModel(
            idSuffix: "11", title: "Backup RPD-10", provider: "Anthropic", modelIdentifier: "claude-sonnet",
            metadata: LLMModelTelemetryMetadata(rateLimitRequestsPerDay: 10)
        )
        let coordinator = LLMRateLimitThrottleCoordinator(
            minimumPacingMilliseconds: 0, dailyQuotaStore: dailyStore, wallClockProvider: { fixedNow }
        )
        let primaryKey = coordinator.modelKey(for: primary)
        dailyStore.incrementDailyUsage(for: primaryKey, at: fixedNow)
        dailyStore.incrementDailyUsage(for: primaryKey, at: fixedNow)

        let attemptedModelIDs = MutexBox<[UUID]>([])
        let publishedSnapshots = MutexBox<[LLMProviderRateLimitSnapshot]>([])
        let logs = MutexBox<[AgentRuntimeLogRecord]>([])
        let runner = LLMModelFailoverChainRunner(
            rateLimitCoordinator: coordinator, rateLimitMode: .unlimited, sleepProvider: { _ in },
            onRateLimitSnapshot: { snap in publishedSnapshots.mutate { $0.append(snap) } }
        )

        let outcome = await runner.execute(
            actorTag: .defaultRoot, chain: [primary, backup], estimatedInputTokens: 120,
            onLogEmitted: { rec in logs.mutate { $0.append(rec) } },
            attemptOperation: { attempt in
                attemptedModelIDs.mutate { $0.append(attempt.model.id) }
                return LLMChainAttemptSuccess(
                    value: "ok-from-\(attempt.model.title)", usage: LLMTokenUsage(inputTokens: 120, outputTokens: 30)
                )
            }
        )

        Self.assertRotationOutcome(
            RotationAssertionContext(
                outcome: outcome, primary: primary, backup: backup,
                attemptedModelIDs: attemptedModelIDs.value, coordinator: coordinator,
                logs: logs.value, snapshots: publishedSnapshots.value
            )
        )
    }

    private struct RotationAssertionContext {
        let outcome: LLMChainExecutionOutcome<String>
        let primary: LLMModelDescriptor
        let backup: LLMModelDescriptor
        let attemptedModelIDs: [UUID]
        let coordinator: LLMRateLimitThrottleCoordinator
        let logs: [AgentRuntimeLogRecord]
        let snapshots: [LLMProviderRateLimitSnapshot]
    }

    private static func assertRotationOutcome(_ ctx: RotationAssertionContext) {
        if case let .success(value, chosenModel, _, _) = ctx.outcome {
            #expect(value == "ok-from-Backup RPD-10")
            #expect(chosenModel == ctx.backup)
        } else {
            Issue.record("Expected failover to backup model when primary RPD is exhausted")
        }
        #expect(ctx.attemptedModelIDs == [ctx.backup.id])
        #expect(ctx.coordinator.dailyUsedCount(for: ctx.backup) == 1)
        #expect(ctx.logs.contains {
            $0.diagnosticCode == .llmRateLimitChainRotated(
                throttledModel: ctx.primary.title,
                readyModel: ctx.backup.title
            )
        })
        let backupSnapshot = ctx.snapshots.last { $0.modelKey == ctx.coordinator.modelKey(for: ctx.backup) }
        #expect(backupSnapshot?.dailyRequestsLimit == 10)
        #expect(backupSnapshot?.dailyRequestsRemaining == 9)
        #expect(backupSnapshot?.isDailyQuotaExhausted == false)
    }

    @Test
    func `При 100% RPD без резервной модели честно останавливает шаг с .llmDailyQuotaExhausted без сети и без 429-сна`(
    ) async throws {
        let tempDir = try Self.makeTempDir()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fixedNow = Date(timeIntervalSince1970: 1_764_260_000)
        let dailyStore = ModelDailyQuotaStore(telemetryRootURL: tempDir)
        let singleModel = Self.makeModel(
            idSuffix: "20", title: "Solo Daily Cap", provider: "OpenAI", modelIdentifier: "gpt-5",
            metadata: LLMModelTelemetryMetadata(rateLimitRequestsPerDay: 1)
        )
        let snapshots = MutexBox<[LLMProviderRateLimitSnapshot]>([])
        let coordinator = LLMRateLimitThrottleCoordinator(
            minimumPacingMilliseconds: 0, dailyQuotaStore: dailyStore, wallClockProvider: { fixedNow },
            onQuotaSnapshotUpdated: { snap in snapshots.mutate { $0.append(snap) } }
        )
        let sleeps = MutexBox<[Duration]>([])
        let networkCalls = AtomicCounter(0)
        let logs = MutexBox<[AgentRuntimeLogRecord]>([])
        let runner = LLMModelFailoverChainRunner(
            rateLimitCoordinator: coordinator, rateLimitMode: .rateLimited,
            sleepProvider: { duration in sleeps.mutate { $0.append(duration) } }
        )

        let firstOutcome = await runner.execute(
            actorTag: .defaultRoot, chain: [singleModel], estimatedInputTokens: 100,
            onLogEmitted: { rec in logs.mutate { $0.append(rec) } },
            attemptOperation: { _ in
                networkCalls.increment()
                return LLMChainAttemptSuccess(value: "done", usage: LLMTokenUsage(inputTokens: 100, outputTokens: 10))
            }
        )
        if case .success = firstOutcome {} else {
            Issue.record("First request within RPD=1 must succeed")
        }
        #expect(networkCalls.value == 1)
        #expect(coordinator.isDailyQuotaExhausted(for: singleModel))
        #expect(snapshots.value.last?.dailyRequestsRemaining == 0)
        #expect(snapshots.value.last?.isDailyQuotaExhausted == true)

        let secondOutcome: LLMChainExecutionOutcome<String> = await runner.execute(
            actorTag: .defaultRoot, chain: [singleModel], estimatedInputTokens: 100,
            onLogEmitted: { rec in logs.mutate { $0.append(rec) } },
            attemptOperation: { _ in
                networkCalls.increment()
                return LLMChainAttemptSuccess(value: "should-not-run", usage: .zero)
            }
        )
        Self.assertDailyExhaustionStopped(
            secondOutcome: secondOutcome, singleModel: singleModel,
            networkCalls: networkCalls.value, sleeps: sleeps.value, logs: logs.value
        )
    }

    private static func assertDailyExhaustionStopped(
        secondOutcome: LLMChainExecutionOutcome<String>,
        singleModel: LLMModelDescriptor,
        networkCalls: Int,
        sleeps: [Duration],
        logs: [AgentRuntimeLogRecord]
    ) {
        let expectedCode = RuntimeDiagnosticCode.llmDailyQuotaExhausted(modelTitle: singleModel.title, limit: 1)
        if case let .failure(errorMessage, isCancelled) = secondOutcome {
            #expect(!isCancelled)
            #expect(errorMessage == expectedCode.defaultTechnicalMessage)
        } else {
            Issue.record("Second request beyond RPD=1 must fail honestly without network call")
        }
        #expect(networkCalls == 1)
        #expect(sleeps.isEmpty)
        #expect(logs.contains { $0.level == .error && $0.diagnosticCode == expectedCode })
    }

    @Test
    func `Локальные и сетевые ошибки preflight (.noModelConfigured, .networkFailure) не инкрементят суточный RPD`(
    ) async throws {
        let tempDir = try Self.makeTempDir()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fixedNow = Date(timeIntervalSince1970: 1_764_260_000)
        let dailyStore = ModelDailyQuotaStore(telemetryRootURL: tempDir)
        let model = Self.makeModel(
            idSuffix: "30", title: "Preflight Guard Model", provider: "OpenAI",
            modelIdentifier: "gpt-5-preflight", metadata: LLMModelTelemetryMetadata(rateLimitRequestsPerDay: 5)
        )
        let coordinator = LLMRateLimitThrottleCoordinator(
            minimumPacingMilliseconds: 0, dailyQuotaStore: dailyStore, wallClockProvider: { fixedNow }
        )
        let runner = LLMModelFailoverChainRunner(
            rateLimitCoordinator: coordinator, rateLimitMode: .unlimited, sleepProvider: { _ in }
        )

        #expect(LLMModelFailoverChainRunner
            .isLocalPreflightFailure(LLMRuntimeError.noModelConfigured(module: .thinking)))
        #expect(LLMModelFailoverChainRunner.isLocalPreflightFailure(LLMRuntimeError.networkFailure(message: "Offline")))
        #expect(!LLMModelFailoverChainRunner.isLocalPreflightFailure(LLMRuntimeError.serverError(
            statusCode: 500, message: "500"
        )))

        let skippedErrors: [LLMRuntimeError] = [
            .missingAPIKey(modelTitle: model.title), .invalidEndpoint(provider: model.provider),
            .noModelConfigured(module: .thinking), .networkFailure(message: "DNS offline")
        ]
        for error in skippedErrors {
            let outcome: LLMChainExecutionOutcome<String> = await runner.execute(
                actorTag: .defaultRoot, chain: [model], estimatedInputTokens: 50, attemptOperation: { _ in throw error }
            )
            if case .success = outcome {
                Issue.record("Expected failure for \(error)")
            }
        }
        #expect(coordinator.dailyUsedCount(for: model) == 0)

        let serverOutcome: LLMChainExecutionOutcome<String> = await runner.execute(
            actorTag: .defaultRoot, chain: [model], estimatedInputTokens: 50,
            attemptOperation: { _ in throw LLMRuntimeError.serverError(statusCode: 503, message: "Upstream") }
        )
        if case .success = serverOutcome {
            Issue.record("Expected failure for serverError")
        }
        #expect(coordinator.dailyUsedCount(for: model) == 1)
    }
}
