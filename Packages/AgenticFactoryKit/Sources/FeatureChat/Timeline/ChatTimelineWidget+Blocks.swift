// ABOUTME: FeatureChat/Timeline/ChatTimelineWidget+Blocks.swift
// ROLE: Рендеринг хронологических блоков сообщений пользователя, агента, сегментов хода и системных карточек ошибок.
// BOUNDARIES: Расширение ChatTimelineWidget поверх DesignSystem, Domain и PresentationState без обращений к Engine*.
// CONTEXT: Выделяет построение строк ленты и сегментов хода для соблюдения лимита размера файлов в модуле FeatureChat.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

extension ChatTimelineWidget {
    func userMessageBlock(
        _ message: ConversationMessage,
        at index: Int,
        lastFileChangeIndex: Int?
    ) -> some View {
        let hasFileChangesOnward = lastFileChangeIndex.map { $0 >= index } ?? false
        var effectiveMessage = message
        if chatSession.isTurnInFlight, chatSession.activeUserMessageID == message.id {
            effectiveMessage.deliveryStatus = .inProgress
        }

        return ChatUserTurnBubbleView(
            message: effectiveMessage,
            hasFileChangesFromTurnOnward: hasFileChangesOnward,
            containerWidth: scrollViewportSize.width,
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

    func agentMessageBlock(_ message: ConversationMessage, at index: Int) -> some View {
        let groupPosition = agentGroupPosition(at: index)
        let layout = ChatAgentBubbleLayoutContext(
            containerWidth: scrollViewportSize.width,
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
                durationMs: message.externalHookSteps.compactMap(\.durationMilliseconds).reduce(0, +),
                isStreaming: false
            )
        }
        let lastTextSegmentID = message.timelineSegments.last(where: \.isText)?.id
        ForEach(message.timelineSegments) { segment in
            switch segment {
            case let .steps(segmentID, items):
                operationsStripView(
                    messageID: segmentID,
                    steps: items,
                    durationMs: items.compactMap(\.durationMilliseconds).reduce(0, +),
                    isStreaming: false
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
                durationMs: message.resolvedWorkedDurationMilliseconds,
                isStreaming: false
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

    func operationsStripView(
        messageID: UUID,
        steps: [ConversationAgentStepItem],
        durationMs: Int,
        isStreaming: Bool
    ) -> some View {
        ChatOperationsStripView(
            messageID: messageID,
            steps: steps,
            totalDurationMilliseconds: durationMs,
            isStreaming: isStreaming,
            isGroupExpanded: isStreaming ? true : chatSession.isStepGroupExpanded(for: messageID),
            expandedStepIDs: chatSession.expandedStepIDs,
            languageManager: languageManager,
            onToggleGroup: isStreaming ? {} : { chatSession.toggleStepGroupExpansion(for: messageID) },
            onToggleStep: { stepID in chatSession.toggleStepDetailExpansion(for: stepID) },
            onRevealInFinder: { path in chatSession.revealFileInFinder(path) },
            onOpenLiveBrowser: { chatSession.openLiveBrowser() }
        )
        .equatable()
    }

    @ViewBuilder
    func systemStatusBlock(
        _ message: ConversationMessage,
        at index: Int,
        lastSystemStatusIndex: Int?
    ) -> some View {
        if let turnError = message.turnError {
            let isLatestSystemStatus = lastSystemStatusIndex == index
            let showsQueueControls = isLatestSystemStatus && chatSession.isQueuePaused && !chatSession.queuedPrompts
                .isEmpty
            ChatErrorCenterCardView(
                messageID: message.id,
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

    @ViewBuilder
    func liveTimelineEntryView(_ entry: ChatLiveTimelineEntry) -> some View {
        switch entry {
        case let .text(id, actorTag, actorRoleTitle, text):
            let streamingMessage = ConversationMessage(
                id: id,
                role: .agent,
                text: text,
                isStreaming: true,
                actorTag: actorTag,
                actorRoleTitle: actorRoleTitle ?? actorTag.defaultRoleTitle
            )
            ChatAgentTurnBubbleView(
                message: streamingMessage,
                languageManager: languageManager,
                layout: ChatAgentBubbleLayoutContext(
                    containerWidth: scrollViewportSize.width,
                    groupPosition: .standalone,
                    isActorActive: true
                )
            )
            .equatable()
        case let .steps(id, _, items):
            operationsStripView(
                messageID: id,
                steps: items,
                durationMs: 0,
                isStreaming: true
            )
        }
    }

    private func agentGroupPosition(at index: Int) -> AgentBubbleGroupPosition {
        let current = chatSession.messages[index]
        guard current.role == .agent, current.compactionSummary == nil else {
            return .standalone
        }
        let hasPrevSameActor: Bool = {
            guard index > 0 else { return false }
            let prev = chatSession.messages[index - 1]
            let currentHasSteps = !(current.externalHookSteps + current.executionSteps).isEmpty
            return prev.role == .agent && prev.compactionSummary == nil &&
                prev.actorTag == current.actorTag && !currentHasSteps
        }()
        let hasNextSameActor: Bool = {
            guard index + 1 < chatSession.messages.count else { return false }
            let next = chatSession.messages[index + 1]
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
