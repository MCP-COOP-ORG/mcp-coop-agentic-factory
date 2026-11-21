// ABOUTME: PresentationState/ChatSessionStore.swift
// ROLE: Реактивный стор активного таймлайна диалога, потоковой генерации, отката чекпоинтов и карточек /grill-me.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine* и хранение посимвольного черновика инпута (PromptComposerStore).
// CONTEXT: Модуль PresentationState пакета AgenticFactoryKit.

package import Domain
package import Foundation
package import Observation

/// Неизменяемый пакет отправки пользовательского хода в `ChatSessionStore`.
package struct PromptTurnSubmission: Equatable {
    package let prompt: String
    package let actorTag: AgentActorTag
    package let resolvedMentions: [AtMentionAttachment]
    package let attachmentURLs: [URL]
    package let invokedSlashCommand: ParsedSlashCommandInvocation?

    package init(
        prompt: String,
        actorTag: AgentActorTag = .mainAgent,
        resolvedMentions: [AtMentionAttachment] = [],
        attachmentURLs: [URL] = [],
        invokedSlashCommand: ParsedSlashCommandInvocation? = nil
    ) {
        self.prompt = prompt
        self.actorTag = actorTag
        self.resolvedMentions = resolvedMentions
        self.attachmentURLs = attachmentURLs
        self.invokedSlashCommand = invokedSlashCommand
    }
}

/// Полный снимок состояния таймлайна выбранной сессии диалога.
package struct ChatTimelineSnapshot: Equatable {
    package var manifest: AgentSessionManifest?
    package var messages: [ConversationMessage]
    package var events: [AgentSessionEvent]
    package var activeStickyMode: SessionStickySlashMode?

    package init(
        manifest: AgentSessionManifest? = nil,
        messages: [ConversationMessage] = [],
        events: [AgentSessionEvent] = [],
        activeStickyMode: SessionStickySlashMode? = nil
    ) {
        self.manifest = manifest
        self.messages = messages
        self.events = events
        self.activeStickyMode = activeStickyMode
    }

    package static let empty = ChatTimelineSnapshot()

    package static let previewSample = ChatTimelineSnapshot(
        manifest: PresentationPreviewSeeds.sampleSessions.first,
        messages: PresentationPreviewSeeds.sampleMessages,
        events: PresentationPreviewSeeds.sampleEvents,
        activeStickyMode: nil
    )
}

/// Порт оркестрации ходов диалога, откатов и интерактивных слэш-сценариев (`Struct Witness`).
package struct ChatSessionActionPort {
    package typealias RollbackHandler = @MainActor (
        _ sessionID: UUID, _ userEventID: UUID, _ actorTag: AgentActorTag, _ revertFileChanges: Bool
    ) async throws -> ChatTimelineSnapshot
    package typealias GrillSubmitHandler = @MainActor (
        _ sessionID: UUID, _ actorTag: AgentActorTag, _ selectedOptionID: String, _ customAnswer: String?
    ) async throws -> ChatTimelineSnapshot
    package typealias CompactHandler = @MainActor (
        _ sessionID: UUID, _ actorTag: AgentActorTag, _ focusInstruction: String?
    ) async throws -> ChatTimelineSnapshot
    package typealias RateAgentTurnHandler = @MainActor (
        _ sessionID: UUID, _ messageID: UUID, _ actorTag: AgentActorTag, _ rating: AgentTurnTaskRating?
    ) async throws -> Void
    package typealias RecordInteractiveOutcomeHandler = @MainActor (
        _ sessionID: UUID, _ messageID: UUID, _ actorTag: AgentActorTag, _ outcome: ConversationInteractiveOutcome
    ) async throws -> Void

    package var loadTimeline: @MainActor (_ sessionID: UUID, _ actorTag: AgentActorTag) async throws
        -> ChatTimelineSnapshot
    package var submitTurn: @MainActor (_ sessionID: UUID, _ submission: PromptTurnSubmission) async throws
        -> ChatTimelineSnapshot
    package var cancelTurn: @MainActor (_ sessionID: UUID) async -> Void
    package var rollbackToUserPrompt: RollbackHandler
    package var submitGrillAnswers: GrillSubmitHandler
    package var acceptLearnProposal: @MainActor (_ sessionID: UUID, _ proposal: HarnessLearnProposal) async throws
        -> URL?
    package var compactSession: CompactHandler
    package var dismissStickyMode: @MainActor (_ sessionID: UUID) async -> Void
    package var revealInFinder: @MainActor (_ filePath: String) -> Void
    package var openLiveBrowser: @MainActor () -> Void
    package var restoreDraftAfterUndo: @MainActor (_ confirmation: ConversationUndoConfirmationState) -> Void
    package var rateAgentTurn: RateAgentTurnHandler
    package var recordInteractiveOutcome: RecordInteractiveOutcomeHandler

    package init(
        loadTimeline: @escaping @MainActor (_ sessionID: UUID, _ actorTag: AgentActorTag) async throws
            -> ChatTimelineSnapshot = { _, _ in .empty },
        submitTurn: @escaping @MainActor (_ sessionID: UUID, _ submission: PromptTurnSubmission) async throws
            -> ChatTimelineSnapshot = { _, _ in .empty },
        cancelTurn: @escaping @MainActor (_ sessionID: UUID) async -> Void = { _ in },
        rollbackToUserPrompt: @escaping RollbackHandler = { _, _, _, _ in .empty },
        submitGrillAnswers: @escaping GrillSubmitHandler = { _, _, _, _ in .empty },
        acceptLearnProposal: @escaping @MainActor (_ sessionID: UUID, _ proposal: HarnessLearnProposal) async throws
            -> URL? = { _, _ in nil },
        compactSession: @escaping CompactHandler = { _, _, _ in .empty },
        dismissStickyMode: @escaping @MainActor (_ sessionID: UUID) async -> Void = { _ in },
        revealInFinder: @escaping @MainActor (_ filePath: String) -> Void = { _ in },
        openLiveBrowser: @escaping @MainActor () -> Void = {},
        restoreDraftAfterUndo: @escaping @MainActor (_ confirmation: ConversationUndoConfirmationState) -> Void = { _ in
        },
        rateAgentTurn: @escaping RateAgentTurnHandler = { _, _, _, _ in },
        recordInteractiveOutcome: @escaping RecordInteractiveOutcomeHandler = { _, _, _, _ in }
    ) {
        self.loadTimeline = loadTimeline
        self.submitTurn = submitTurn
        self.cancelTurn = cancelTurn
        self.rollbackToUserPrompt = rollbackToUserPrompt
        self.submitGrillAnswers = submitGrillAnswers
        self.acceptLearnProposal = acceptLearnProposal
        self.compactSession = compactSession
        self.dismissStickyMode = dismissStickyMode
        self.revealInFinder = revealInFinder
        self.openLiveBrowser = openLiveBrowser
        self.restoreDraftAfterUndo = restoreDraftAfterUndo
        self.rateAgentTurn = rateAgentTurn
        self.recordInteractiveOutcome = recordInteractiveOutcome
    }

    package static let noop = ChatSessionActionPort()

    package static let previewMock = ChatSessionActionPort(
        loadTimeline: { _, _ in .previewSample },
        submitTurn: { _, submission in
            var next = ChatTimelineSnapshot.previewSample
            next.messages.append(
                ConversationMessage(
                    role: .user,
                    text: submission.prompt,
                    mentions: submission.resolvedMentions,
                    invokedSlashCommandSlug: submission.invokedSlashCommand?.explicitDescriptor?.slug
                )
            )
            return next
        },
        rollbackToUserPrompt: { _, userEventID, _, _ in
            var next = ChatTimelineSnapshot.previewSample
            if let cutIndex = next.messages.firstIndex(where: { $0.id == userEventID }) {
                next.messages = Array(next.messages.prefix(upTo: cutIndex))
            }
            next.events.removeAll { $0.id == userEventID }
            return next
        },
        submitGrillAnswers: { _, _, _, _ in .previewSample },
        compactSession: { _, _, _ in .previewSample }
    )
}

/// Реактивный стор диалогового таймлайна, потоковых дельт и карточек подтверждения.
@Observable
package final class ChatSessionStore {
    package private(set) var activeManifest: AgentSessionManifest?
    package var selectedActorTag: AgentActorTag
    package internal(set) var messages: [ConversationMessage]
    package private(set) var events: [AgentSessionEvent]
    package private(set) var activeStickyMode: SessionStickySlashMode?
    package private(set) var isTurnInFlight: Bool = false
    package private(set) var turnStartedAt: Date?
    package private(set) var streamingAssistantText: String = ""
    package private(set) var streamingReasoningText: String = ""
    package private(set) var activeModuleSlot: AgentModelModuleKind?
    package var pendingUndoConfirmation: ConversationUndoConfirmationState?
    package var pendingGrillPayload: InteractiveGrillQuestionPayload?
    package var pendingLearnProposal: HarnessLearnProposal?
    package var pendingPlanConfirmationMessageID: UUID?
    package var isInteractiveOverlayMinimized: Bool = false
    package internal(set) var liveStreamingSteps: [ConversationAgentStepItem] = []
    package internal(set) var liveActorActivities: [ChatLiveActorActivity] = []
    package var expandedStepGroupMessageIDs: Set<UUID> = []
    package var expandedStepIDs: Set<UUID> = []
    package var activeVisibleUserMessageID: UUID?
    package var scrollRequestTargetID: UUID?
    package var scrollRequestNonce: Int = 0
    package internal(set) var lastErrorMessage: String?

    @ObservationIgnored let port: ChatSessionActionPort
    @ObservationIgnored let formatError: PresentationErrorFormatter

    package init(
        initialSnapshot: ChatTimelineSnapshot = .empty,
        selectedActorTag: AgentActorTag = .mainAgent,
        port: ChatSessionActionPort = .noop,
        formatError: @escaping PresentationErrorFormatter = PresentationErrorFormatting.defaultFormatter
    ) {
        self.activeManifest = initialSnapshot.manifest
        self.selectedActorTag = selectedActorTag
        self.messages = initialSnapshot.messages
        self.events = initialSnapshot.events
        self.activeStickyMode = initialSnapshot.activeStickyMode
        self.pendingGrillPayload = initialSnapshot.messages.last?.grillQuestionPayload
        self.port = port
        self.formatError = formatError
    }

    // MARK: - Загрузка и переключение контекста сессии

    package func loadTimeline(sessionID: UUID, actorTag: AgentActorTag? = nil) async {
        let resolvedActor = actorTag ?? selectedActorTag
        selectedActorTag = resolvedActor
        lastErrorMessage = nil

        do {
            let snapshot = try await port.loadTimeline(sessionID, resolvedActor)
            applyTimelineSnapshot(snapshot)
        } catch {
            lastErrorMessage = formatError(error)
        }
    }

    package func clearActiveSession() {
        activeManifest = nil
        messages = []
        events = []
        activeStickyMode = nil
        pendingUndoConfirmation = nil
        pendingGrillPayload = nil
        pendingLearnProposal = nil
        pendingPlanConfirmationMessageID = nil
        isInteractiveOverlayMinimized = false
        expandedStepGroupMessageIDs.removeAll()
        expandedStepIDs.removeAll()
        activeVisibleUserMessageID = nil
        lastErrorMessage = nil
        resetStreamingState()
    }

    package func applyTimelineSnapshot(_ snapshot: ChatTimelineSnapshot) {
        activeManifest = snapshot.manifest
        messages = snapshot.messages
        events = snapshot.events
        activeStickyMode = snapshot.activeStickyMode
        pendingGrillPayload = snapshot.messages.last?.grillQuestionPayload
        if let lastAgent = snapshot.messages.last(where: { $0.role == .agent }),
           lastAgent.hasActionablePlanArtifact,
           lastAgent.interactiveOutcome == nil,
           snapshot.activeStickyMode?.commandKind == .plan {
            pendingPlanConfirmationMessageID = lastAgent.id
        } else {
            pendingPlanConfirmationMessageID = nil
        }
        isInteractiveOverlayMinimized = false
    }

    package func dismissError() {
        lastErrorMessage = nil
    }

    /// Снимает активный липкий режим `Read-Only` (`/plan`, `/grill-me`) по запросу пользователя (`AC-5`).
    package func dismissStickyMode() {
        guard activeStickyMode != nil else { return }
        activeStickyMode = nil
        if let sessionID = activeManifest?.sessionID {
            Task {
                await port.dismissStickyMode(sessionID)
            }
        }
    }

    // MARK: - Выполнение хода, отмена и интерактивные карточки

    package func submitTurn(_ submission: PromptTurnSubmission) async {
        guard let sessionID = activeManifest?.sessionID else { return }
        isTurnInFlight = true
        turnStartedAt = Date()
        streamingAssistantText = ""
        streamingReasoningText = ""
        pendingGrillPayload = nil
        lastErrorMessage = nil

        do {
            let snapshot = try await port.submitTurn(sessionID, submission)
            applyTimelineSnapshot(snapshot)
            resetStreamingState()
        } catch {
            resetStreamingState()
            lastErrorMessage = formatError(error)
        }
    }

    package func cancelTurn() async {
        guard let sessionID = activeManifest?.sessionID else {
            resetStreamingState()
            return
        }
        await port.cancelTurn(sessionID)
        resetStreamingState()
    }

    package func prepareUndoConfirmation(for messageID: UUID) {
        guard let index = messages.firstIndex(where: { $0.id == messageID && $0.role == .user }) else {
            return
        }
        let targetMessage = messages[index]
        let hasChangesOnward = messages[index...].contains { $0.hasFileChangesInTurn }
        pendingUndoConfirmation = ConversationUndoConfirmationState(
            messageID: targetMessage.id,
            promptText: targetMessage.text,
            attachments: targetMessage.attachments,
            mentions: targetMessage.mentions,
            hasFileChangesFromTurnOnward: hasChangesOnward
        )
    }

    package func cancelUndoConfirmation() {
        pendingUndoConfirmation = nil
    }

    @discardableResult
    package func confirmPendingUndo() async -> ConversationUndoConfirmationState? {
        guard let confirmation = pendingUndoConfirmation else { return nil }
        let succeeded = await rollbackToUserPrompt(
            userEventID: confirmation.messageID,
            revertFileChanges: confirmation.revertFileChanges
        )
        guard succeeded else { return nil }
        pendingUndoConfirmation = nil
        return confirmation
    }

    @discardableResult
    package func rollbackToUserPrompt(
        userEventID: UUID,
        revertFileChanges: Bool
    ) async -> Bool {
        guard let sessionID = activeManifest?.sessionID else { return false }
        lastErrorMessage = nil
        do {
            let snapshot = try await port.rollbackToUserPrompt(
                sessionID,
                userEventID,
                selectedActorTag,
                revertFileChanges
            )
            applyTimelineSnapshot(snapshot)
            pendingUndoConfirmation = nil
            resetStreamingState()
            return true
        } catch {
            lastErrorMessage = formatError(error)
            return false
        }
    }

    package func submitGrillAnswers(
        selectedOptionID: String,
        customAnswer: String? = nil
    ) async {
        guard let sessionID = activeManifest?.sessionID else { return }
        isTurnInFlight = true
        turnStartedAt = Date()
        lastErrorMessage = nil
        do {
            let snapshot = try await port.submitGrillAnswers(
                sessionID,
                selectedActorTag,
                selectedOptionID,
                customAnswer
            )
            applyTimelineSnapshot(snapshot)
            resetStreamingState()
        } catch {
            resetStreamingState()
            lastErrorMessage = formatError(error)
        }
    }

    @discardableResult
    package func acceptLearnProposal(_ proposal: HarnessLearnProposal? = nil) async -> URL? {
        guard let sessionID = activeManifest?.sessionID,
              let resolvedProposal = proposal ?? pendingLearnProposal else {
            return nil
        }
        lastErrorMessage = nil
        do {
            let savedURL = try await port.acceptLearnProposal(sessionID, resolvedProposal)
            if pendingLearnProposal?.id == resolvedProposal.id {
                pendingLearnProposal = nil
                isInteractiveOverlayMinimized = false
            }
            await recordInteractiveOutcome(
                .learnDecision(kind: resolvedProposal.kind, slug: resolvedProposal.suggestedSlug, accepted: true),
                for: messages.last(where: { $0.role == .agent })?.id
            )
            return savedURL
        } catch {
            lastErrorMessage = formatError(error)
            return nil
        }
    }

    package func compactSession(focusInstruction: String? = nil) async {
        guard let sessionID = activeManifest?.sessionID else { return }
        lastErrorMessage = nil
        do {
            let snapshot = try await port.compactSession(sessionID, selectedActorTag, focusInstruction)
            applyTimelineSnapshot(snapshot)
        } catch {
            lastErrorMessage = formatError(error)
        }
    }

    // MARK: - Чистые приёмники потоковых дельт и событий шины (Event Sinks)

    package func applySessionEvent(_ event: AgentSessionEvent) {
        if let activeSessionID = activeManifest?.sessionID, event.sessionID != activeSessionID {
            return
        }
        guard !events.contains(where: { $0.id == event.id }) else { return }
        events.append(event)

        switch event.payload {
        case let .userPromptSubmitted(promptPreview, _, attachments, slashCommandSlug, mentions)
            where !event.actorTag.isSubAgent:
            messages.append(
                ConversationMessage(
                    id: event.id,
                    role: .user,
                    text: promptPreview,
                    timestamp: event.timestamp,
                    attachments: attachments,
                    mentions: mentions,
                    invokedSlashCommandSlug: slashCommandSlug,
                    actorTag: event.actorTag
                )
            )
        case let .agentResponseEmitted(
            responsePreview, _, steps, totalDurationMilliseconds, hasFileChangesInTurn, grillQuestion,
            hasActionablePlan,
            actorRoleTitle, interactiveOutcome
        ):
            messages.append(
                ConversationMessage(
                    id: event.id,
                    role: .agent,
                    text: responsePreview,
                    timestamp: event.timestamp,
                    executionSteps: steps,
                    totalWorkedDurationMilliseconds: totalDurationMilliseconds,
                    hasFileChangesInTurn: hasFileChangesInTurn,
                    grillQuestionPayload: grillQuestion,
                    hasActionablePlanArtifact: hasActionablePlan,
                    actorTag: event.actorTag,
                    actorRoleTitle: actorRoleTitle ?? event.actorTag.defaultRoleTitle,
                    interactiveOutcome: interactiveOutcome
                )
            )
            pendingGrillPayload = grillQuestion
            if hasActionablePlan, interactiveOutcome == nil, activeStickyMode?.commandKind == .plan {
                pendingPlanConfirmationMessageID = event.id
            }
            resetStreamingState()
        case let .contextCompacted(summary):
            messages.append(
                ConversationMessage(
                    id: event.id,
                    role: .agent,
                    text: summary.summaryMarkdown,
                    timestamp: event.timestamp,
                    compactionSummary: summary,
                    actorTag: event.actorTag
                )
            )
        default:
            break
        }
    }

    package func appendStreamingChunk(_ chunk: String, isReasoning: Bool = false) {
        guard !chunk.isEmpty else { return }
        if !isTurnInFlight {
            turnStartedAt = Date()
        }
        isTurnInFlight = true
        if isReasoning {
            streamingReasoningText.append(chunk)
        } else {
            streamingAssistantText.append(chunk)
        }
    }

    package func setActiveModuleSlot(_ slot: AgentModelModuleKind?) {
        activeModuleSlot = slot
    }

    package func resetStreamingState() {
        isTurnInFlight = false
        turnStartedAt = nil
        streamingAssistantText = ""
        streamingReasoningText = ""
        activeModuleSlot = nil
        liveStreamingSteps = []
        liveActorActivities = []
    }

    package static func previewMock() -> ChatSessionStore {
        ChatSessionStore(initialSnapshot: .previewSample, port: .previewMock)
    }
}
