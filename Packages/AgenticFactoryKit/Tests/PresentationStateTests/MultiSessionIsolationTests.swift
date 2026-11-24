// ABOUTME: PresentationStateTests/MultiSessionIsolationTests.swift
// ROLE: Модульные тесты per-session изоляции live-буферов, черновиков композера и stale-await guards при переключении чатов.
// BOUNDARIES: Запрещены обращения к файловой системе и сети; проверяются только контракты PresentationState.
// CONTEXT: Тестовый сьют PresentationStateTests пакета AgenticFactoryKit.

import Domain
import Foundation
import PresentationState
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
        composer.localPermissionMode = .turbo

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
        activityA.setActiveModule(.thinking, for: .mainAgent)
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

        let diagnostics = DiagnosticsStore(activeSessionID: sessionA, isBrowserTakeoverActive: true)
        await diagnostics.loadDiagnostics(sessionID: sessionB)
        #expect(diagnostics.activeSessionID == sessionB)
        #expect(diagnostics.isBrowserTakeoverActive == false)

        let sourceControl = SourceControlStore(
            activeSessionID: sessionA,
            activeDiffDocument: PresentationPreviewSeeds.sampleDiffDocument
        )
        await sourceControl.scanChanges(sessionID: sessionB)
        #expect(sourceControl.activeSessionID == sessionB)
        #expect(sourceControl.activeDiffDocument == nil)
    }
}
