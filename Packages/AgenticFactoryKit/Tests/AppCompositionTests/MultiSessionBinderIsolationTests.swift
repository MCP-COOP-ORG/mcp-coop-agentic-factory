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
                actorTag: .defaultRoot,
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

        // Дельты хода Чата A через шину событий не должны протекать в активный Чат B.
        container.services.eventBus.publishDomainEvent(.turnDelta(
            sessionID: sessionA,
            delta: .activeModuleChanged(actorTag: .defaultRoot, moduleKind: .execution)
        ))
        container.services.eventBus.publishDomainEvent(.turnDelta(
            sessionID: sessionA,
            delta: .chunkEmitted(actorTag: .defaultRoot, text: "Background chunk A")
        ))
        try await Task.sleep(for: .milliseconds(50))

        #expect(container.workbench.chatSession.streamingAssistantText.isEmpty)
        #expect(container.workbench.chatSession.isTurnInFlight == false)
        #expect(container.workbench.orchestration.liveActivity.isMainAgentWorking == false)
        #expect(container.workbench.chatSession.liveStateBySessionID[sessionA]?.streamingAssistantText ==
            "Background chunk A")
        #expect(container.workbench.chatSession.liveStateBySessionID[sessionA]?.activeModuleSlot == .execution)
        #expect(container.workbench.orchestration.liveActivity(for: sessionA).isMainAgentWorking == true)

        // Событие аудита безопасности для Чата A не должно просачиваться в активный Чат B.
        await container.services.auditLogger.record(
            SecurityAuditEvent(
                sessionID: sessionA,
                kind: .egressDomainBlocked,
                summary: "Blocked test host",
                tier: .seatbeltProcess
            )
        )
        try await Task.sleep(for: .milliseconds(50))

        #expect(container.workbench.diagnostics.securityAuditEvents.isEmpty)

        // Возвращаемся в Чат A — черновик, накопленный прогресс и событие аудита Чата A на месте.
        container.workbench.projects.selectSession(sessionA)
        await container.eventBinder.waitForPendingSessionReload()

        #expect(container.workbench.promptComposer.draftText == "Draft in Chat A")
        #expect(container.workbench.chatSession.streamingAssistantText == "Background chunk A")
        #expect(container.workbench.diagnostics.securityAuditEvents.contains { $0.sessionID == sessionA })
    }

    @Test
    func `LocalPermissionMode persists independently per session in AgentSessionManifest`() async throws {
        let (container, cleanup) = try makeIsolatedContainer()
        defer { cleanup() }

        let (sessionA, sessionB) = try await bootstrapTwoSessions(in: container)

        // В Сессии B выбираем строгую проверку запросов.
        container.workbench.promptComposer.syncLocalPermissionMode(.requestReview)
        try await Task.sleep(for: .milliseconds(60))

        // Переключаемся на Сессию A и выставляем Turbo.
        container.workbench.projects.selectSession(sessionA)
        await container.eventBinder.waitForPendingSessionReload()
        #expect(container.workbench.promptComposer.localPermissionMode == .defaultMode)

        container.workbench.promptComposer.syncLocalPermissionMode(.turbo)
        try await Task.sleep(for: .milliseconds(60))

        let manifestA = try await container.services.sessionEventStore.loadManifest(sessionID: sessionA)
        let manifestB = try await container.services.sessionEventStore.loadManifest(sessionID: sessionB)
        #expect(manifestA?.workspaceSnapshot?.localPermissionMode == .turbo)
        #expect(manifestB?.workspaceSnapshot?.localPermissionMode == .requestReview)
    }

    @Test
    func `Thinking signals and turnFailedOrCancelled persistence remain isolated by sessionID`() async throws {
        let (container, cleanup) = try makeIsolatedContainer()
        defer { cleanup() }

        let (sessionA, _) = try await bootstrapTwoSessions(in: container)

        // Thinking-сигналы Чата A не должны появляться в активном Чате B.
        container.services.eventBus.publishDomainEvent(.turnDelta(
            sessionID: sessionA,
            delta: .activeModuleChanged(actorTag: AgentInstanceID(roleSlug: "explorer"), moduleKind: .thinking)
        ))
        try await Task.sleep(for: .milliseconds(50))
        #expect(container.workbench.chatSession.thinkingActors.isEmpty)
        #expect(container.workbench.chatSession.liveStateBySessionID[sessionA]?
            .thinkingActorsByCode["explorer-1"] != nil)

        // Старт шага снимает Thinking для этого актора в Чате A.
        let step = ConversationAgentStepItem(kind: .tool(.readFile), title: "Read", status: .running)
        container.services.eventBus.publishDomainEvent(.turnDelta(
            sessionID: sessionA,
            delta: .stepStarted(actorTag: AgentInstanceID(roleSlug: "explorer"), step: step)
        ))
        try await Task.sleep(for: .milliseconds(50))
        #expect(container.workbench.chatSession.liveStateBySessionID[sessionA]?
            .thinkingActorsByCode["explorer-1"] == nil)

        // Персистенция .turnFailedOrCancelled в JSONL для Чата A восстанавливается при загрузке таймлайна.
        let errorInfo = ConversationTurnErrorInfo(
            title: "Stopped by user",
            isCancellation: true,
            actorTag: .defaultRoot
        )
        await LiveChatAndComposerPorts.persistTurnFailureOffMainActor(
            sessionEventStore: container.services.sessionEventStore,
            sessionID: sessionA,
            userEventID: nil,
            error: errorInfo
        )
        #expect(container.workbench.chatSession.messages.contains { $0.role == .systemStatus } == false)

        container.workbench.projects.selectSession(sessionA)
        await container.eventBinder.waitForPendingSessionReload()
        #expect(container.workbench.chatSession.messages.contains {
            $0.role == .systemStatus && $0.turnError?.isCancellation == true
        })
    }

    @Test
    func `Sticky mode dismiss persists across reloads and Undo restores prior sticky mode per session`(
    ) async throws {
        let (container, cleanup) = try makeIsolatedContainer()
        defer { cleanup() }

        let (sessionA, sessionB) = try await bootstrapTwoSessions(in: container)
        let p1ID = UUID()
        let p2ID = UUID()
        let store = container.services.sessionEventStore
        try await store.appendEvent(AgentSessionEvent(
            id: p1ID,
            sessionID: sessionA,
            actorTag: .defaultRoot,
            payload: .userPromptSubmitted(
                promptPreview: "/grill-me Architecture",
                blobReference: nil,
                slashCommandSlug: "grill-me"
            )
        ))
        try await store.appendEvent(AgentSessionEvent(
            id: p2ID,
            sessionID: sessionA,
            actorTag: .defaultRoot,
            payload: .userPromptSubmitted(
                promptPreview: "Option A",
                blobReference: nil,
                slashCommandSlug: nil
            )
        ))

        container.workbench.projects.selectSession(sessionA)
        await container.eventBinder.waitForPendingSessionReload()
        #expect(container.workbench.chatSession.activeStickyMode?.commandKind == .grillMe)

        // AC-2: клик × снимает режим и персистит .stickyModeChanged(nil), не давая режиму воскреснуть.
        container.workbench.chatSession.dismissStickyMode()
        #expect(container.workbench.chatSession.activeStickyMode == nil)
        await container.workbench.chatSession.loadTimeline(sessionID: sessionA)
        #expect(container.workbench.chatSession.activeStickyMode == nil)

        try await store.appendEvent(AgentSessionEvent(
            sessionID: sessionA,
            actorTag: .defaultRoot,
            payload: .userPromptSubmitted(promptPreview: "Regular write turn", blobReference: nil)
        ))
        await container.workbench.chatSession.loadTimeline(sessionID: sessionA)
        #expect(container.workbench.chatSession.activeStickyMode == nil)

        // AC-5: переключение на sessionB изолировано; Undo в sessionA до p2ID восстанавливает .grillMe.
        container.workbench.projects.selectSession(sessionB)
        await container.eventBinder.waitForPendingSessionReload()
        #expect(container.workbench.chatSession.activeStickyMode == nil)

        container.workbench.projects.selectSession(sessionA)
        await container.eventBinder.waitForPendingSessionReload()
        let rolledBack = await container.workbench.chatSession.rollbackToUserPrompt(
            userEventID: p2ID,
            revertFileChanges: false
        )
        #expect(rolledBack == true)
        #expect(container.workbench.chatSession.activeStickyMode?.commandKind == .grillMe)
    }

    @Test
    func `RuntimeDeltaBatcher coalesces consecutive chunks and flushes tail before structural events`() async {
        let sessionID = UUID()
        var deliveredBatches: [[RuntimeDomainEvent]] = []
        let batcher = RuntimeDeltaBatcher(coalesceInterval: .milliseconds(500)) { events in
            deliveredBatches.append(events)
        }

        let (stream, continuation) = AsyncStream<RuntimeDomainEvent>.makeStream()
        continuation.yield(.turnDelta(sessionID: sessionID, delta: .chunkEmitted(actorTag: .defaultRoot, text: "Hel")))
        continuation.yield(.turnDelta(sessionID: sessionID, delta: .chunkEmitted(actorTag: .defaultRoot, text: "lo ")))
        continuation.yield(.turnDelta(
            sessionID: sessionID,
            delta: .chunkEmitted(actorTag: .defaultRoot, text: "world")
        ))
        continuation.yield(.turnDelta(
            sessionID: sessionID,
            delta: .activeModuleChanged(actorTag: .defaultRoot, moduleKind: .execution)
        ))
        continuation.yield(.turnDelta(sessionID: sessionID, delta: .chunkEmitted(actorTag: .defaultRoot, text: "Tail")))
        continuation.finish()

        await batcher.run(stream: stream)

        let flattened = deliveredBatches.flatMap(\.self)
        #expect(flattened.count == 3)
        if case let .turnDelta(_, .chunkEmitted(_, firstText)) = flattened[0] {
            #expect(firstText == "Hello world")
        } else {
            Issue.record("Expected coalesced chunkEmitted before structural event")
        }
        if case let .turnDelta(_, .activeModuleChanged(_, moduleKind)) = flattened[1] {
            #expect(moduleKind == .execution)
        } else {
            Issue.record("Expected activeModuleChanged immediately after tail-flush")
        }
        if case let .turnDelta(_, .chunkEmitted(_, tailText)) = flattened[2] {
            #expect(tailText == "Tail")
        } else {
            Issue.record("Expected remaining chunk flushed on stream completion")
        }
    }
}
