// ABOUTME: PresentationStateTests/ChatAndPromptComposerStoresTests.swift
// ROLE: Модульные тесты автодополнения / и @ в PromptComposerStore, изоляции ввода и стриминга/отката в ChatSessionStore.
// BOUNDARIES: Запрещены обращения к файловой системе, аудиоустройствам и сетевым провайдерам LLM.
// CONTEXT: spec/phase-3a-state-and-adapters-sdd.md (Раздел 4, Веха 2 — Слайс 3A.2a)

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
}

@Suite("PromptComposerStore & ChatSessionStore Isolation and Flows")
struct ChatAndPromptComposerStoresTests {
    @Test("PromptComposerStore resolves / and @ autocomplete via ComposerTriggerScanner and resets on consumeSubmission")
    func autocompleteInsertionAndSubmissionReset() async throws {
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

        let submission = try #require(composer.consumeSubmission(actorTag: .mainAgent))
        #expect(submission.actorTag == .mainAgent)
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

    @Test("Keystrokes in PromptComposerStore never invalidate observation tracking on ChatSessionStore")
    func keystrokeIsolationBetweenComposerAndChatTimeline() {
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
        // Удаление inline-токена из текста также синхронизирует selectedMentions внутри composerStore, не трогая chatStore.
        composerStore.updateDraftText(ChatAndComposerTestTokens.editedDraftRemovingMention)

        #expect(composerStore.selectedMentions.isEmpty)
        #expect(!box.didInvalidateChatTimeline)
    }

    @Test("ChatSessionStore accumulates streaming chunks, applies session events, and executes rollbackToUserPrompt")
    func chatSessionStreamingEventsAndRollbackUndo() async throws {
        var capturedRollbackArgs: (UUID, UUID, AgentActorTag, Bool)?

        var port = ChatSessionActionPort.previewMock
        port.rollbackToUserPrompt = { sessionID, userEventID, actorTag, revertFiles in
            capturedRollbackArgs = (sessionID, userEventID, actorTag, revertFiles)
            return ChatTimelineSnapshot(
                manifest: PresentationPreviewSeeds.sampleSessions.first,
                messages: PresentationPreviewSeeds.sampleMessages,
                events: PresentationPreviewSeeds.sampleEvents
            )
        }

        let store = ChatSessionStore(port: port)
        await store.loadTimeline(sessionID: PresentationPreviewSeeds.projectSessionID)
        #expect(store.messages.count == 2)

        // 1. Потоковые дельты reasoning и assistant + смена активного когнитивного слота.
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
                == ChatAndComposerTestTokens.streamingReasoningChunk1 + ChatAndComposerTestTokens.streamingReasoningChunk2
        )
        #expect(
            store.streamingAssistantText
                == ChatAndComposerTestTokens.streamingAssistantChunk1 + ChatAndComposerTestTokens.streamingAssistantChunk2
        )

        // 2. Входящие события сессии материализуются в таймлайн, активируют /grill-me и сбрасывают стриминг.
        let secondPromptID = UUID()
        let userEvent = AgentSessionEvent(
            id: secondPromptID,
            sessionID: PresentationPreviewSeeds.projectSessionID,
            actorTag: .mainAgent,
            payload: .userPromptSubmitted(
                promptPreview: ChatAndComposerTestTokens.secondTurnPrompt,
                blobReference: nil
            )
        )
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
        let agentEvent = AgentSessionEvent(
            sessionID: PresentationPreviewSeeds.projectSessionID,
            actorTag: .mainAgent,
            payload: .agentResponseEmitted(
                responsePreview: ChatAndComposerTestTokens.secondTurnResponse,
                blobReference: nil,
                hasFileChangesInTurn: true,
                grillQuestion: grillPayload
            )
        )

        store.applySessionEvent(userEvent)
        // Дубликат того же ID игнорируется идемпотентно.
        store.applySessionEvent(userEvent)
        store.applySessionEvent(agentEvent)

        #expect(store.messages.count == 4)
        #expect(!store.isTurnInFlight)
        #expect(store.streamingAssistantText.isEmpty)
        #expect(store.pendingGrillPayload == grillPayload)

        // 3. Подготовка состояния подтверждения Undo и откат чекпоинта с откатом файловых правок.
        store.prepareUndoConfirmation(for: secondPromptID)
        let undoState = try #require(store.pendingUndoConfirmation)
        #expect(undoState.messageID == secondPromptID)
        #expect(undoState.hasFileChangesFromTurnOnward)
        #expect(undoState.revertFileChanges)

        let confirmed = await store.confirmPendingUndo()
        #expect(confirmed?.messageID == secondPromptID)
        #expect(store.pendingUndoConfirmation == nil)
        #expect(store.messages.count == 2)

        let recordedRollback = try #require(capturedRollbackArgs)
        #expect(recordedRollback.0 == PresentationPreviewSeeds.projectSessionID)
        #expect(recordedRollback.1 == secondPromptID)
        #expect(recordedRollback.2 == .mainAgent)
        #expect(recordedRollback.3 == true)
    }
}
