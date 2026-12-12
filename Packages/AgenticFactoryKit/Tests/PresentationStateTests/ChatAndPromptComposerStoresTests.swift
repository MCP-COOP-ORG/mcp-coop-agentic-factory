// ABOUTME: PresentationStateTests/ChatAndPromptComposerStoresTests.swift
// ROLE: Модульные тесты автодополнения / и @ в PromptComposerStore, изоляции ввода и стриминга/отката в ChatSessionStore.
// BOUNDARIES: Запрещены обращения к файловой системе, аудиоустройствам и сетевым провайдерам LLM.
// CONTEXT: Тестовый сьют PresentationStateTests пакета AgenticFactoryKit.

import Domain
import Foundation
import Observation
import PresentationState
import Testing

private enum ChatAndComposerTestTokens {
    static let slashPrefixInput = "/pl"
    static let expectedSlashAppliedDraft = "/plan "
    static let mentionPromptPrefix = "/plan Inspect @Pack"
    static let expectedCombinedDraft = "/plan Inspect @Packages/AgenticFactoryKit/Package.swift "
    static let editedDraftRemovingMention = "/plan Inspect architecture"
    static let streamingReasoningChunk1 = "Checking module walls... "
    static let streamingReasoningChunk2 = "Verified clean."
    static let streamingAssistantChunk1 = "Implemented "
    static let streamingAssistantChunk2 = "Phase 3A stores."
    static let grillPromptQuestion = "Which isolation strategy should be used?"
    static let grillOptionID = "opt-main-actor"
    static let grillOptionTitle = "Default MainActor Isolation"
    static let secondTurnPrompt = "Apply second turn refactor"
    static let secondTurnResponse = "Applied changes to workspace."
    static let bareAtTrigger = "@"
    static let fuzzyAtQuery = "@Agent"
    static let midTextAtDraft = "Check @ please"
    static let midTextAtLocation = 6
    static let midTextCaretAfterAt = 7
    static let planSlug = "plan"
}

@Suite("PromptComposerStore & ChatSessionStore Isolation and Flows")
struct ChatAndPromptComposerStoresTests {
    @Test
    func `PromptComposerStore resolves / and @ autocomplete via ComposerTriggerScanner and resets on consumeSubmission`(
    ) async throws {
        let composer = PromptComposerStore(port: .previewMock)
        await composer.loadAutocompleteCatalogs(for: PresentationPreviewSeeds.projectSessionID)

        // 1. Автодополнение `/` слэш-команды.
        composer.updateDraftText(ChatAndComposerTestTokens.slashPrefixInput)
        #expect(composer.activeSlashMatch?.query == "pl")
        #expect(composer.filteredSlashCommands.map(\.slug) == [BuiltInSlashCommandKind.plan.rawValue])

        let planCommand = try #require(composer.filteredSlashCommands.first)
        composer.applySlashCandidate(planCommand)
        #expect(composer.draftText == ChatAndComposerTestTokens.expectedSlashAppliedDraft)
        #expect(composer.activeSlashMatch == nil)
        #expect(composer.filteredSlashCommands.isEmpty)

        // 2. Автодополнение `@`-меншена поверх набранного текста.
        composer.updateDraftText(ChatAndComposerTestTokens.mentionPromptPrefix)
        #expect(composer.activeAtMentionMatch?.query == "Pack")
        #expect(composer.filteredAtMentions.count == 1)

        let fileCandidate = try #require(composer.filteredAtMentions.first)
        composer.applyAtMentionCandidate(fileCandidate)
        #expect(composer.draftText == ChatAndComposerTestTokens.expectedCombinedDraft)
        #expect(composer.selectedMentions.count == 1)
        #expect(composer.activeAtMentionMatch == nil)

        // 3. Добавление вложения и атомарное извлечение пакета отправки.
        await composer.pickAttachments(mode: .files)
        #expect(composer.attachments.count == 1)

        let submission = try #require(composer.consumeSubmission(actorTag: .defaultRoot))
        #expect(submission.actorTag == .defaultRoot)
        #expect(submission.resolvedMentions.count == 1)
        #expect(submission.attachmentURLs == [PresentationPreviewSeeds.sampleAttachmentURL])
        #expect(submission.invokedSlashCommand?.explicitDescriptor?.slug == BuiltInSlashCommandKind.plan.rawValue)
        #expect(submission.invokedSlashCommand?.blocksMutatingToolsInTurn == true)

        // Стор инпута полностью очищен после отправки.
        #expect(composer.draftText.isEmpty)
        #expect(composer.selectedMentions.isEmpty)
        #expect(composer.attachments.isEmpty)
        #expect(composer.consumeSubmission() == nil)
    }

    @Test
    func `Keystrokes in PromptComposerStore never invalidate observation tracking on ChatSessionStore`() {
        let chatStore = ChatSessionStore.previewMock()
        let composerStore = PromptComposerStore.previewMock()

        final class InvalidationBox {
            var didInvalidateChatTimeline = false
        }
        let box = InvalidationBox()

        withObservationTracking {
            _ = chatStore.messages
            _ = chatStore.streamingAssistantText
            _ = chatStore.isTurnInFlight
        } onChange: {
            MainActor.assumeIsolated {
                box.didInvalidateChatTimeline = true
            }
        }

        composerStore.updateDraftText(ChatAndComposerTestTokens.slashPrefixInput)
        composerStore.updateDraftText(ChatAndComposerTestTokens.mentionPromptPrefix)
        if let candidate = composerStore.filteredAtMentions.first {
            composerStore.applyAtMentionCandidate(candidate)
        }
        // Удаление inline-токена из текста также синхронизирует selectedMentions внутри composerStore, не трогая
        // chatStore.
        composerStore.updateDraftText(ChatAndComposerTestTokens.editedDraftRemovingMention)

        #expect(composerStore.selectedMentions.isEmpty)
        #expect(!box.didInvalidateChatTimeline)
    }

    private struct CapturedRollbackArgs {
        let sessionID: UUID
        let userEventID: UUID
        let actorTag: AgentActorTag
        let revertFiles: Bool
    }

    @Test
    func `ChatSessionStore accumulates streaming chunks, applies session events, and executes rollbackToUserPrompt`(
    ) async throws {
        var capturedRollbackArgs: CapturedRollbackArgs?

        var port = ChatSessionActionPort.previewMock
        port.rollbackToUserPrompt = { sessionID, userEventID, actorTag, revertFiles in
            capturedRollbackArgs = CapturedRollbackArgs(
                sessionID: sessionID,
                userEventID: userEventID,
                actorTag: actorTag,
                revertFiles: revertFiles
            )
            return ChatTimelineSnapshot(
                manifest: PresentationPreviewSeeds.sampleSessions.first,
                messages: PresentationPreviewSeeds.sampleMessages,
                events: PresentationPreviewSeeds.sampleEvents
            )
        }

        let store = ChatSessionStore(port: port)
        await store.loadTimeline(sessionID: PresentationPreviewSeeds.projectSessionID)
        #expect(store.messages.count == 2)

        assertStreamingChunksAccumulation(in: store)

        // 2. Входящие события сессии материализуются в таймлайн, активируют /grill-me и сбрасывают стриминг.
        let secondPromptID = UUID()
        let grillPayload = InteractiveGrillQuestionPayload(
            question: ChatAndComposerTestTokens.grillPromptQuestion,
            options: [
                InteractiveGrillOption(
                    id: ChatAndComposerTestTokens.grillOptionID,
                    title: ChatAndComposerTestTokens.grillOptionTitle,
                    isRecommended: true
                )
            ]
        )
        let (userEvent, agentEvent) = makeSecondTurnEvents(secondPromptID: secondPromptID, grillPayload: grillPayload)

        store.applySessionEvent(userEvent)
        store.applySessionEvent(userEvent)
        store.applySessionEvent(agentEvent)

        #expect(store.messages.count == 4)
        #expect(!store.isTurnInFlight)
        #expect(store.streamingAssistantText.isEmpty)
        #expect(store.pendingGrillPayload == grillPayload)

        // 3. Подготовка состояния подтверждения Undo (чекбокс файлов всегда false по умолчанию) и явный откат.
        store.prepareUndoConfirmation(for: secondPromptID)
        let undoState = try #require(store.pendingUndoConfirmation)
        #expect(undoState.messageID == secondPromptID)
        #expect(undoState.hasFileChangesFromTurnOnward)
        #expect(!undoState.revertFileChanges)
        store.pendingUndoConfirmation?.revertFileChanges = true

        let confirmed = await store.confirmPendingUndo()
        #expect(confirmed?.messageID == secondPromptID)
        #expect(store.pendingUndoConfirmation == nil)
        #expect(store.messages.count == 2)

        let recordedRollback = try #require(capturedRollbackArgs)
        #expect(recordedRollback.sessionID == PresentationPreviewSeeds.projectSessionID)
        #expect(recordedRollback.userEventID == secondPromptID)
        #expect(recordedRollback.actorTag == .defaultRoot)
        #expect(recordedRollback.revertFiles == true)
    }

    private func assertStreamingChunksAccumulation(in store: ChatSessionStore) {
        store.setActiveModuleSlot(.thinking)
        store.appendStreamingChunk(ChatAndComposerTestTokens.streamingReasoningChunk1, isReasoning: true)
        store.appendStreamingChunk(ChatAndComposerTestTokens.streamingReasoningChunk2, isReasoning: true)
        store.setActiveModuleSlot(.execution)
        store.appendStreamingChunk(ChatAndComposerTestTokens.streamingAssistantChunk1)
        store.appendStreamingChunk(ChatAndComposerTestTokens.streamingAssistantChunk2)

        #expect(store.isTurnInFlight)
        #expect(store.activeModuleSlot == .execution)
        #expect(
            store.streamingReasoningText
                == ChatAndComposerTestTokens.streamingReasoningChunk1 + ChatAndComposerTestTokens
                .streamingReasoningChunk2
        )
        #expect(
            store.streamingAssistantText
                == ChatAndComposerTestTokens.streamingAssistantChunk1 + ChatAndComposerTestTokens
                .streamingAssistantChunk2
        )
    }

    private func makeSecondTurnEvents(
        secondPromptID: UUID,
        grillPayload: InteractiveGrillQuestionPayload
    ) -> (AgentSessionEvent, AgentSessionEvent) {
        let userEvent = AgentSessionEvent(
            id: secondPromptID,
            sessionID: PresentationPreviewSeeds.projectSessionID,
            actorTag: .defaultRoot,
            payload: .userPromptSubmitted(
                promptPreview: ChatAndComposerTestTokens.secondTurnPrompt,
                blobReference: nil
            )
        )
        let agentEvent = AgentSessionEvent(
            sessionID: PresentationPreviewSeeds.projectSessionID,
            actorTag: .defaultRoot,
            payload: .agentResponseEmitted(
                responsePreview: ChatAndComposerTestTokens.secondTurnResponse,
                blobReference: nil,
                hasFileChangesInTurn: true,
                grillQuestion: grillPayload
            )
        )
        return (userEvent, agentEvent)
    }

    @Test
    func `PromptComposerStore: гибридное меню/подменю @, клавиатурная навигация и подавление Esc`() {
        let store = PromptComposerStore(initialCatalogs: .previewSample)

        // 1. Пустой @ показывает только реально наполненные категории из каталога.
        store.updateDraftText(
            ChatAndComposerTestTokens.bareAtTrigger,
            cursorUTF16Offset: ChatAndComposerTestTokens.bareAtTrigger.utf16.count
        )
        #expect(store.isAutocompletePaletteVisible)
        #expect(store.isAtMentionQueryEmpty)
        let categories = store.availableAtMentionCategories
        #expect(!categories.isEmpty)
        #expect(store.openSubmenuCategory == nil)

        // 2. Стрелка вправо открывает каскадное подменю для выделенной категории.
        #expect(store.openAutocompleteSubmenu())
        #expect(store.openSubmenuCategory == categories[0])
        #expect(!store.submenuAtMentionCandidates.isEmpty)

        // 3. Первый Esc закрывает только подменю, оставляя основное меню открытым.
        store.dismissAutocompletePalette()
        #expect(store.openSubmenuCategory == nil)
        #expect(store.isAutocompletePaletteVisible)

        // 4. Второй Esc закрывает палитру и подавляет повторное открытие на том же триггере.
        store.dismissAutocompletePalette()
        #expect(!store.isAutocompletePaletteVisible)
        store.updateCursorUTF16Offset(ChatAndComposerTestTokens.bareAtTrigger.utf16.count)
        #expect(!store.isAutocompletePaletteVisible)

        // 5. Непустой запрос схлопывает подменю в плоский fuzzy-список; подтверждение вставляет @token.
        store.updateDraftText(
            ChatAndComposerTestTokens.fuzzyAtQuery,
            cursorUTF16Offset: ChatAndComposerTestTokens.fuzzyAtQuery.utf16.count
        )
        #expect(store.isAutocompletePaletteVisible)
        #expect(!store.isAtMentionQueryEmpty)
        #expect(store.openSubmenuCategory == nil)
        #expect(store.confirmAutocompleteSelection())
        #expect(!store.isAutocompletePaletteVisible)
        #expect(!store.selectedMentions.isEmpty)
    }

    @Test
    func `PromptComposerStore: детект @ по реальной каретке в середине текста и dismissStickyMode`() async {
        let store = PromptComposerStore(initialCatalogs: .previewSample)
        let midText = ChatAndComposerTestTokens.midTextAtDraft
        store.updateDraftText(midText, cursorUTF16Offset: ChatAndComposerTestTokens.midTextCaretAfterAt)
        #expect(store.activeAtMentionMatch?.atUTF16Location == ChatAndComposerTestTokens.midTextAtLocation)
        #expect(store.isAtMentionQueryEmpty)

        // Перемещение каретки в конец фразы закрывает палитру.
        store.updateCursorUTF16Offset(midText.utf16.count)
        #expect(!store.isAutocompletePaletteVisible)

        // Сброс липкого режима Read-Only (AC-5).
        var dismissedSessionID: UUID?
        let sticky = SessionStickySlashMode(
            commandKind: .plan,
            slug: ChatAndComposerTestTokens.planSlug,
            blocksMutatingTools: true
        )
        let snapshot = ChatTimelineSnapshot(
            manifest: PresentationPreviewSeeds.sampleSessions.first,
            messages: [],
            events: [],
            activeStickyMode: sticky
        )
        let sessionStore = ChatSessionStore(
            initialSnapshot: snapshot,
            port: ChatSessionActionPort(
                dismissStickyMode: { sessionID in
                    dismissedSessionID = sessionID
                }
            )
        )
        #expect(sessionStore.activeStickyMode == sticky)
        sessionStore.dismissStickyMode()
        #expect(sessionStore.activeStickyMode == nil)
        await Task.yield()
        #expect(dismissedSessionID == PresentationPreviewSeeds.projectSessionID)
    }

    @Test
    func `PromptComposerStore: защита тачпад-скролла (hover vs keyboardScrollNonce), фильтрация пустых категорий и навигация подменю`(
    ) throws {
        // 1. В ограниченном каталоге (например, Scratch) видны только реально наполненные категории, остальные скрыты.
        let singleCategory = try #require(PresentationPreviewSeeds.sampleAtMentions.first?.category)
        let limitedCatalog = PromptAutocompleteCatalogs(
            slashCommands: [],
            atMentions: PresentationPreviewSeeds.sampleAtMentions.filter { $0.category == singleCategory }
        )
        let limitedStore = PromptComposerStore(initialCatalogs: limitedCatalog)
        limitedStore.updateDraftText(
            ChatAndComposerTestTokens.bareAtTrigger,
            cursorUTF16Offset: ChatAndComposerTestTokens.bareAtTrigger.utf16.count
        )
        #expect(limitedStore.availableAtMentionCategories == [singleCategory])

        // 2. Ховер не инкрементирует keyboardScrollNonce (не дёргает ScrollViewReader), а ↑/↓ инкрементируют.
        let store = PromptComposerStore(initialCatalogs: .previewSample)
        store.updateDraftText(
            ChatAndComposerTestTokens.bareAtTrigger,
            cursorUTF16Offset: ChatAndComposerTestTokens.bareAtTrigger.utf16.count
        )
        let initialNonce = store.keyboardScrollNonce
        store.highlightPrimaryIndex(1)
        #expect(store.keyboardScrollNonce == initialNonce)

        store.moveAutocompleteSelectionDown()
        #expect(store.keyboardScrollNonce == initialNonce + 1)

        // 3. Вход в подменю (→), навигация внутри него (↓/ховер) и выход (←).
        store.highlightPrimaryIndex(0)
        #expect(store.openAutocompleteSubmenu())
        let nonceBeforeSubmenuHover = store.keyboardScrollNonce
        store.highlightSubmenuIndex(0)
        #expect(store.keyboardScrollNonce == nonceBeforeSubmenuHover)
        store.moveAutocompleteSelectionDown()
        #expect(store.keyboardScrollNonce == nonceBeforeSubmenuHover + 1)
        #expect(store.closeAutocompleteSubmenu())
        #expect(store.openSubmenuCategory == nil)
    }

    @Test
    func `confirmPlanProceed clears activeStickyMode, persists dismissal before submitTurn, and sends Proceed`() async {
        let sessionID = PresentationPreviewSeeds.projectSessionID
        var callLog: [String] = []
        var submittedStickyModeDuringProceed: SessionStickySlashMode?
        var storeRef: ChatSessionStore?

        let port = ChatSessionActionPort(
            submitTurn: { _, submission in
                callLog.append("submit:\(submission.prompt)")
                submittedStickyModeDuringProceed = storeRef?.activeStickyMode
                var next = ChatTimelineSnapshot.previewSample
                next.activeStickyMode = nil
                return next
            },
            dismissStickyMode: { sid in
                if sid == sessionID {
                    callLog.append("dismiss")
                }
            },
            recordInteractiveOutcome: { _, _, _, outcome in
                if outcome == .planConfirmed {
                    callLog.append("outcome")
                }
            }
        )

        let planMessage = ConversationMessage(
            role: .agent,
            text: "## Plan\n1. Do work cleanly.",
            hasActionablePlanArtifact: true,
            actorTag: .defaultRoot
        )
        let snapshot = ChatTimelineSnapshot(
            manifest: PresentationPreviewSeeds.sampleSessions.first,
            messages: [planMessage],
            events: [],
            activeStickyMode: SessionStickySlashMode(commandKind: .plan, slug: "plan", blocksMutatingTools: true)
        )
        let store = ChatSessionStore(initialSnapshot: snapshot, port: port)
        store.pendingPlanConfirmationMessageID = planMessage.id
        storeRef = store

        await store.confirmPlanProceed(prompt: "Proceed with approved plan")

        #expect(store.activeStickyMode == nil)
        #expect(store.pendingPlanConfirmationMessageID == nil)
        #expect(submittedStickyModeDuringProceed == nil)
        #expect(callLog == ["dismiss", "outcome", "submit:Proceed with approved plan"])
    }

    @Test
    func `Switching sessions isolates activeStickyMode immediately without leaking previous session chip`(
    ) async throws {
        let sessionA = PresentationPreviewSeeds.projectSessionID
        let sessionB = UUID()
        let manifestA = try #require(PresentationPreviewSeeds.sampleSessions.first)
        let manifestB = AgentSessionManifest(
            sessionID: sessionB,
            title: "Session B",
            authority: manifestA.authority
        )
        let snapshotA = ChatTimelineSnapshot(
            manifest: manifestA,
            messages: [],
            events: [],
            activeStickyMode: SessionStickySlashMode(commandKind: .grillMe, slug: "grill-me", blocksMutatingTools: true)
        )
        let snapshotB = ChatTimelineSnapshot(
            manifest: manifestB,
            messages: [],
            events: [],
            activeStickyMode: SessionStickySlashMode(commandKind: .plan, slug: "plan", blocksMutatingTools: true)
        )

        let port = ChatSessionActionPort(
            loadTimeline: { sid, _ in
                if sid == sessionA {
                    return snapshotA
                }
                return snapshotB
            }
        )
        let store = ChatSessionStore(initialSnapshot: snapshotA, port: port)
        #expect(store.activeStickyMode?.commandKind == .grillMe)

        await store.loadTimeline(sessionID: sessionB)
        #expect(store.activeStickyMode?.commandKind == .plan)

        await store.loadTimeline(sessionID: sessionA)
        #expect(store.activeStickyMode?.commandKind == .grillMe)
    }

    @Test
    func `PromptComposerStore cycles permission modes with MicroVM gating and increments editorFocusNonce`() {
        let store = PromptComposerStore()
        #expect(store.editorFocusNonce == 0)
        store.requestEditorFocus()
        store.requestEditorFocus()
        #expect(store.editorFocusNonce == 2)

        // Без готового Micro-VM .turbo пропускается: defaultMode -> requestReview -> defaultMode.
        #expect(store.localPermissionMode == .defaultMode)
        store.cycleLocalPermissionMode(isMicroVMReady: false)
        #expect(store.localPermissionMode == .requestReview)
        store.cycleLocalPermissionMode(isMicroVMReady: false)
        #expect(store.localPermissionMode == .defaultMode)

        // При готовом Micro-VM в цикл включается .turbo.
        store.cycleLocalPermissionMode(isMicroVMReady: true)
        #expect(store.localPermissionMode == .turbo)
        store.cycleLocalPermissionMode(isMicroVMReady: true)
        #expect(store.localPermissionMode == .requestReview)
    }
}
