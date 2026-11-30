// ABOUTME: FeatureChat/Timeline/ChatTimelineWidget+Blocks.swift
// ROLE: Изолированная секция истории сообщений ленты чата и рендеринг бабблов пользователя, агента и карточек ошибок.
// BOUNDARIES: Читает только историю сообщений и флаги сворачивания в ChatSessionStore без подписки на живой стрим.
// CONTEXT: Декомпозирует структуру ChatTimelineWidget по принципу SRP, изолируя стабильные сообщения от частых обновлений стрима.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Изолированная секция завершённых и исторических сообщений ленты чата (не пересчитывается на чанках стриминга).
struct ChatHistoryMessagesSectionView: View {
    @Environment(ChatSessionStore.self) private var chatSession

    let containerWidth: CGFloat
    let viewportHeight: CGFloat
    let languageManager: LanguageManager
    let scrollSpyStorage: ChatScrollSpyStorage
    let onScheduleScrollSpy: () -> Void

    var body: some View {
        let messages = chatSession.messages
        let lastFileChangeIndex = messages.lastIndex(where: \.hasFileChangesInTurn)
        let lastSystemStatusIndex = messages.lastIndex(where: { $0.role == .systemStatus })

        ForEach(Array(messages.enumerated()), id: \.element.id) { index, message in
            trackMessageVisibility(
                messageBlockView(
                    message,
                    in: messages,
                    at: index,
                    lastFileChangeIndex: lastFileChangeIndex,
                    lastSystemStatusIndex: lastSystemStatusIndex
                ),
                messageID: message.id
            )
            .id(message.id)
        }
    }

    private func trackMessageVisibility(_ content: some View, messageID: UUID) -> some View {
        content.onGeometryChange(
            for: ChatTimelineScrollSpy.VisibleSpan?.self
        ) { geo in
            let frame = geo.frame(in: .named(ChatTimelineWidget.Tokens.scrollCoordinateSpace))
            guard frame.maxY > 0, frame.minY < max(1, viewportHeight) else {
                return nil
            }
            return ChatTimelineScrollSpy.VisibleSpan(
                minY: ChatTimelineScrollSpy.VisibleSpan.quantized(frame.minY),
                maxY: ChatTimelineScrollSpy.VisibleSpan.quantized(frame.maxY)
            )
        } action: { span in
            if let span {
                scrollSpyStorage.visibleMessageSpans[messageID] = span
            } else {
                scrollSpyStorage.visibleMessageSpans.removeValue(forKey: messageID)
            }
            onScheduleScrollSpy()
        }
    }

    @ViewBuilder
    private func messageBlockView(
        _ message: ConversationMessage,
        in messages: [ConversationMessage],
        at index: Int,
        lastFileChangeIndex: Int?,
        lastSystemStatusIndex: Int?
    ) -> some View {
        switch message.role {
        case .user:
            let hasFileChangesOnward = lastFileChangeIndex.map { $0 >= index } ?? false
            ChatUserMessageRowHostView(
                message: message,
                hasFileChangesFromTurnOnward: hasFileChangesOnward,
                containerWidth: containerWidth,
                languageManager: languageManager
            )
        case .agent:
            agentMessageBlock(message, in: messages, at: index)
        case .systemStatus:
            if let turnError = message.turnError {
                ChatSystemStatusRowHostView(
                    messageID: message.id,
                    turnError: turnError,
                    isLatestSystemStatus: lastSystemStatusIndex == index,
                    languageManager: languageManager
                )
            }
        }
    }

    private func agentMessageBlock(
        _ message: ConversationMessage,
        in messages: [ConversationMessage],
        at index: Int
    ) -> some View {
        let groupPosition = agentGroupPosition(in: messages, at: index)
        let layout = ChatAgentBubbleLayoutContext(
            containerWidth: containerWidth,
            groupPosition: groupPosition,
            isActorActive: false
        )

        return VStack(alignment: .leading, spacing: DSSpacing.xs) {
            if !message.timelineSegments.isEmpty {
                chronologicalAgentSegmentsView(message: message, layout: layout)
            } else {
                legacyAgentMessageContent(message: message, layout: layout)
            }
        }
    }

    @ViewBuilder
    private func chronologicalAgentSegmentsView(
        message: ConversationMessage,
        layout: ChatAgentBubbleLayoutContext
    ) -> some View {
        if !message.externalHookSteps.isEmpty {
            operationsStripView(
                messageID: message.id,
                steps: message.externalHookSteps,
                durationMs: message.externalHookSteps.compactMap(\.durationMilliseconds).reduce(0, +)
            )
        }
        let lastTextSegmentID = message.timelineSegments.last(where: \.isText)?.id
        ForEach(message.timelineSegments) { segment in
            switch segment {
            case let .steps(segmentID, items):
                operationsStripView(
                    messageID: segmentID,
                    steps: items,
                    durationMs: items.compactMap(\.durationMilliseconds).reduce(0, +)
                )
            case let .text(segmentID, content, _):
                chronologicalTextSegmentBubble(
                    message: message,
                    segmentID: segmentID,
                    content: content,
                    isLastText: segmentID == lastTextSegmentID,
                    layout: layout
                )
            }
        }
    }

    private func chronologicalTextSegmentBubble(
        message: ConversationMessage,
        segmentID: UUID,
        content: String,
        isLastText: Bool,
        layout: ChatAgentBubbleLayoutContext
    ) -> some View {
        let segmentMessage = ConversationMessage(
            id: isLastText ? message.id : segmentID,
            role: .agent,
            text: content,
            timestamp: message.timestamp,
            hasFileChangesInTurn: isLastText ? message.hasFileChangesInTurn : false,
            compactionSummary: isLastText ? message.compactionSummary : nil,
            actorTag: message.actorTag,
            actorRoleTitle: message.actorRoleTitle,
            interactiveOutcome: isLastText ? message.interactiveOutcome : nil,
            taskRating: isLastText ? message.taskRating : nil
        )
        return ChatAgentTurnBubbleView(
            message: segmentMessage,
            languageManager: languageManager,
            layout: layout,
            onRateTurn: isLastText ? { id, rating in
                Task { await chatSession.rateAgentTurn(messageID: id, rating: rating) }
            } : { _, _ in }
        )
        .equatable()
    }

    @ViewBuilder
    private func legacyAgentMessageContent(
        message: ConversationMessage,
        layout: ChatAgentBubbleLayoutContext
    ) -> some View {
        let allSteps = message.externalHookSteps + message.executionSteps
        let hasVisibleBubbleContent = message.text.trimmedNonEmpty != nil ||
            message.compactionSummary != nil ||
            message.interactiveOutcome != nil

        if !allSteps.isEmpty {
            operationsStripView(
                messageID: message.id,
                steps: allSteps,
                durationMs: message.resolvedWorkedDurationMilliseconds
            )
        }

        if hasVisibleBubbleContent {
            ChatAgentTurnBubbleView(
                message: message,
                languageManager: languageManager,
                layout: layout,
                onRateTurn: { id, rating in
                    Task {
                        await chatSession.rateAgentTurn(messageID: id, rating: rating)
                    }
                }
            )
            .equatable()
        }
    }

    private func operationsStripView(
        messageID: UUID,
        steps: [ConversationAgentStepItem],
        durationMs: Int
    ) -> some View {
        let stepIDs = Set(steps.map(\.id))
        let scopedExpandedStepIDs = chatSession.expandedStepIDs.intersection(stepIDs)
        return ChatOperationsStripView(
            messageID: messageID,
            steps: steps,
            totalDurationMilliseconds: durationMs,
            isStreaming: false,
            isGroupExpanded: chatSession.isStepGroupExpanded(for: messageID),
            expandedStepIDs: scopedExpandedStepIDs,
            languageManager: languageManager,
            onToggleGroup: { chatSession.toggleStepGroupExpansion(for: messageID) },
            onToggleStep: { stepID in chatSession.toggleStepDetailExpansion(for: stepID) },
            onRevealInFinder: { path in chatSession.revealFileInFinder(path) },
            onOpenLiveBrowser: { chatSession.openLiveBrowser() }
        )
        .equatable()
    }

    private func agentGroupPosition(in messages: [ConversationMessage], at index: Int) -> AgentBubbleGroupPosition {
        let current = messages[index]
        guard current.role == .agent, current.compactionSummary == nil else {
            return .standalone
        }
        let hasPrevSameActor: Bool = {
            guard index > 0 else { return false }
            let prev = messages[index - 1]
            let currentHasSteps = !(current.externalHookSteps + current.executionSteps).isEmpty
            return prev.role == .agent && prev.compactionSummary == nil &&
                prev.actorTag == current.actorTag && !currentHasSteps
        }()
        let hasNextSameActor: Bool = {
            guard index + 1 < messages.count else { return false }
            let next = messages[index + 1]
            let nextHasSteps = !(next.externalHookSteps + next.executionSteps).isEmpty
            return next.role == .agent && next.compactionSummary == nil &&
                next.actorTag == current.actorTag && !nextHasSteps
        }()
        switch (hasPrevSameActor, hasNextSameActor) {
        case (false, false): return .standalone
        case (false, true): return .first
        case (true, true): return .middle
        case (true, false): return .last
        }
    }
}

/// Тонкая обёртка для баббла пользователя, изолирующая чтение `isTurnInFlight`/`activeUserMessageID`.
private struct ChatUserMessageRowHostView: View {
    @Environment(ChatSessionStore.self) private var chatSession

    let message: ConversationMessage
    let hasFileChangesFromTurnOnward: Bool
    let containerWidth: CGFloat
    let languageManager: LanguageManager

    var body: some View {
        var effectiveMessage = message
        if message.deliveryStatus == .inProgress ||
            (chatSession.activeUserMessageID == message.id && chatSession.isTurnInFlight) {
            effectiveMessage.deliveryStatus = .inProgress
        }

        return ChatUserTurnBubbleView(
            message: effectiveMessage,
            hasFileChangesFromTurnOnward: hasFileChangesFromTurnOnward,
            containerWidth: containerWidth,
            languageManager: languageManager,
            onRevealInFinder: { path in
                chatSession.revealFileInFinder(path)
            },
            onConfirmUndo: { id, revertFiles in
                Task {
                    _ = await chatSession.confirmUndo(for: id, revertFileChanges: revertFiles)
                }
            }
        )
        .equatable()
    }
}

/// Тонкая обёртка для системной карточки ошибки, изолирующая чтение состояния паузы очереди.
private struct ChatSystemStatusRowHostView: View {
    @Environment(ChatSessionStore.self) private var chatSession

    let messageID: UUID
    let turnError: ConversationTurnErrorInfo
    let isLatestSystemStatus: Bool
    let languageManager: LanguageManager

    var body: some View {
        let showsQueueControls = isLatestSystemStatus
            && chatSession.isQueuePaused
            && !chatSession.queuedPrompts.isEmpty
        ChatErrorCenterCardView(
            messageID: messageID,
            errorInfo: turnError,
            showsQueueControls: showsQueueControls,
            languageManager: languageManager,
            actions: ChatErrorRecoveryActions(
                onRetry: turnError.sourceUserMessageID.map { sourceID in
                    { Task { await chatSession.retryFailedTurn(sourceUserMessageID: sourceID) } }
                },
                onResumeQueue: { Task { await chatSession.resumePausedQueue() } },
                onClearQueue: { chatSession.clearPausedQueue() }
            )
        )
        .equatable()
    }
}
