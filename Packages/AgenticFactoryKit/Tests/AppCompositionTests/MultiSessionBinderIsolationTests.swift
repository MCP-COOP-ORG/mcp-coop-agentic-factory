// ABOUTME: AppCompositionTests/MultiSessionBinderIsolationTests.swift
// ROLE: Интеграционные тесты маршрутизации событий, колбэков хода и переключения черновиков в RuntimeEventStreamBinder и LiveChatAndComposerPorts.
// BOUNDARIES: Работает строго во временной песочнице без ~/.mcp-coop, системного Keychain и сети.
// CONTEXT: Верифицирует полную UI-изоляцию двух параллельных чат-сессий на уровне AppComposition.

@testable import AppComposition
import Domain
import EngineSandbox
import Foundation
import PresentationState
import Testing

@Suite("Multi-Session Binder & Execution Callback Isolation")
@MainActor
struct MultiSessionBinderIsolationTests {
    private func makeIsolatedContainer() throws -> (container: AppEnvironmentContainer, cleanup: () -> Void) {
        let uniqueID = UUID().uuidString
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("af-multisession-tests-\(uniqueID)", isDirectory: true)
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)

        let suiteName = "ai.mcpcoop.tests.multisession.\(uniqueID)"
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

    private func bootstrapTwoSessions(in container: AppEnvironmentContainer) async throws -> (UUID, UUID) {
        await container.bootstrap()
        await container.workbench.projects.createScratchSession()
        await container.eventBinder.waitForPendingSessionReload()
        let sessionA = try #require(container.workbench.projects.selectedSessionID)
        try await container.services.sessionEventStore.appendEvent(
            AgentSessionEvent(
                sessionID: sessionA,
                actorTag: .mainAgent,
                payload: .userPromptSubmitted(
                    promptPreview: "Seed A",
                    blobReference: nil,
                    attachments: [],
                    slashCommandSlug: nil,
                    mentions: []
                )
            )
        )
        container.workbench.promptComposer.updateDraftText("Draft in Chat A")

        await container.workbench.projects.createScratchSession()
        await container.eventBinder.waitForPendingSessionReload()
        let sessionB = try #require(container.workbench.projects.selectedSessionID)
        return (sessionA, sessionB)
    }

    @Test
    func `Session switch preserves independent composer drafts and routes turn callbacks by explicit sessionID`(
    ) async throws {
        let (container, cleanup) = try makeIsolatedContainer()
        defer { cleanup() }

        let (sessionA, sessionB) = try await bootstrapTwoSessions(in: container)
        #expect(sessionA != sessionB)

        // Чат B должен иметь чистый композер и чистый live-буфер.
        #expect(container.workbench.promptComposer.draftText.isEmpty)
        #expect(container.workbench.chatSession.streamingAssistantText.isEmpty)
        #expect(container.workbench.chatSession.isTurnInFlight == false)

        // Колбэки хода Чата A, приходящие во время открытого Чата B, не должны протекать в Чат B.
        let coordinator = WorkbenchCoordinatorBox()
        coordinator.workbench = container.workbench
        let callbacksA = LiveChatAndComposerPorts.makeTurnCallbacks(
            services: container.services,
            coordinator: coordinator,
            sessionID: sessionA,
            targetActor: .mainAgent
        )
        await callbacksA.onActiveModuleChanged(.mainAgent, .execution)
        await callbacksA.onChunkEmitted(.mainAgent, "Background chunk A")

        #expect(container.workbench.chatSession.streamingAssistantText.isEmpty)
        #expect(container.workbench.chatSession.isTurnInFlight == false)
        #expect(container.workbench.orchestration.liveActivity.isMainAgentWorking == false)
        #expect(container.workbench.chatSession.liveStateBySessionID[sessionA]?.streamingAssistantText ==
            "Background chunk A")
        #expect(container.workbench.chatSession.liveStateBySessionID[sessionA]?.activeModuleSlot == .execution)
        #expect(container.workbench.orchestration.liveActivity(for: sessionA).isMainAgentWorking == true)

        // Событие аудита безопасности для Чата A не должно инкрементить счётчик активного Чата B.
        await container.services.auditLogger.record(
            SecurityAuditEvent(
                sessionID: sessionA,
                kind: .egressDomainBlocked,
                summary: "Blocked test host",
                tier: .seatbeltProcess
            )
        )
        try await Task.sleep(for: .milliseconds(50))

        #expect(container.workbench.chatSession.blockedSecurityEventsCount == 0)
        #expect(container.workbench.chatSession.liveStateBySessionID[sessionA]?.blockedSecurityEventsCount == 1)

        // Возвращаемся в Чат A — черновик и накопленный прогресс на месте.
        container.workbench.projects.selectSession(sessionA)
        await container.eventBinder.waitForPendingSessionReload()

        #expect(container.workbench.promptComposer.draftText == "Draft in Chat A")
        #expect(container.workbench.chatSession.streamingAssistantText == "Background chunk A")
    }
}
