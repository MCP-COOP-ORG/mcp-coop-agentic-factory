// ABOUTME: AppCompositionTests/PipelineLivePortsAndBinderTests.swift
// ROLE: Интеграционные тесты боевых портов Pipeline (Pin/порядок, цепочки слотов, сброс) и RuntimeEventStreamBinder.
// BOUNDARIES: Работает строго во временной песочнице без ~/.mcp-coop, системного Keychain и сети.
// CONTEXT: Верифицирует склейку LiveOrchestrationAndInspectorPorts, manifest.json и RuntimeEventStreamBinder.

@testable import AppComposition
import Domain
import EngineSandbox
import Foundation
import PresentationState
import Synchronization
import Testing

final class PipelineTestKeychainVault: LLMKeychainStoring, MCPKeychainStoring, Sendable {
    private let keys = Mutex<[UUID: String]>([:])
    private let secrets = Mutex<[String: String]>([:])

    nonisolated init() {}

    nonisolated func saveAPIKey(_ apiKey: String, forModelID modelID: UUID) throws {
        keys.withLock { $0[modelID] = apiKey }
    }

    nonisolated func loadAPIKey(forModelID modelID: UUID) throws -> String? {
        keys.withLock { $0[modelID] }
    }

    nonisolated func deleteAPIKey(forModelID modelID: UUID) throws {
        _ = keys.withLock { $0.removeValue(forKey: modelID) }
    }

    nonisolated func saveServerSecret(_ secretValue: String, serverID: String, keyName: String) throws {
        secrets.withLock { $0["\(serverID):\(keyName)"] = secretValue }
    }

    nonisolated func loadServerSecret(serverID: String, keyName: String) throws -> String? {
        secrets.withLock { $0["\(serverID):\(keyName)"] }
    }

    nonisolated func deleteServerSecret(serverID: String, keyName: String) throws {
        _ = secrets.withLock { $0.removeValue(forKey: "\(serverID):\(keyName)") }
    }
}

@Suite("Pipeline Live Ports & RuntimeEventStreamBinder")
@MainActor
struct PipelineLivePortsAndBinderTests {
    private func makeIsolatedContainer() throws -> (container: AppEnvironmentContainer, cleanup: () -> Void) {
        let uniqueID = UUID().uuidString
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("af-pipeline-tests-\(uniqueID)", isDirectory: true)
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)

        let suiteName = "ai.mcpcoop.tests.pipeline.\(uniqueID)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        let keychain = PipelineTestKeychainVault()

        let container = AppEnvironmentContainer(
            profileRootURL: rootURL,
            userDefaults: defaults,
            llmKeychainStore: keychain,
            mcpKeychainStore: keychain,
            environmentOverride: [:]
        )
        return (container, {
            defaults.removePersistentDomain(forName: suiteName)
            try? FileManager.default.removeItem(at: rootURL)
        })
    }

    @Test
    func `Боевые порты сохраняют и гидратируют Pin, порядок сетки, цепочки слотов и сброс переопределения`(
    ) async throws {
        let (container, cleanup) = try makeIsolatedContainer()
        defer { cleanup() }

        await container.bootstrap()
        await container.workbench.projects.createScratchSession()
        await container.eventBinder.waitForPendingSessionReload()

        let sessionID = try #require(container.workbench.projects.selectedSessionID)
        await container.workbench.orchestration.loadOrchestration(for: sessionID)

        #expect(!container.workbench.orchestration.roleSpecsByTag.isEmpty)

        let implementerTag = AgentInstanceID(roleSlug: "implementer")
        let reviewerTag = AgentInstanceID(roleSlug: "reviewer")
        await container.workbench.orchestration.toggleSubagentPin(implementerTag)
        await container.workbench.orchestration.toggleSubagentPin(reviewerTag)
        await container.workbench.orchestration.moveSubagent(reviewerTag, before: implementerTag)

        let modelID = UUID()
        await container.workbench.orchestration.toggleModelInSlot(
            slot: .thinking,
            modelID: modelID,
            catalogModels: [
                LLMModelDescriptor(
                    id: modelID,
                    title: "Claude 4",
                    provider: "Anthropic",
                    modelIdentifier: "claude-4",
                    recommendedTag: .thinking,
                    isDefault: true
                )
            ],
            engineeringMode: .graph
        )
        #expect(container.workbench.orchestration.sessionOverriddenSlots.contains(.thinking))

        await container.workbench.orchestration.loadOrchestration(for: sessionID)
        let reloadedCodes = container.workbench.orchestration.orderedSubagentEntries.prefix(2).map(\.actorTag.code)
        #expect(reloadedCodes == ["reviewer-1", "implementer-1"])
        #expect(container.workbench.orchestration.sessionOverriddenSlots.contains(.thinking))

        await container.workbench.orchestration.resetSlotToCatalogDefault(slot: .thinking)
        #expect(!container.workbench.orchestration.sessionOverriddenSlots.contains(.thinking))

        await container.workbench.orchestration.loadOrchestration(for: sessionID)
        #expect(!container.workbench.orchestration.sessionOverriddenSlots.contains(.thinking))
    }

    @Test
    func `RuntimeEventStreamBinder транслирует hookExecuted и subagentStateChanged в OrchestrationStore`() async throws {
        let (container, cleanup) = try makeIsolatedContainer()
        defer { cleanup() }

        await container.bootstrap()
        await container.workbench.projects.createScratchSession()
        await container.eventBinder.waitForPendingSessionReload()

        let sessionID = try #require(container.workbench.projects.selectedSessionID)
        let hookDecision = AgentHookDecision(
            hookID: "test-hook",
            eventKind: .preToolUse,
            verdict: .allow,
            reason: "Allowed in test"
        )
        let hookEvent = AgentSessionEvent(
            sessionID: sessionID,
            actorTag: .defaultRoot,
            payload: .hookExecuted(decision: hookDecision, durationMilliseconds: 5)
        )
        await container.services.eventBus.publish(hookEvent)

        let subagentEvent = AgentSessionEvent(
            sessionID: sessionID,
            actorTag: AgentInstanceID(roleSlug: "explorer"),
            payload: .subagentStateChanged(state: .working, resetMemory: false)
        )
        await container.services.eventBus.publish(subagentEvent)

        for _ in 0 ..< 25 {
            if container.workbench.orchestration.liveActivity.activeHarnessCategories.contains(.hooks),
               container.workbench.orchestration
                   .lifecycleState(for: AgentInstanceID(roleSlug: "explorer")) == .working {
                break
            }
            try await Task.sleep(for: .milliseconds(20))
        }

        #expect(container.workbench.orchestration.liveActivity.activeHarnessCategories.contains(.hooks))
        #expect(container.workbench.orchestration
            .lifecycleState(for: AgentInstanceID(roleSlug: "explorer")) == .working)
    }

    @Test
    func `RuntimeServiceGraph подключает ModelDailyQuotaStore и resetModelDailyQuota обновляет OrchestrationStore`(
    ) async throws {
        let (container, cleanup) = try makeIsolatedContainer()
        defer { cleanup() }

        let model = LLMModelDescriptor(
            title: "Daily Capped Model",
            provider: "OpenAI",
            modelIdentifier: "gpt-5-daily",
            recommendedTag: .thinking,
            isDefault: true,
            telemetryMetadata: LLMModelTelemetryMetadata(rateLimitRequestsPerDay: 2)
        )
        try container.services.modelCatalogStore.saveCatalogConfiguration(
            LLMModelCatalogConfiguration(models: [model])
        )
        let modelKey = container.services.kernel.rateLimitCoordinator.modelKey(for: model)
        container.services.dailyQuotaStore.incrementDailyUsage(for: modelKey)
        container.services.dailyQuotaStore.incrementDailyUsage(for: modelKey)

        await container.bootstrap()
        await container.workbench.projects.createScratchSession()
        await container.eventBinder.waitForPendingSessionReload()

        let sessionID = try #require(container.workbench.projects.selectedSessionID)
        await container.workbench.orchestration.loadOrchestration(for: sessionID)

        let initialLimit = container.workbench.orchestration.modelRateLimitsByKey[modelKey]
        #expect(initialLimit?.dailyRequestsLimit == 2)
        #expect(initialLimit?.dailyRequestsRemaining == 0)
        #expect(initialLimit?.isDailyQuotaExhausted == true)

        await container.workbench.orchestration.resetModelDailyQuota(modelKey: modelKey)

        for _ in 0 ..< 25 {
            if container.workbench.orchestration.modelRateLimitsByKey[modelKey]?.dailyRequestsRemaining == 2 {
                break
            }
            try await Task.sleep(for: .milliseconds(20))
        }

        let afterReset = container.workbench.orchestration.modelRateLimitsByKey[modelKey]
        #expect(afterReset?.dailyRequestsLimit == 2)
        #expect(afterReset?.dailyRequestsRemaining == 2)
        #expect(afterReset?.isDailyQuotaExhausted == false)
        #expect(container.services.dailyQuotaStore.dailyUsedCount(for: modelKey) == 0)
    }

    private func waitForRateLimit(
        in container: AppEnvironmentContainer,
        modelKey: String,
        matching predicate: (LLMProviderRateLimitSnapshot?) -> Bool
    ) async throws -> LLMProviderRateLimitSnapshot? {
        for _ in 0 ..< 25 {
            let current = container.workbench.orchestration.modelRateLimitsByKey[modelKey]
            if predicate(current) {
                return current
            }
            try await Task.sleep(for: .milliseconds(20))
        }
        return container.workbench.orchestration.modelRateLimitsByKey[modelKey]
    }

    @Test
    func `Сохранение каталога моделей в Settings синхронизирует локальные квоты в OrchestrationStore с сохранением HTTP-приоритета`(
    ) async throws {
        let (container, cleanup) = try makeIsolatedContainer()
        defer { cleanup() }

        let model = LLMModelDescriptor(
            title: "Sync Model", provider: "OpenAI", modelIdentifier: "gpt-5-sync",
            recommendedTag: .thinking, isDefault: true,
            telemetryMetadata: LLMModelTelemetryMetadata(rateLimitRequestsPerMinute: 60, rateLimitRequestsPerDay: 10)
        )
        try container.services.modelCatalogStore.saveCatalogConfiguration(
            LLMModelCatalogConfiguration(models: [model])
        )
        let modelKey = container.services.kernel.rateLimitCoordinator.modelKey(for: model)
        container.services.dailyQuotaStore.incrementDailyUsage(for: modelKey)

        await container.bootstrap()
        await container.workbench.settings.load()
        await container.workbench.projects.createScratchSession()
        await container.eventBinder.waitForPendingSessionReload()

        container.services.eventBus.publishModelRateLimit(LLMProviderRateLimitSnapshot(
            modelKey: modelKey, requestsLimit: 500, requestsRemaining: 450, source: .providerHTTPHeaders
        ))
        _ = try await waitForRateLimit(in: container, modelKey: modelKey) { $0?.source == .providerHTTPHeaders }

        var updatedModel = model
        updatedModel.telemetryMetadata = LLMModelTelemetryMetadata(rateLimitRequestsPerDay: 20)
        await container.workbench.settings.upsertModel(updatedModel)

        let synced = try await waitForRateLimit(in: container, modelKey: modelKey) { $0?.dailyRequestsLimit == 20 }
        #expect(synced?.source == .providerHTTPHeaders)
        #expect(synced?.requestsLimit == 500)
        #expect(synced?.requestsRemaining == 450)
        #expect(synced?.dailyRequestsLimit == 20)
        #expect(synced?.dailyRequestsRemaining == 19)

        updatedModel.telemetryMetadata = nil
        await container.workbench.settings.upsertModel(updatedModel)

        let cleared = try await waitForRateLimit(in: container, modelKey: modelKey) { $0?.dailyRequestsLimit == nil }
        #expect(cleared?.source == .providerHTTPHeaders)
        #expect(cleared?.requestsLimit == 500)
        #expect(cleared?.dailyRequestsLimit == nil)
    }
}
