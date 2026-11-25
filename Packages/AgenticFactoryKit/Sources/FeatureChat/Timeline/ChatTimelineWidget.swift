// ABOUTME: FeatureChat/Timeline/ChatTimelineWidget.swift
// ROLE: Корневой хост конвейерной ленты чата с Telegram-бабблами, ScrollSpy, умным автоскроллом и FIFO-очередью.
// BOUNDARIES: Читает только @Environment(ChatSessionStore.self) и DesignSystem; якорная полоса монтируется снаружи в leadingGutter.
// CONTEXT: Модуль FeatureChat (Timeline) пакета AgenticFactoryKit.

package import SwiftUI
import DesignSystem
import Domain
import PresentationState

/// Корневой виджет конвейерной интерактивной ленты чата агентов.
package struct ChatTimelineWidget: View {
    nonisolated enum Tokens {
        static let scrollCoordinateSpace = "chat-timeline-scroll"
        static let streamingTurnID = "streaming-turn"
        static let bottomSentinelID = "chat-timeline-bottom-sentinel"
        static let streamingOperationsID = UUID()
        static let streamScrollThrottleSeconds: TimeInterval = 0.12
    }

    @Environment(ChatSessionStore.self) var chatSession
    @Environment(LanguageManager.self) var injectedLanguageManager: LanguageManager?

    @State var scrollViewportSize: CGSize = .zero
    @State var visibleMessageSpans: [UUID: ChatTimelineScrollSpy.VisibleSpan] = [:]
    @State var isPinnedToBottom = true
    @State var userScrollPhase: ScrollPhase = .idle
    @State var programmaticScrollTargetID: UUID?
    @State private var lastStreamScrollAt: Date = .distantPast

    package init() {}

    var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var streamingTotalCharCount: Int {
        chatSession.streamingResponses.reduce(0) { $0 + $1.text.count }
    }

    private var bottomTimelinePadding: CGFloat {
        let hasExpandedOverlay = chatSession.activeInteractiveOverlay != nil
            && !chatSession.isInteractiveOverlayMinimized
        return DSChatMetrics.timelineBottomPadding
            + (hasExpandedOverlay ? DSChatMetrics.timelineBottomOverlayExtraPadding : 0)
    }

    package var body: some View {
        ZStack(alignment: .bottom) {
            timelineScrollHost

            if let overlayKind = chatSession.activeInteractiveOverlay {
                ChatInteractiveOverlayView(
                    kind: overlayKind,
                    languageManager: languageManager
                )
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .onChange(of: chatSession.activeSessionID) { _, _ in
            visibleMessageSpans.removeAll()
            programmaticScrollTargetID = nil
            isPinnedToBottom = true
        }
        .accessibilityIdentifier(AppAccessibilityIDs.Chat.timeline)
    }

    @ViewBuilder
    private var timelineScrollHost: some View {
        if chatSession.messages.isEmpty,
           !chatSession.isTurnInFlight,
           chatSession.queuedPrompts.isEmpty {
            DSEmptyState(
                systemImage: AppSymbols.chatBubble,
                title: AppStrings.Chat.emptyPlaceholder(manager: languageManager),
                accessibilityID: AppAccessibilityIDs.Chat.emptyState
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { proxy in
                attachScrollObservers(to: timelineScrollList, proxy: proxy)
            }
        }
    }

    private var timelineScrollList: some View {
        let lastFileChangeIndex = chatSession.messages.lastIndex(where: \.hasFileChangesInTurn)
        let lastSystemStatusIndex = chatSession.messages.lastIndex(where: { $0.role == .systemStatus })
        return ScrollView(.vertical) {
            LazyVStack(alignment: .leading, spacing: DSSpacing.md) {
                ForEach(Array(chatSession.messages.enumerated()), id: \.element.id) { index, message in
                    trackMessageVisibility(
                        messageBlockView(
                            message,
                            at: index,
                            lastFileChangeIndex: lastFileChangeIndex,
                            lastSystemStatusIndex: lastSystemStatusIndex
                        ),
                        messageID: message.id
                    )
                    .id(message.id)
                }

                ForEach(chatSession.streamingResponses) { streamState in
                    streamingAssistantBubbleView(for: streamState)
                        .id(streamState.bubbleID)
                }

                if chatSession.isTurnInFlight {
                    ChatLiveConveyorSectionView(
                        streamingOperationsID: Tokens.streamingOperationsID,
                        languageManager: languageManager
                    )
                    .id(Tokens.streamingTurnID)
                }

                if !chatSession.queuedPrompts.isEmpty {
                    ChatQueuedPromptsSectionView(
                        containerWidth: scrollViewportSize.width,
                        languageManager: languageManager
                    )
                }

                Color.clear
                    .frame(height: 1)
                    .id(Tokens.bottomSentinelID)
            }
            .padding(.leading, DSSpacing.lg)
            .padding(.trailing, DSSpacing.lg + DSChatMetrics.macScrollbarTrailingClearance)
            .padding(.top, DSChatMetrics.timelineTopPadding)
            .padding(.bottom, bottomTimelinePadding)
        }
        .coordinateSpace(name: Tokens.scrollCoordinateSpace)
        .dsScrollEdgeFade()
        .onGeometryChange(for: CGSize.self) { geo in
            geo.size
        } action: { newSize in
            scrollViewportSize = newSize
            recomputeScrollSpy()
        }
        .onScrollPhaseChange { _, newPhase in
            userScrollPhase = newPhase
            if newPhase == .interacting || newPhase == .decelerating {
                programmaticScrollTargetID = nil
            }
        }
        .onScrollGeometryChange(for: Bool.self) { geo in
            let distanceFromBottom = geo.contentSize.height - (geo.contentOffset.y + geo.visibleRect.height)
            return distanceFromBottom <= DSChatMetrics.autoScrollBottomThreshold
        } action: { _, nearBottom in
            if nearBottom {
                isPinnedToBottom = true
            } else if userScrollPhase == .interacting || userScrollPhase == .decelerating {
                isPinnedToBottom = false
            }
        }
    }

    private func trackMessageVisibility(_ content: some View, messageID: UUID) -> some View {
        content.onGeometryChange(
            for: ChatTimelineScrollSpy.VisibleSpan?.self
        ) { [viewportHeight = scrollViewportSize.height] geo in
            let frame = geo.frame(in: .named(Tokens.scrollCoordinateSpace))
            guard frame.maxY > 0, frame.minY < max(1, viewportHeight) else {
                return nil
            }
            return ChatTimelineScrollSpy.VisibleSpan(minY: frame.minY, maxY: frame.maxY)
        } action: { span in
            if let span {
                visibleMessageSpans[messageID] = span
            } else {
                visibleMessageSpans.removeValue(forKey: messageID)
            }
            recomputeScrollSpy()
        }
    }

    private func attachScrollObservers(to content: some View, proxy: ScrollViewProxy) -> some View {
        content
            .onAppear {
                isPinnedToBottom = true
                scrollToLatest(proxy: proxy, animated: false)
            }
            .onChange(of: chatSession.activeManifest?.sessionID) { _, _ in
                programmaticScrollTargetID = nil
                isPinnedToBottom = true
                scrollToLatest(proxy: proxy, animated: false)
            }
            .onChange(of: chatSession.userSubmitScrollNonce) { _, _ in
                programmaticScrollTargetID = nil
                isPinnedToBottom = true
                scrollToLatest(proxy: proxy, animated: true)
            }
            .onChange(of: chatSession.messages.count) { _, _ in
                recomputeScrollSpy()
                if isPinnedToBottom {
                    scrollToLatest(proxy: proxy, animated: true)
                }
            }
            .onChange(of: chatSession.isTurnInFlight) { _, _ in
                if isPinnedToBottom {
                    scrollToLatest(proxy: proxy, animated: false)
                }
            }
            .onChange(of: chatSession.liveStreamingSteps.count) { _, _ in
                if isPinnedToBottom {
                    scrollToLatest(proxy: proxy, animated: false)
                }
            }
            .onChange(of: chatSession.thinkingActors.count) { _, _ in
                if isPinnedToBottom {
                    scrollToLatest(proxy: proxy, animated: false)
                }
            }
            .onChange(of: chatSession.queuedPrompts.count) { _, _ in
                if isPinnedToBottom {
                    scrollToLatest(proxy: proxy, animated: true)
                }
            }
            .onChange(of: streamingTotalCharCount) { _, _ in
                guard isPinnedToBottom else { return }
                let now = Date()
                guard now.timeIntervalSince(lastStreamScrollAt) >= Tokens.streamScrollThrottleSeconds else {
                    return
                }
                lastStreamScrollAt = now
                scrollToLatest(proxy: proxy, animated: false)
            }
            .onChange(of: chatSession.scrollRequestNonce) { _, _ in
                handleAnchorRailScrollRequest(proxy: proxy)
            }
    }

    private func handleAnchorRailScrollRequest(proxy: ScrollViewProxy) {
        guard let targetID = chatSession.scrollRequestTargetID else { return }
        programmaticScrollTargetID = targetID
        isPinnedToBottom = false
        chatSession.updateActiveVisibleUserMessage(targetID)
        withAnimation(DSAnimation.micro) {
            proxy.scrollTo(targetID, anchor: .top)
        }
    }

    private func recomputeScrollSpy() {
        if let targetID = programmaticScrollTargetID,
           chatSession.messages.contains(where: { $0.id == targetID && $0.role == .user }) {
            chatSession.updateActiveVisibleUserMessage(targetID)
            return
        }
        let resolved = ChatTimelineScrollSpy.activePromptID(
            messages: chatSession.messages,
            visibleSpansByMessageID: visibleMessageSpans,
            viewportHeight: scrollViewportSize.height,
            isPinnedToBottom: isPinnedToBottom
        )
        if let resolved {
            chatSession.updateActiveVisibleUserMessage(resolved)
        }
    }

    private func scrollToLatest(proxy: ScrollViewProxy, animated: Bool) {
        let scrollAction = {
            proxy.scrollTo(Tokens.bottomSentinelID, anchor: .bottom)
        }
        if animated {
            withAnimation(DSAnimation.micro, scrollAction)
        } else {
            scrollAction()
        }
    }

    @ViewBuilder
    private func messageBlockView(
        _ message: ConversationMessage,
        at index: Int,
        lastFileChangeIndex: Int?,
        lastSystemStatusIndex: Int?
    ) -> some View {
        switch message.role {
        case .user:
            userMessageBlock(message, at: index, lastFileChangeIndex: lastFileChangeIndex)
        case .agent:
            agentMessageBlock(message, at: index)
        case .systemStatus:
            systemStatusBlock(message, at: index, lastSystemStatusIndex: lastSystemStatusIndex)
        }
    }

    private func userMessageBlock(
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

    private func agentMessageBlock(_ message: ConversationMessage, at index: Int) -> some View {
        let allSteps = message.externalHookSteps + message.executionSteps
        let hasVisibleBubbleContent = message.text.trimmedNonEmpty != nil ||
            message.compactionSummary != nil ||
            message.interactiveOutcome != nil
        let groupPosition = agentGroupPosition(at: index)
        let isActorActive = chatSession.isTurnInFlight && (
            chatSession.streamingResponses.contains(where: { $0.actorTag == message.actorTag }) ||
                chatSession.thinkingActorsByCode[message.actorTag.code] != nil
        )

        return VStack(alignment: .leading, spacing: DSSpacing.xs) {
            if !allSteps.isEmpty {
                ChatOperationsStripView(
                    messageID: message.id,
                    steps: allSteps,
                    totalDurationMilliseconds: message.resolvedWorkedDurationMilliseconds,
                    isStreaming: false,
                    isGroupExpanded: chatSession.isStepGroupExpanded(for: message.id),
                    expandedStepIDs: chatSession.expandedStepIDs,
                    languageManager: languageManager,
                    onToggleGroup: { chatSession.toggleStepGroupExpansion(for: message.id) },
                    onToggleStep: { stepID in chatSession.toggleStepDetailExpansion(for: stepID) },
                    onRevealInFinder: { path in chatSession.revealFileInFinder(path) },
                    onOpenLiveBrowser: { chatSession.openLiveBrowser() }
                )
                .equatable()
            }

            if hasVisibleBubbleContent {
                ChatAgentTurnBubbleView(
                    message: message,
                    languageManager: languageManager,
                    layout: ChatAgentBubbleLayoutContext(
                        containerWidth: scrollViewportSize.width,
                        groupPosition: groupPosition,
                        isActorActive: isActorActive
                    ),
                    onRateTurn: { id, rating in
                        Task {
                            await chatSession.rateAgentTurn(messageID: id, rating: rating)
                        }
                    }
                )
                .equatable()
            }
        }
    }

    @ViewBuilder
    private func systemStatusBlock(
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

    private func streamingAssistantBubbleView(for streamState: ChatActorStreamingState) -> some View {
        let streamingMessage = ConversationMessage(
            id: streamState.bubbleID,
            role: .agent,
            text: streamState.text,
            isStreaming: true,
            actorTag: streamState.actorTag,
            actorRoleTitle: streamState.actorRoleTitle ?? streamState.actorTag.defaultRoleTitle
        )
        return ChatAgentTurnBubbleView(
            message: streamingMessage,
            languageManager: languageManager,
            layout: ChatAgentBubbleLayoutContext(
                containerWidth: scrollViewportSize.width,
                groupPosition: .standalone,
                isActorActive: true
            )
        )
        .equatable()
    }
}

#Preview("ChatTimelineWidget") {
    ChatTimelineWidget()
        .environment(ChatSessionStore.previewMock())
        .environment(LanguageManager.shared)
        .frame(width: 680, height: 480)
        .appAppearanceEnvironment(palette: .light, locale: .current)
}
