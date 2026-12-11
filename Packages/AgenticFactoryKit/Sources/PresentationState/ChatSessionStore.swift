// ABOUTME: PresentationState/ChatSessionStore.swift
// ROLE: Реактивный стор активного таймлайна диалога, потоковой генерации, отката чекпоинтов и карточек /grill-me.
// BOUNDARIES: Запрещены импорты SwiftUI, AppKit и Engine*; взаимодействие с рантаймом строго через ChatSessionActionPort.
// CONTEXT: Главный стор диалога, координирующий таймлайн сообщений, стриминг ответов и пользовательские действия FeatureChat.

package import Domain
package import Foundation
package import Observation

/// Неизменяемый пакет отправки пользовательского хода в `ChatSessionStore`.
package struct PromptTurnSubmission: Equatable {
    package let id: UUID
    package let prompt: String
    package let actorTag: AgentActorTag
    package let resolvedMentions: [AtMentionAttachment]
    package let attachmentURLs: [URL]
    package let invokedSlashCommand: ParsedSlashCommandInvocation?
    package var steeringScope: ContextSteeringScope?

    package init(
        id: UUID = UUID(),
        prompt: String,
        actorTag: AgentActorTag = .defaultRoot,
        resolvedMentions: [AtMentionAttachment] = [],
        attachmentURLs: [URL] = [],
        invokedSlashCommand: ParsedSlashCommandInvocation? = nil,
        steeringScope: ContextSteeringScope? = nil
    ) {
        self.id = id
        self.prompt = prompt
        self.actorTag = actorTag
        self.resolvedMentions = resolvedMentions
        self.attachmentURLs = attachmentURLs
        self.invokedSlashCommand = invokedSlashCommand
        self.steeringScope = steeringScope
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
    package var dismissStickyMode: @MainActor (_ sessionID: UUID) async -> Void
    package var revealInFinder: @MainActor (_ filePath: String) -> Void
    package var openLiveBrowser: @MainActor () -> Void
    package var restoreDraftAfterUndo: @MainActor (_ confirmation: ConversationUndoConfirmationState) -> Void
    package var restoreQueuedDraft: @MainActor (_ item: QueuedPromptItem) -> Void
    package var persistTurnFailure: @MainActor (
        _ sessionID: UUID,
        _ userEventID: UUID?,
        _ error: ConversationTurnErrorInfo
    ) async -> Void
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
        dismissStickyMode: @escaping @MainActor (_ sessionID: UUID) async -> Void = { _ in },
        revealInFinder: @escaping @MainActor (_ filePath: String) -> Void = { _ in },
        openLiveBrowser: @escaping @MainActor () -> Void = {},
        restoreDraftAfterUndo: @escaping @MainActor (_ confirmation: ConversationUndoConfirmationState) -> Void = { _ in
        },
        restoreQueuedDraft: @escaping @MainActor (_ item: QueuedPromptItem) -> Void = { _ in },
        persistTurnFailure: @escaping @MainActor (
            _ sessionID: UUID,
            _ userEventID: UUID?,
            _ error: ConversationTurnErrorInfo
        ) async -> Void = { _, _, _ in },
        rateAgentTurn: @escaping RateAgentTurnHandler = { _, _, _, _ in },
        recordInteractiveOutcome: @escaping RecordInteractiveOutcomeHandler = { _, _, _, _ in }
    ) {
        self.loadTimeline = loadTimeline
        self.submitTurn = submitTurn
        self.cancelTurn = cancelTurn
        self.rollbackToUserPrompt = rollbackToUserPrompt
        self.submitGrillAnswers = submitGrillAnswers
        self.acceptLearnProposal = acceptLearnProposal
        self.dismissStickyMode = dismissStickyMode
        self.revealInFinder = revealInFinder
        self.openLiveBrowser = openLiveBrowser
        self.restoreDraftAfterUndo = restoreDraftAfterUndo
        self.restoreQueuedDraft = restoreQueuedDraft
        self.persistTurnFailure = persistTurnFailure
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
        submitGrillAnswers: { _, _, _, _ in .previewSample }
    )
}

/// Реактивный стор диалогового таймлайна, потоковых дельт и карточек подтверждения.
@Observable
package final class ChatSessionStore {
    package internal(set) var activeManifest: AgentSessionManifest?
    package var selectedActorTag: AgentActorTag
    package internal(set) var messages: [ConversationMessage] {
        didSet { rebuildAnchorRailPrompts() }
    }

    package internal(set) var events: [AgentSessionEvent]
    package internal(set) var activeStickyMode: SessionStickySlashMode?
    package internal(set) var activeLiveState: SessionLiveStateModel = .init()
    package var pendingGrillPayload: InteractiveGrillQuestionPayload?
    package var pendingPlanConfirmationMessageID: UUID?
    package var isInteractiveOverlayMinimized: Bool = false
    package var collapsedStepGroupMessageIDs: Set<UUID> = []
    package var expandedStepIDs: Set<UUID> = []
    package var activeVisibleUserMessageID: UUID? {
        didSet { rebuildAnchorRailSegments() }
    }

    package internal(set) var anchorRailSegments: [ChatAnchorRailSegment] = []
    package var scrollRequestTargetID: UUID?
    package var scrollRequestNonce: Int = 0
    package var userSubmitScrollNonce: Int = 0
    package private(set) var isMicroVMImageReady: Bool = false

    @ObservationIgnored let port: ChatSessionActionPort
    @ObservationIgnored let formatError: PresentationErrorFormatter
    @ObservationIgnored var liveModelsBySessionID: [UUID: SessionLiveStateModel] = [:]
    @ObservationIgnored var requestedSessionID: UUID?
    @ObservationIgnored var isHydratingTimeline: Bool = false
    @ObservationIgnored var pendingHydrationEvents: [AgentSessionEvent] = []
    @ObservationIgnored var pendingHydrationEventIDs: Set<UUID> = []
    @ObservationIgnored var knownEventIDs: Set<UUID> = []
    @ObservationIgnored var cachedAnchorRailPrompts: [ChatAnchorRailInput] = []
    @ObservationIgnored var activeTurnTokenBySessionID: [UUID: UUID] = [:]
    @ObservationIgnored var stickyDismissTaskBySessionID: [UUID: (id: UUID, task: Task<Void, Never>)] = [:]
    /// Хук уведомления каталога проектов об изменении множества сессий с активным ходом.
    @ObservationIgnored package var onRunningSessionsChanged: ((Set<UUID>) -> Void)?

    package init(
        initialSnapshot: ChatTimelineSnapshot = .empty,
        selectedActorTag: AgentActorTag = .defaultRoot,
        port: ChatSessionActionPort = .noop,
        formatError: @escaping PresentationErrorFormatter = PresentationErrorFormatting.defaultFormatter
    ) {
        self.activeManifest = initialSnapshot.manifest
        self.requestedSessionID = initialSnapshot.manifest?.sessionID
        self.selectedActorTag = selectedActorTag
        self.messages = initialSnapshot.messages
        self.events = initialSnapshot.events
        self.knownEventIDs = Set(initialSnapshot.events.map(\.id))
        self.activeStickyMode = initialSnapshot.activeStickyMode
        self.pendingGrillPayload = initialSnapshot.messages.last?.grillQuestionPayload
        self.port = port
        self.formatError = formatError
        syncActiveLiveState()
        rebuildAnchorRailPrompts()
    }

    // MARK: - Загрузка и переключение контекста сессии

    package func loadTimeline(sessionID: UUID, actorTag: AgentActorTag? = nil) async {
        let resolvedActor = actorTag ?? selectedActorTag
        selectedActorTag = resolvedActor
        if activeManifest?.sessionID != sessionID,
           !(isHydratingTimeline && requestedSessionID == sessionID) {
            prepareForSessionSwitch(sessionID)
        } else {
            requestedSessionID = sessionID
        }
        defer {
            if requestedSessionID == sessionID {
                isHydratingTimeline = false
            }
        }

        do {
            await awaitPendingStickyDismissal(for: sessionID)
            let snapshot = try await port.loadTimeline(sessionID, resolvedActor)
            guard requestedSessionID == sessionID else { return }
            applyTimelineSnapshot(snapshot)
        } catch {
            if requestedSessionID == sessionID {
                pendingHydrationEvents.removeAll()
                pendingHydrationEventIDs.removeAll()
            }
            // Загрузочная ошибка не сбрасывает текущий контекст переключённой сессии.
        }
    }

    package func clearActiveSession() {
        requestedSessionID = nil
        isHydratingTimeline = false
        pendingHydrationEvents.removeAll()
        pendingHydrationEventIDs.removeAll()
        activeManifest = nil
        messages = []
        events = []
        knownEventIDs.removeAll()
        activeStickyMode = nil
        pendingGrillPayload = nil
        pendingPlanConfirmationMessageID = nil
        isInteractiveOverlayMinimized = false
        liveModelsBySessionID.removeValue(forKey: Self.unboundLiveStateKey)
        syncActiveLiveState()
        resetTimelineUIState()
    }

    package func resetTimelineUIState() {
        collapsedStepGroupMessageIDs.removeAll()
        expandedStepIDs.removeAll()
        activeVisibleUserMessageID = nil
        scrollRequestTargetID = nil
    }

    package func applyTimelineSnapshot(_ snapshot: ChatTimelineSnapshot) {
        let previousSessionID = activeManifest?.sessionID
        if previousSessionID != snapshot.manifest?.sessionID {
            resetTimelineUIState()
        }
        requestedSessionID = snapshot.manifest?.sessionID
        activeManifest = snapshot.manifest
        messages = snapshot.messages
        events = snapshot.events
        knownEventIDs = Set(snapshot.events.map(\.id))
        isHydratingTimeline = false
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
        syncActiveLiveState()
        replayPendingHydrationEvents(for: snapshot.manifest?.sessionID)
    }

    /// Синхронизирует флаг готовности OCI Micro-VM для UI-блокировки режима `Турбо`.
    package func updateMicroVMImageReady(_ isReady: Bool) {
        isMicroVMImageReady = isReady
    }

    /// Возвращает безопасный режим прав: при неготовности Micro-VM режим `Турбо` откатывается на `По умолчанию`.
    package func effectivePermissionMode(_ requested: AgentLocalPermissionMode) -> AgentLocalPermissionMode {
        if requested == .turbo, !isMicroVMImageReady {
            return .defaultMode
        }
        return requested
    }

    /// Снимает активный липкий режим `Read-Only` (`/plan`, `/grill-me`) по запросу пользователя (`AC-5`).
    package func dismissStickyMode() {
        guard activeStickyMode != nil else { return }
        activeStickyMode = nil
        pendingPlanConfirmationMessageID = nil
        if let sessionID = activeManifest?.sessionID {
            let previousTask = stickyDismissTaskBySessionID[sessionID]?.task
            let taskID = UUID()
            let task = Task { [weak self] in
                await previousTask?.value
                guard !Task.isCancelled, let self else { return }
                await self.port.dismissStickyMode(sessionID)
                if self.stickyDismissTaskBySessionID[sessionID]?.id == taskID {
                    self.stickyDismissTaskBySessionID.removeValue(forKey: sessionID)
                }
            }
            stickyDismissTaskBySessionID[sessionID] = (id: taskID, task: task)
        }
    }

    // MARK: - Чистые приёмники потоковых дельт и событий шины (Event Sinks)

    package func applySessionEvent(_ event: AgentSessionEvent) {
        guard acceptsIncomingEvent(event) else { return }
        events.append(event)
        knownEventIDs.insert(event.id)

        switch event.payload {
        case let .userPromptSubmitted(promptPreview, _, attachments, slashCommandSlug, mentions)
            where event.actorTag.isDefaultRoot:
            applyUserPromptEvent(
                event,
                promptPreview: promptPreview,
                attachments: attachments,
                slashCommandSlug: slashCommandSlug,
                mentions: mentions
            )
        case .agentResponseEmitted:
            appendAgentResponseEvent(event)
        case let .contextCompacted(summary):
            guard !messages.contains(where: { $0.id == event.id }) else { return }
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
        case let .turnFailedOrCancelled(userEventID, error):
            guard !messages.contains(where: { $0.id == event.id }) else { return }
            applyTurnFailureToTimeline(userMessageID: userEventID, errorInfo: error, messageID: event.id)
        case let .stickyModeChanged(mode):
            activeStickyMode = mode
            if mode?.commandKind != .plan {
                pendingPlanConfirmationMessageID = nil
            }
        default:
            break
        }
    }

    private func applyUserPromptEvent(
        _ event: AgentSessionEvent,
        promptPreview: String,
        attachments: [AgentArtifactItem],
        slashCommandSlug: String?,
        mentions: [AtMentionAttachment]
    ) {
        let pendingOptimisticID = liveStateBySessionID[event.sessionID]?.pendingOptimisticUserMessageID
        applyStickyTransitionForSlashSlug(slashCommandSlug, eventID: event.id)
        mutateLiveState(for: event.sessionID) { state in
            state.activeUserMessageID = event.id
            state.pendingOptimisticUserMessageID = nil
        }
        if let existingIndex = messages.firstIndex(where: {
            $0.id == event.id || (pendingOptimisticID != nil && $0.id == pendingOptimisticID)
        }) {
            messages[existingIndex].id = event.id
            messages[existingIndex].text = promptPreview
            messages[existingIndex].timestamp = event.timestamp
            if !attachments.isEmpty {
                messages[existingIndex].attachments = attachments
            }
            if !mentions.isEmpty {
                messages[existingIndex].mentions = mentions
            }
            messages[existingIndex].invokedSlashCommandSlug = slashCommandSlug
            if messages[existingIndex].deliveryStatus == nil {
                messages[existingIndex].deliveryStatus = .inProgress
            }
            return
        }
        messages.append(
            ConversationMessage(
                id: event.id,
                role: .user,
                text: promptPreview,
                timestamp: event.timestamp,
                attachments: attachments,
                mentions: mentions,
                invokedSlashCommandSlug: slashCommandSlug,
                actorTag: event.actorTag,
                deliveryStatus: .inProgress
            )
        )
    }

    private func appendAgentResponseEvent(_ event: AgentSessionEvent) {
        guard case let .agentResponseEmitted(
            responsePreview, _, steps, totalDurationMilliseconds, hasFileChangesInTurn,
            grillQuestion, hasActionablePlan, actorRoleTitle, interactiveOutcome, timelineSegments
        ) = event.payload else { return }
        if event.actorTag.isDefaultRoot {
            if activeTurnTokenBySessionID[event.sessionID] != nil {
                mutateLiveState(for: event.sessionID) { state in
                    state.streamingReasoningText = ""
                    state.activeModuleSlot = nil
                    state.liveStreamingSteps = []
                    state.liveTimelineEntries = []
                    state.liveActorActivities = []
                    state.thinkingActorsByCode = [:]
                }
            } else {
                resetStreamingState(for: event.sessionID)
            }
        } else {
            clearSubagentStreamingAndSteps(for: event.actorTag, sessionID: event.sessionID)
        }

        let effectiveSteps = steps.isEmpty ? timelineSegments.flattenedSteps : steps
        let hasRenderableContent = responsePreview.trimmedNonEmpty != nil
            || !effectiveSteps.isEmpty
            || !timelineSegments.isEmpty
            || grillQuestion != nil
            || interactiveOutcome != nil
        if hasRenderableContent, !messages.contains(where: { $0.id == event.id }) {
            messages.append(
                ConversationMessage(
                    id: event.id,
                    role: .agent,
                    text: responsePreview,
                    timestamp: event.timestamp,
                    executionSteps: effectiveSteps,
                    timelineSegments: timelineSegments,
                    totalWorkedDurationMilliseconds: totalDurationMilliseconds,
                    hasFileChangesInTurn: hasFileChangesInTurn,
                    grillQuestionPayload: grillQuestion,
                    hasActionablePlanArtifact: hasActionablePlan,
                    actorTag: event.actorTag,
                    actorRoleTitle: actorRoleTitle ?? event.actorTag.defaultRoleTitle,
                    interactiveOutcome: interactiveOutcome
                )
            )
        }
        pendingGrillPayload = grillQuestion
        if hasActionablePlan, interactiveOutcome == nil, activeStickyMode?.commandKind == .plan {
            pendingPlanConfirmationMessageID = event.id
        }
        if event.actorTag.isDefaultRoot {
            markActiveUserTurnCompletedIfNeeded()
        }
    }

    package static func previewMock() -> ChatSessionStore {
        ChatSessionStore(initialSnapshot: .previewSample, port: .previewMock)
    }
}
