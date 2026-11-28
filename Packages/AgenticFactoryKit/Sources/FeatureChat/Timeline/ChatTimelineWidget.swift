// ABOUTME: FeatureChat/Timeline/ChatTimelineWidget.swift
// ROLE: Корневой хост конвейерной ленты чата с Telegram-бабблами, ScrollSpy, умным автоскроллом и FIFO-очередью.
// BOUNDARIES: Читает только @Environment(ChatSessionStore.self) и DesignSystem; якорная полоса монтируется снаружи в leadingGutter.
// CONTEXT: Модуль FeatureChat (Timeline) пакета AgenticFactoryKit.

package import SwiftUI
import DesignSystem
import Domain
import PresentationState

/// Не-наблюдаемое хранилище геометрии видимых сообщений для ScrollSpy (без инвалидации SwiftUI `body` при скролле).
@MainActor
private final class ChatScrollSpyStorage {
    var visibleMessageSpans: [UUID: ChatTimelineScrollSpy.VisibleSpan] = [:]
}

/// Корневой виджет конвейерной интерактивной ленты чата агентов.
package struct ChatTimelineWidget: View {
    nonisolated enum Tokens {
        static let scrollCoordinateSpace = "chat-timeline-scroll"
        static let streamingTurnID = "streaming-turn"
        static let bottomSentinelID = "chat-timeline-bottom-sentinel"
        static let streamScrollThrottleSeconds: TimeInterval = 0.12
    }

    @Environment(ChatSessionStore.self) var chatSession
    @Environment(LanguageManager.self) var injectedLanguageManager: LanguageManager?

    @State var scrollViewportSize: CGSize = .zero
    @State private var scrollSpyStorage = ChatScrollSpyStorage()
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
            scrollSpyStorage.visibleMessageSpans.removeAll()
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
                assetImageName: AppBackgroundAssetTokens.chatWelcomeLogoName,
                maxImageWidth: DSChatMetrics.welcomeLogoMaxWidth,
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

                ForEach(chatSession.liveTimelineEntries) { entry in
                    liveTimelineEntryView(entry)
                        .id(entry.id)
                }

                if chatSession.isTurnInFlight {
                    ChatLiveConveyorSectionView(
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
                scrollSpyStorage.visibleMessageSpans[messageID] = span
            } else {
                scrollSpyStorage.visibleMessageSpans.removeValue(forKey: messageID)
            }
            recomputeScrollSpy()
        }
    }

    private func attachScrollObservers(to content: some View, proxy: ScrollViewProxy) -> some View {
        attachLiveStreamScrollObservers(
            to: attachSessionScrollObservers(to: content, proxy: proxy),
            proxy: proxy
        )
    }

    private func attachSessionScrollObservers(to content: some View, proxy: ScrollViewProxy) -> some View {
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
            .onChange(of: chatSession.scrollRequestNonce) { _, _ in
                handleAnchorRailScrollRequest(proxy: proxy)
            }
    }

    private func attachLiveStreamScrollObservers(to content: some View, proxy: ScrollViewProxy) -> some View {
        content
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
            .onChange(of: chatSession.liveTimelineEntries.count) { _, _ in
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
            visibleSpansByMessageID: scrollSpyStorage.visibleMessageSpans,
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
    func messageBlockView(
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
}

#Preview("ChatTimelineWidget") {
    ChatTimelineWidget()
        .environment(ChatSessionStore.previewMock())
        .environment(LanguageManager.shared)
        .frame(width: 680, height: 480)
        .appAppearanceEnvironment(palette: .light, locale: .current)
}
