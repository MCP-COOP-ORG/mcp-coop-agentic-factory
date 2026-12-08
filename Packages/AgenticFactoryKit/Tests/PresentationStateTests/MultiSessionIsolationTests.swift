// ABOUTME: PresentationStateTests/MultiSessionIsolationTests.swift
// ROLE: Модульные тесты per-session изоляции live-буферов, черновиков композера и stale-await guards при переключении чатов.
// BOUNDARIES: Запрещены обращения к файловой системе и сети; проверяются только контракты PresentationState.
// CONTEXT: Тестовый сьют PresentationStateTests пакета AgenticFactoryKit.

import Domain
import Foundation
@testable import PresentationState
import Testing

@Suite("Multi-Session UI Live Buffers & Stale-Await Guards")
@MainActor
struct MultiSessionIsolationTests {
    private func makeManifest(sessionID: UUID, title: String) -> AgentSessionManifest {
        AgentSessionManifest(
            sessionID: sessionID,
            title: title,
            authority: PresentationPreviewSeeds.makeScratchAuthority(sessionID: sessionID)
        )
    }

    @Test
    func `ChatSessionStore isolates in-flight turn and streaming buffers across session switch`() async {
        let sessionA = UUID()
        let sessionB = UUID()
        let manifestA = makeManifest(sessionID: sessionA, title: "Chat A")
        let manifestB = makeManifest(sessionID: sessionB, title: "Chat B")
        let responseMessageA = ConversationMessage(role: .agent, text: "Final answer A")

        var continuationA: CheckedContinuation<ChatTimelineSnapshot, Never>?
        let port = ChatSessionActionPort(
            loadTimeline: { requestedID, _ in
                if requestedID == sessionA {
                    return ChatTimelineSnapshot(manifest: manifestA, messages: [responseMessageA])
                }
                return ChatTimelineSnapshot(manifest: manifestB, messages: [])
            },
            submitTurn: { requestedID, _ in
                if requestedID == sessionA {
                    return await withCheckedContinuation { continuation in
                        continuationA = continuation
                    }
                }
                return ChatTimelineSnapshot(manifest: manifestB, messages: [])
            }
        )

        let store = ChatSessionStore(
            initialSnapshot: ChatTimelineSnapshot(manifest: manifestA),
            port: port
        )

        let turnTask = Task {
            await store.submitTurn(PromptTurnSubmission(prompt: "Hello A"))
        }
        await Task.yield()

        store.appendStreamingChunk("Streaming A...", sessionID: sessionA)
        store.setActiveModuleSlot(.execution, sessionID: sessionA)
        #expect(store.isTurnInFlight == true)
        #expect(store.streamingAssistantText == "Streaming A...")

        // Переключаемся на Чат B — экран B должен быть полностью чистым.
        await store.loadTimeline(sessionID: sessionB)
        #expect(store.activeSessionID == sessionB)
        #expect(store.isTurnInFlight == false)
        #expect(store.streamingAssistantText.isEmpty)
        #expect(store.activeModuleSlot == nil)

        // Завершаем ход Чата A в фоне — Чат B не должен быть перезаписан.
        let snapshotA = ChatTimelineSnapshot(manifest: manifestA, messages: [responseMessageA])
        continuationA?.resume(returning: snapshotA)
        await turnTask.value

        #expect(store.activeSessionID == sessionB)
        #expect(store.messages.isEmpty)
        #expect(store.liveStateBySessionID[sessionA]?.isTurnInFlight == false)

        // Возвращаемся в Чат A — итоговый ответ загружается корректно.
        await store.loadTimeline(sessionID: sessionA)
        #expect(store.activeSessionID == sessionA)
        #expect(store.messages.map(\.text) == ["Final answer A"])
        #expect(store.isTurnInFlight == false)
    }

    @Test
    func `PromptComposerStore preserves per-session drafts and drops stale autocomplete catalogs`() async {
        let sessionA = UUID()
        let sessionB = UUID()
        var continuationA: CheckedContinuation<PromptAutocompleteCatalogs, Never>?

        let catalogA = PromptAutocompleteCatalogs(
            slashCommands: [SlashCommandDescriptor(
                id: "cmd-alpha",
                slug: "alpha",
                title: "Alpha",
                source: .systemHarness(.plan),
                symbolName: "sparkles",
                summary: "A",
                executionStyle: .workflowDirective
            )]
        )
        let catalogB = PromptAutocompleteCatalogs(
            slashCommands: [SlashCommandDescriptor(
                id: "cmd-beta",
                slug: "beta",
                title: "Beta",
                source: .systemHarness(.grillMe),
                symbolName: "flame",
                summary: "B",
                executionStyle: .workflowDirective
            )]
        )

        let composer = PromptComposerStore(
            port: PromptComposerActionPort(
                loadAutocompleteCatalogs: { requestedID in
                    if requestedID == sessionA {
                        return await withCheckedContinuation { continuation in
                            continuationA = continuation
                        }
                    }
                    return catalogB
                }
            )
        )

        composer.switchSession(from: nil, to: sessionA, defaultPermissionMode: .defaultMode)
        composer.updateDraftText("Draft for A")
        composer.syncLocalPermissionMode(.turbo)

        let loadTaskA = Task {
            await composer.loadAutocompleteCatalogs(for: sessionA)
        }
        await Task.yield()

        composer.switchSession(from: sessionA, to: sessionB, defaultPermissionMode: .defaultMode)
        #expect(composer.draftText.isEmpty)
        #expect(composer.localPermissionMode == .defaultMode)

        await composer.loadAutocompleteCatalogs(for: sessionB)
        #expect(composer.slashCatalog.map(\.slug) == ["beta"])

        // Устаревший ответ для A не должен перезаписать каталоги B.
        continuationA?.resume(returning: catalogA)
        await loadTaskA.value
        #expect(composer.slashCatalog.map(\.slug) == ["beta"])

        // Возврат в A восстанавливает черновик и режим прав.
        composer.switchSession(from: sessionB, to: sessionA, defaultPermissionMode: .defaultMode)
        #expect(composer.draftText == "Draft for A")
        #expect(composer.localPermissionMode == .turbo)
    }

    @Test
    func `OrchestrationStore isolates liveActivity per sessionID`() {
        let sessionA = UUID()
        let sessionB = UUID()
        let store = OrchestrationStore(activeSessionID: sessionA)

        var activityA = PipelineLiveActivityState(isMainAgentWorking: true)
        activityA.setActiveModule(.thinking, for: .defaultRoot)
        store.applyLiveActivity(activityA, for: sessionA)
        #expect(store.liveActivity.isMainAgentWorking == true)

        Task {
            await store.loadOrchestration(for: sessionB)
        }
        // Сразу после переключения на B активность B должна быть .idle, а у A сохраняться.
        store.applyLiveActivity(.idle, for: sessionB)
        #expect(store.liveActivity(for: sessionB) == .idle)
        #expect(store.liveActivity(for: sessionA).isMainAgentWorking == true)
    }

    @Test
    func `DiagnosticsStore and SourceControlStore reset transient UI state on session switch`() async {
        let sessionA = UUID()
        let sessionB = UUID()

        let diagnostics = DiagnosticsStore(activeSessionID: sessionA)
        await diagnostics.loadDiagnostics(sessionID: sessionB)
        #expect(diagnostics.activeSessionID == sessionB)

        let browserSession = BrowserSessionStore(activeSessionID: sessionA, isBrowserTakeoverActive: true)
        browserSession.activateSession(sessionB)
        #expect(browserSession.activeSessionID == sessionB)
        #expect(browserSession.isBrowserTakeoverActive == false)

        let sourceControl = SourceControlStore(
            activeSessionID: sessionA,
            activeDiffDocument: PresentationPreviewSeeds.sampleDiffDocument
        )
        await sourceControl.scanChanges(sessionID: sessionB)
        #expect(sourceControl.activeSessionID == sessionB)
        #expect(sourceControl.activeDiffDocument == nil)
    }

    @Test
    func `evictSession and ModalRouter.cancelEscalations clean up per-session state`() {
        let sessionA = UUID()
        let sessionB = UUID()

        let chatStore = ChatSessionStore()
        chatStore.appendStreamingChunk("chunk A", sessionID: sessionA)
        chatStore.appendStreamingChunk("chunk B", sessionID: sessionB)
        chatStore.evictSession(sessionA)
        #expect(chatStore.liveStateBySessionID[sessionA] == nil)
        #expect(chatStore.liveStateBySessionID[sessionB]?.streamingAssistantText == "chunk B")

        let composer = PromptComposerStore()
        composer.switchSession(from: nil, to: sessionA)
        composer.updateDraftText("draft A")
        composer.switchSession(from: sessionA, to: sessionB)
        composer.updateDraftText("draft B")
        composer.evictSession(sessionA)
        #expect(composer.draftsBySessionID[sessionA] == nil)

        let orchestration = OrchestrationStore()
        orchestration.applyLiveActivity(PipelineLiveActivityState(isMainAgentWorking: true), for: sessionA)
        orchestration.applyLiveActivity(PipelineLiveActivityState(isMainAgentWorking: true), for: sessionB)
        orchestration.evictSession(sessionA)
        #expect(orchestration.liveActivityBySessionID[sessionA] == nil)
        #expect(orchestration.liveActivityBySessionID[sessionB]?.isMainAgentWorking == true)

        let modalRouter = ModalRouter()
        var resolvedA: AgentEscalationResolution?
        var resolvedB: AgentEscalationResolution?
        modalRouter.enqueueEscalation(
            .mcp(MCPUserEscalationRequest(
                sessionID: sessionA,
                serverID: "s1",
                serverTitle: "S1",
                kind: .urlElicitation(url: "https://example.com", purpose: "Auth")
            ))
        ) { resolvedA = $0 }
        modalRouter.enqueueEscalation(
            .mcp(MCPUserEscalationRequest(
                sessionID: sessionB,
                serverID: "s2",
                serverTitle: "S2",
                kind: .urlElicitation(url: "https://example.com", purpose: "Auth")
            ))
        ) { resolvedB = $0 }

        modalRouter.cancelEscalations(for: sessionA)
        #expect(resolvedA == .deny)
        #expect(resolvedB == nil)
        #expect(modalRouter.escalationQueueCount == 1)
        #expect(modalRouter.pendingEscalation?.sessionID == sessionB)
    }

    @Test
    func `ChatSessionStore isolates FIFO queue, pause state, and thinking actors across session switch`() async {
        let sessionA = UUID()
        let sessionB = UUID()
        let manifestA = makeManifest(sessionID: sessionA, title: "Chat A")
        let manifestB = makeManifest(sessionID: sessionB, title: "Chat B")
        let port = ChatSessionActionPort(
            loadTimeline: { requestedID, _ in
                if requestedID == sessionA {
                    return ChatTimelineSnapshot(manifest: manifestA, messages: [])
                }
                return ChatTimelineSnapshot(manifest: manifestB, messages: [])
            }
        )
        let store = ChatSessionStore(
            initialSnapshot: ChatTimelineSnapshot(manifest: manifestA),
            port: port
        )

        store.mutateLiveState(for: sessionA) {
            $0.isTurnInFlight = true
            $0.isQueuePaused = true
        }
        await store.enqueueOrSubmit(PromptTurnSubmission(prompt: "Queued in A"))
        store.setActorThinking(actorTag: .defaultRoot, moduleSlot: .thinking, sessionID: sessionA)

        await store.loadTimeline(sessionID: sessionB)
        #expect(store.queuedPrompts.isEmpty)
        #expect(store.isQueuePaused == false)
        #expect(store.thinkingActors.isEmpty)

        await store.loadTimeline(sessionID: sessionA)
        #expect(store.queuedPrompts.map(\.prompt) == ["Queued in A"])
        #expect(store.isQueuePaused == true)
        #expect(store.thinkingActors.count == 1)
        #expect(store.thinkingActors.first?.actorTag == .defaultRoot)
    }

    @Test
    func `Быстрое переключение S1 -> S2 очищает старый таймлайн, буферизует живые события S2 и маршрутизирует промпт строго в S2`(
    ) async {
        let sessionA = UUID()
        let sessionB = UUID()
        let manifestA = makeManifest(sessionID: sessionA, title: "Session A")
        let manifestB = makeManifest(sessionID: sessionB, title: "Session B")
        let oldMessageA = ConversationMessage(role: .agent, text: "Old A")
        var continuationB: CheckedContinuation<ChatTimelineSnapshot, Never>?
        var submittedSessionIDs: [UUID] = []
        let port = ChatSessionActionPort(
            loadTimeline: { requestedID, _ in
                if requestedID == sessionA {
                    return ChatTimelineSnapshot(manifest: manifestA, messages: [oldMessageA])
                }
                return await withCheckedContinuation { continuationB = $0 }
            },
            submitTurn: { requestedID, _ in
                submittedSessionIDs.append(requestedID)
                return ChatTimelineSnapshot(manifest: manifestB, messages: [])
            }
        )
        let chatStore = ChatSessionStore(
            initialSnapshot: ChatTimelineSnapshot(manifest: manifestA, messages: [oldMessageA]),
            port: port
        )
        let composer = PromptComposerStore()
        composer.switchSession(from: nil, to: sessionB, defaultPermissionMode: .defaultMode)
        composer.updateDraftText("Prompt for B")
        let dispatcher = WorkbenchEventDispatcher(chatSession: chatStore, promptComposer: composer)

        chatStore.prepareForSessionSwitch(sessionB)
        #expect(chatStore.messages.isEmpty)

        let loadTaskB = Task { await chatStore.loadTimeline(sessionID: sessionB) }
        await Task.yield()
        chatStore.applySessionEvent(AgentSessionEvent(
            sessionID: sessionB,
            actorTag: .defaultRoot,
            payload: .agentResponseEmitted(responsePreview: "Live B buffered", blobReference: nil)
        ))
        #expect(chatStore.messages.isEmpty)

        continuationB?.resume(returning: ChatTimelineSnapshot(manifest: manifestB, messages: []))
        await loadTaskB.value
        #expect(chatStore.messages.map(\.text) == ["Live B buffered"])

        dispatcher.dispatch(.submitCurrentPrompt(sessionID: sessionB))
        for _ in 0 ..< 50 where submittedSessionIDs.isEmpty {
            await Task.yield()
        }
        #expect(submittedSessionIDs == [sessionB])
    }

    @Test
    func `DiagnosticsStore сохраняет securityAuditEvents при перезагрузке снапшота и удерживает isLoading при перекрывающихся запросах`(
    ) async {
        let sessionA = UUID()
        let sessionB = UUID()
        var continuationA: CheckedContinuation<DiagnosticsSnapshot, Never>?
        var continuationB: CheckedContinuation<DiagnosticsSnapshot, Never>?

        let store = DiagnosticsStore(
            activeSessionID: sessionA,
            port: DiagnosticsActionPort(
                loadDiagnostics: { requestedID in
                    if requestedID == sessionA {
                        return await withCheckedContinuation { continuationA = $0 }
                    }
                    return await withCheckedContinuation { continuationB = $0 }
                }
            )
        )

        let auditEvent = SecurityAuditEvent(
            sessionID: sessionA,
            kind: .egressDomainBlocked,
            summary: "Blocked evil.example"
        )
        store.appendSecurityAuditEvent(auditEvent)
        store.applySnapshot(DiagnosticsSnapshot(logs: [], artifacts: []))
        #expect(store.securityAuditEvents.map(\.id) == [auditEvent.id])

        let loadTaskA = Task { await store.loadDiagnostics(sessionID: sessionA) }
        await Task.yield()
        let loadTaskB = Task { await store.loadDiagnostics(sessionID: sessionB) }
        await Task.yield()
        #expect(store.isLoading == true)

        continuationA?.resume(returning: DiagnosticsSnapshot(logs: [], artifacts: []))
        await loadTaskA.value
        #expect(store.isLoading == true)

        continuationB?.resume(returning: DiagnosticsSnapshot(logs: [], artifacts: []))
        await loadTaskB.value
        #expect(store.isLoading == false)
    }

    @Test
    func `SessionLiveStateModel isolates per-session streams, deduplicates events in Set and cancels stickyDismissTask on evict`(
    ) async {
        let sessionA = UUID()
        let sessionB = UUID()
        let manifestA = makeManifest(sessionID: sessionA, title: "Session A")
        let manifestB = makeManifest(sessionID: sessionB, title: "Session B")
        var stickyContinuation: CheckedContinuation<Void, Never>?

        let port = ChatSessionActionPort(
            loadTimeline: { requestedID, _ in
                requestedID == sessionA
                    ? ChatTimelineSnapshot(manifest: manifestA, messages: [])
                    : ChatTimelineSnapshot(manifest: manifestB, messages: [])
            },
            dismissStickyMode: { _ in
                await withCheckedContinuation { cont in
                    stickyContinuation = cont
                }
            }
        )
        let store = ChatSessionStore(
            initialSnapshot: ChatTimelineSnapshot(manifest: manifestA),
            port: port
        )

        // 1. In-place live delta on sessionB must not mutate sessionA's activeLiveState
        store.appendStreamingChunk("Background chunk", sessionID: sessionB)
        #expect(store.activeLiveState.streamingResponses.isEmpty)
        #expect(store.liveStateBySessionID[sessionB]?.streamingAssistantText == "Background chunk")

        // 2. Active session delta appends in-place cleanly
        store.appendStreamingChunk("Hello ", sessionID: sessionA)
        store.appendStreamingChunk("world", sessionID: sessionA)
        #expect(store.activeLiveState.streamingAssistantText == "Hello world")

        // 3. O(1) Set<UUID> deduplication drops repeated event IDs
        let event = AgentSessionEvent(
            sessionID: sessionA,
            actorTag: .defaultRoot,
            payload: .stickyModeChanged(mode: SessionStickySlashMode(commandKind: .plan))
        )
        #expect(store.acceptsIncomingEvent(event) == true)
        store.applySessionEvent(event)
        #expect(store.acceptsIncomingEvent(event) == false)

        // 4. stickyDismissTaskBySessionID cancels cleanly on evictSession
        await store.loadTimeline(sessionID: sessionB)
        store.applySessionEvent(AgentSessionEvent(
            sessionID: sessionB,
            actorTag: .defaultRoot,
            payload: .stickyModeChanged(mode: SessionStickySlashMode(commandKind: .plan))
        ))
        store.dismissStickyMode()
        #expect(store.stickyDismissTaskBySessionID[sessionB] != nil)
        await store.loadTimeline(sessionID: sessionA)
        store.evictSession(sessionB)
        #expect(store.stickyDismissTaskBySessionID[sessionB] == nil)
        #expect(store.liveStateBySessionID[sessionB] == nil)
        stickyContinuation?.resume()
    }
}
