// ABOUTME: PresentationStateTests/ChatConveyorQueueTests.swift
// ROLE: Юнит-тесты FIFO-очереди промптов, паузы при ошибке/отмене, Steer, Retry и конвейерной изоляции субагентов.
// BOUNDARIES: Запрещены импорты SwiftUI, AppKit и Engine*; тестируются только PresentationState и Domain.
// CONTEXT: Модуль PresentationStateTests пакета AgenticFactoryKit.

import Domain
import Foundation
@testable import PresentationState
import Testing

@MainActor
@Suite("ChatSessionStore Conveyor Queue & Thinking")
struct ChatConveyorQueueTests {
    private enum TestError: Error, LocalizedError {
        case simulatedFailure

        var errorDescription: String? {
            "Simulated turn failure"
        }
    }

    @Test
    func `enqueueOrSubmit queues prompts while turn is in flight and preserves queue on resetStreaming`() async {
        let sessionID = PresentationPreviewSeeds.projectSessionID
        let store = ChatSessionStore(initialSnapshot: .previewSample, port: .noop)
        store.mutateLiveState(for: sessionID) { $0.isTurnInFlight = true }

        await store.enqueueOrSubmit(PromptTurnSubmission(prompt: "Second prompt"))
        await store.enqueueOrSubmit(PromptTurnSubmission(prompt: "Third prompt"))

        #expect(store.queuedPrompts.count == 2)
        #expect(store.queuedPrompts.map(\.prompt) == ["Second prompt", "Third prompt"])

        store.resetStreamingState(for: sessionID)
        #expect(store.isTurnInFlight == false)
        #expect(store.queuedPrompts.count == 2)
    }

    @Test
    func `editQueuedPrompt removes item and restores draft into PromptComposerStore`() async throws {
        let sessionID = PresentationPreviewSeeds.projectSessionID
        let composer = PromptComposerStore()
        let port = ChatSessionActionPort(
            restoreQueuedDraft: { item in
                composer.restoreDraft(from: item)
            }
        )
        let store = ChatSessionStore(initialSnapshot: .previewSample, port: port)
        store.mutateLiveState(for: sessionID) { $0.isTurnInFlight = true }

        let fileURL = URL(fileURLWithPath: "/tmp/example.swift")
        await store.enqueueOrSubmit(
            PromptTurnSubmission(prompt: "Edit me later", attachmentURLs: [fileURL])
        )
        let itemID = try #require(store.queuedPrompts.first?.id)

        store.editQueuedPrompt(id: itemID)

        #expect(store.queuedPrompts.isEmpty)
        #expect(composer.draftText == "Edit me later")
        #expect(composer.attachments.map(\.fileURL) == [fileURL])
    }

    @Test
    func `cancelTurn pauses non-empty queue, records systemStatus, and resumePausedQueue drains FIFO`() async {
        let sessionID = PresentationPreviewSeeds.projectSessionID
        var submittedPrompts: [String] = []
        var persistedErrors: [ConversationTurnErrorInfo] = []

        let port = ChatSessionActionPort(
            submitTurn: { _, submission in
                submittedPrompts.append(submission.prompt)
                return .previewSample
            },
            persistTurnFailure: { _, _, error in
                persistedErrors.append(error)
            }
        )
        let store = ChatSessionStore(initialSnapshot: .previewSample, port: port)
        store.mutateLiveState(for: sessionID) { $0.isTurnInFlight = true }
        await store.enqueueOrSubmit(PromptTurnSubmission(prompt: "Queued follow-up"))

        await store.cancelTurn()

        #expect(store.isQueuePaused == true)
        #expect(store.queuedPrompts.count == 1)
        #expect(store.messages.last?.role == .systemStatus)
        #expect(persistedErrors.last?.isCancellation == true)

        await store.resumePausedQueue()

        #expect(store.isQueuePaused == false)
        #expect(store.queuedPrompts.isEmpty)
        #expect(submittedPrompts == ["Queued follow-up"])
    }

    @Test
    func `interruptAndRunQueuedPrompt cancels active turn without pausing and runs selected prompt`() async throws {
        let sessionID = PresentationPreviewSeeds.projectSessionID
        var cancelCount = 0
        var submittedPrompts: [String] = []

        let port = ChatSessionActionPort(
            submitTurn: { _, submission in
                submittedPrompts.append(submission.prompt)
                return .previewSample
            },
            cancelTurn: { _ in
                cancelCount += 1
            }
        )
        let store = ChatSessionStore(initialSnapshot: .previewSample, port: port)
        store.mutateLiveState(for: sessionID) { $0.isTurnInFlight = true }
        await store.enqueueOrSubmit(PromptTurnSubmission(prompt: "First queued"))
        await store.enqueueOrSubmit(PromptTurnSubmission(prompt: "Urgent steer"))
        let urgentID = try #require(store.queuedPrompts.last?.id)

        await store.interruptAndRunQueuedPrompt(id: urgentID)

        #expect(cancelCount == 1)
        #expect(store.isQueuePaused == false)
        #expect(submittedPrompts == ["Urgent steer", "First queued"])
        #expect(store.queuedPrompts.isEmpty)
    }

    @Test
    func `Subagent response does not clear main agent active turn or thinking state`() {
        let sessionID = PresentationPreviewSeeds.projectSessionID
        let store = ChatSessionStore(initialSnapshot: .previewSample, port: .noop)
        store.mutateLiveState(for: sessionID) { $0.isTurnInFlight = true }
        store.setActorThinking(actorTag: .defaultRoot, moduleSlot: .thinking, sessionID: sessionID)
        store.setActorThinking(
            actorTag: AgentInstanceID(roleSlug: "explorer"),
            moduleSlot: .thinking,
            sessionID: sessionID
        )

        let subagentEvent = AgentSessionEvent(
            sessionID: sessionID,
            actorTag: AgentInstanceID(roleSlug: "explorer"),
            payload: .agentResponseEmitted(responsePreview: "Subagent result", blobReference: nil)
        )
        store.applySessionEvent(subagentEvent)

        #expect(store.isTurnInFlight == true)
        #expect(store.thinkingActorsByCode[AgentActorTag.defaultRoot.code] != nil)
        #expect(store.thinkingActorsByCode[AgentInstanceID(roleSlug: "explorer").code] == nil)
        #expect(store.messages.last?.text == "Subagent result")
    }

    @Test
    func `Failure on submitTurn pauses non-empty queue and appends systemStatus`() async {
        let sessionID = PresentationPreviewSeeds.projectSessionID
        let port = ChatSessionActionPort(
            submitTurn: { _, _ in
                throw TestError.simulatedFailure
            }
        )
        let store = ChatSessionStore(initialSnapshot: .previewSample, port: port)
        store.mutateLiveState(for: sessionID) { $0.queuedPrompts = [QueuedPromptItem(prompt: "Waiting")] }

        await store.submitTurn(PromptTurnSubmission(prompt: "Failing turn"))

        #expect(store.isTurnInFlight == false)
        #expect(store.isQueuePaused == true)
        #expect(store.queuedPrompts.count == 1)
        #expect(store.messages.last?.role == .systemStatus)
        #expect(store.messages.last?.turnError?.isCancellation == false)
    }

    @Test
    func `removeQueuedPrompt and clearPausedQueue clean queue and unpause when empty`() async throws {
        let sessionID = PresentationPreviewSeeds.projectSessionID
        let store = ChatSessionStore(initialSnapshot: .previewSample, port: .noop)
        store.mutateLiveState(for: sessionID) {
            $0.isTurnInFlight = true
            $0.isQueuePaused = true
        }
        await store.enqueueOrSubmit(PromptTurnSubmission(prompt: "First"))
        await store.enqueueOrSubmit(PromptTurnSubmission(prompt: "Second"))

        let firstID = try #require(store.queuedPrompts.first?.id)
        store.removeQueuedPrompt(id: firstID)
        #expect(store.queuedPrompts.map(\.prompt) == ["Second"])
        #expect(store.isQueuePaused == true)

        store.clearPausedQueue()
        #expect(store.queuedPrompts.isEmpty)
        #expect(store.isQueuePaused == false)
    }

    @Test
    func `retryFailedTurn runs immediately even when queue is paused`() async throws {
        let sessionID = PresentationPreviewSeeds.projectSessionID
        let failedUserID = try #require(PresentationPreviewSeeds.sampleMessages.first(where: { $0.role == .user })?.id)
        var submittedPrompts: [String] = []
        let port = ChatSessionActionPort(
            submitTurn: { _, submission in
                submittedPrompts.append(submission.prompt)
                return .previewSample
            }
        )
        let store = ChatSessionStore(initialSnapshot: .previewSample, port: port)
        store.mutateLiveState(for: sessionID) {
            $0.queuedPrompts = [QueuedPromptItem(prompt: "Later queued")]
            $0.isQueuePaused = true
        }

        await store.retryFailedTurn(sourceUserMessageID: failedUserID)

        #expect(store.isQueuePaused == false)
        #expect(submittedPrompts.count == 2)
        #expect(submittedPrompts.last == "Later queued")
        #expect(store.queuedPrompts.isEmpty)
    }

    @Test
    func `interruptAndRunQueuedPrompt marks interrupted user turn cancelled and persists failure`() async throws {
        let sessionID = PresentationPreviewSeeds.projectSessionID
        var persistedPayloads: [(UUID?, ConversationTurnErrorInfo)] = []
        let port = ChatSessionActionPort(
            submitTurn: { _, _ in .previewSample },
            persistTurnFailure: { _, userEventID, error in
                persistedPayloads.append((userEventID, error))
            }
        )
        let store = ChatSessionStore(initialSnapshot: .previewSample, port: port)
        let activeUserID = try #require(store.messages.first(where: { $0.role == .user })?.id)
        store.mutateLiveState(for: sessionID) {
            $0.isTurnInFlight = true
            $0.activeUserMessageID = activeUserID
        }
        await store.enqueueOrSubmit(PromptTurnSubmission(prompt: "Steer now"))
        let steerID = try #require(store.queuedPrompts.first?.id)

        await store.interruptAndRunQueuedPrompt(id: steerID)

        #expect(persistedPayloads.count == 1)
        #expect(persistedPayloads.first?.0 == activeUserID)
        #expect(persistedPayloads.first?.1.isCancellation == true)
    }

    @Test
    func `Whitespace-only streaming chunks do not clear thinking state or set streamingActorTag`() {
        let sessionID = PresentationPreviewSeeds.projectSessionID
        let store = ChatSessionStore(initialSnapshot: .previewSample, port: .noop)
        store.setActorThinking(actorTag: .defaultRoot, moduleSlot: .thinking, sessionID: sessionID)

        store.appendStreamingChunk(" \n\t ", actorTag: .defaultRoot, sessionID: sessionID)

        #expect(store.streamingActorTag == nil)
        #expect(store.thinkingActorsByCode[AgentActorTag.defaultRoot.code] != nil)

        store.appendStreamingChunk("Hello", actorTag: .defaultRoot, sessionID: sessionID)

        #expect(store.streamingActorTag == .defaultRoot)
        #expect(store.thinkingActorsByCode[AgentActorTag.defaultRoot.code] == nil)
    }

    @Test
    func `submitTurn inserts optimistic user prompt immediately and reconciles EventBus event without duplicates`(
    ) async {
        let initialCount = PresentationPreviewSeeds.sampleMessages.count
        @MainActor final class StoreRef {
            var value: ChatSessionStore?
        }
        let storeRef = StoreRef()

        let port = ChatSessionActionPort(
            submitTurn: { sid, submission in
                let store = try #require(storeRef.value)
                #expect(store.messages.count == initialCount + 1)
                #expect(store.messages.last?.id == submission.id)
                #expect(store.messages.last?.deliveryStatus == .inProgress)
                #expect(store.thinkingActorsByCode[AgentActorTag.defaultRoot.code] != nil)

                let userEvent = AgentSessionEvent(
                    id: submission.id,
                    sessionID: sid,
                    actorTag: .defaultRoot,
                    payload: .userPromptSubmitted(promptPreview: submission.prompt, blobReference: nil)
                )
                store.applySessionEvent(userEvent)
                #expect(store.messages.count == initialCount + 1)

                var next = ChatTimelineSnapshot.previewSample
                next.messages.append(ConversationMessage(id: submission.id, role: .user, text: submission.prompt))
                next.messages.append(ConversationMessage(role: .agent, text: "Done"))
                return next
            }
        )
        let store = ChatSessionStore(initialSnapshot: .previewSample, port: port)
        storeRef.value = store

        await store.submitTurn(PromptTurnSubmission(prompt: "Instant start check"))

        #expect(store.isTurnInFlight == false)
        #expect(store.messages.count == initialCount + 2)
    }

    @Test
    func `Concurrent MA and SA1 streaming stays isolated and subagent finish removes only SA1 steps`() {
        let sessionID = PresentationPreviewSeeds.projectSessionID
        let store = ChatSessionStore(initialSnapshot: .previewSample, port: .noop)
        store.mutateLiveState(for: sessionID) { $0.isTurnInFlight = true }

        let saStep = ConversationAgentStepItem(
            kind: .tool(.readFile),
            title: "read_file",
            status: .succeeded,
            actorTag: AgentInstanceID(roleSlug: "explorer")
        )
        let maStep = ConversationAgentStepItem(
            kind: .tool(.delegateSubagent),
            title: "delegate_subagent",
            status: .running,
            actorTag: .defaultRoot
        )
        store.upsertLiveStreamingStep(maStep, sessionID: sessionID)
        store.upsertLiveStreamingStep(saStep, sessionID: sessionID)

        store.appendStreamingChunk(
            "\n\n  Subagent partial",
            actorTag: AgentInstanceID(roleSlug: "explorer"),
            sessionID: sessionID
        )
        store.appendStreamingChunk("Main prelude", actorTag: .defaultRoot, sessionID: sessionID)

        #expect(store.streamingResponses.count == 2)
        #expect(store.streamingResponses.first(where: { $0.actorTag == AgentInstanceID(roleSlug: "explorer") })?
            .text == "Subagent partial")

        store.resetActorPartialStreaming(for: AgentInstanceID(roleSlug: "explorer"), sessionID: sessionID)
        #expect(store.streamingResponses.map(\.actorTag) == [.defaultRoot])
        #expect(store.thinkingActorsByCode[AgentInstanceID(roleSlug: "explorer").code] != nil)

        store.appendStreamingChunk("Final SA1", actorTag: AgentInstanceID(roleSlug: "explorer"), sessionID: sessionID)
        store.applySessionEvent(
            AgentSessionEvent(
                sessionID: sessionID,
                actorTag: AgentInstanceID(roleSlug: "explorer"),
                payload: .agentResponseEmitted(responsePreview: "Final SA1", blobReference: nil, steps: [saStep])
            )
        )

        #expect(store.isTurnInFlight == true)
        #expect(store.streamingResponses.map(\.actorTag) == [.defaultRoot])
        #expect(store.liveStreamingSteps.map(\.actorTag) == [.defaultRoot])
    }

    @Test
    func `submitGrillAnswers failure records error card, pauses queue, and persists turn failure`() async {
        let sessionID = PresentationPreviewSeeds.projectSessionID
        var persistedErrors: [ConversationTurnErrorInfo] = []
        let port = ChatSessionActionPort(
            submitGrillAnswers: { _, _, _, _ in
                throw TestError.simulatedFailure
            },
            persistTurnFailure: { _, _, error in
                persistedErrors.append(error)
            }
        )
        let store = ChatSessionStore(initialSnapshot: .previewSample, port: port)
        store.pendingGrillPayload = InteractiveGrillQuestionPayload(
            question: "Pick mode?",
            options: [InteractiveGrillOption(id: "fast", title: "Fast Mode")]
        )
        store.mutateLiveState(for: sessionID) {
            $0.queuedPrompts = [QueuedPromptItem(prompt: "Queued after grill")]
        }

        await store.submitGrillAnswers(selectedOptionID: "fast")

        #expect(store.isTurnInFlight == false)
        #expect(store.pendingGrillPayload == nil)
        #expect(store.isQueuePaused == true)
        #expect(store.messages.last?.role == .systemStatus)
        #expect(store.messages.last?.turnError?.isCancellation == false)
        #expect(persistedErrors.count == 1)
    }

    @Test
    func `Steer ignores late completion or failure from previously cancelled turn`() async throws {
        var releaseFirstTurn: CheckedContinuation<ChatTimelineSnapshot, any Error>?
        var callCount = 0

        let port = ChatSessionActionPort(
            submitTurn: { _, submission in
                callCount += 1
                if callCount == 1 {
                    return try await withCheckedThrowingContinuation { continuation in
                        releaseFirstTurn = continuation
                    }
                }
                var next = ChatTimelineSnapshot.previewSample
                next.messages.append(ConversationMessage(id: submission.id, role: .user, text: submission.prompt))
                next.messages.append(ConversationMessage(role: .agent, text: "Steered response"))
                return next
            }
        )
        let store = ChatSessionStore(initialSnapshot: .previewSample, port: port)

        let firstTask = Task {
            await store.submitTurn(PromptTurnSubmission(prompt: "Slow first"))
        }
        try await Task.sleep(for: .milliseconds(20))

        await store.enqueueOrSubmit(PromptTurnSubmission(prompt: "Urgent steer"))
        let steerID = try #require(store.queuedPrompts.first?.id)
        await store.interruptAndRunQueuedPrompt(id: steerID)

        #expect(store.isTurnInFlight == false)
        #expect(store.messages.last?.text == "Steered response")
        let countAfterSteer = store.messages.count

        releaseFirstTurn?.resume(throwing: CancellationError())
        await firstTask.value

        #expect(store.isQueuePaused == false)
        #expect(store.messages.count == countAfterSteer)
    }

    @Test
    func `liveTimelineEntries preserves chronological text and step order without flipping`() {
        let sessionID = PresentationPreviewSeeds.projectSessionID
        let store = ChatSessionStore(initialSnapshot: .previewSample, port: .noop)
        store.mutateLiveState(for: sessionID) { $0.isTurnInFlight = true }

        store.appendStreamingChunk("Checking files...", actorTag: .defaultRoot, sessionID: sessionID)
        let step1 = ConversationAgentStepItem(kind: .tool(.readFile), title: "read_file", status: .running)
        store.upsertLiveStreamingStep(step1, sessionID: sessionID)
        store.appendStreamingChunk("Found it, editing now.", actorTag: .defaultRoot, sessionID: sessionID)
        let step2 = ConversationAgentStepItem(kind: .tool(.editFile), title: "edit_file", status: .succeeded)
        store.upsertLiveStreamingStep(step2, sessionID: sessionID)

        #expect(store.liveTimelineEntries.count == 4)
        let entryKinds = store.liveTimelineEntries.map { entry -> String in
            switch entry {
            case let .text(_, _, _, text): "text:\(text)"
            case let .steps(_, _, items): "steps:\(items.map(\.title).joined(separator: ","))"
            }
        }
        #expect(entryKinds == [
            "text:Checking files...", "steps:read_file", "text:Found it, editing now.", "steps:edit_file"
        ])
    }

    @Test
    func `Queue auto-drains even when agentResponseEmitted arrives before submitTurn returns`() async {
        @MainActor final class StoreRef { var value: ChatSessionStore? }
        let storeRef = StoreRef()
        var submittedPrompts: [String] = []
        let port = ChatSessionActionPort(submitTurn: { sid, submission in
            submittedPrompts.append(submission.prompt)
            if submittedPrompts.count == 1, let store = storeRef.value {
                await store.enqueueOrSubmit(PromptTurnSubmission(prompt: "Second queued"), for: sid)
                store.applySessionEvent(AgentSessionEvent(
                    sessionID: sid, actorTag: .defaultRoot,
                    payload: .agentResponseEmitted(responsePreview: "First reply", blobReference: nil)
                ))
                #expect(store.isTurnInFlight == true)
            }
            return .previewSample
        })
        let store = ChatSessionStore(initialSnapshot: .previewSample, port: port)
        storeRef.value = store
        await store.submitTurn(PromptTurnSubmission(prompt: "First turn"))
        #expect(submittedPrompts == ["First turn", "Second queued"])
        #expect(store.queuedPrompts.isEmpty)
        #expect(store.isTurnInFlight == false)
    }

    @Test
    func `rollbackToUserPrompt cancels active turn and pauses non-empty queue`() async throws {
        let sessionID = PresentationPreviewSeeds.projectSessionID
        var cancelCount = 0
        let port = ChatSessionActionPort(
            cancelTurn: { _ in cancelCount += 1 },
            rollbackToUserPrompt: { _, _, _, _ in .previewSample }
        )
        let store = ChatSessionStore(initialSnapshot: .previewSample, port: port)
        let userID = try #require(store.messages.first(where: { $0.role == .user })?.id)
        store.mutateLiveState(for: sessionID) {
            $0.isTurnInFlight = true
            $0.queuedPrompts = [QueuedPromptItem(prompt: "Keep me paused")]
        }
        let succeeded = await store.rollbackToUserPrompt(userEventID: userID, revertFileChanges: false)
        #expect(succeeded == true)
        #expect(cancelCount == 1)
        #expect(store.isTurnInFlight == false)
        #expect(store.isQueuePaused == true)
        #expect(store.queuedPrompts.count == 1)
    }
}
