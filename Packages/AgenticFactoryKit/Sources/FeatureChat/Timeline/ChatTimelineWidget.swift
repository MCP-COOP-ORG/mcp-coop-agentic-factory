// ABOUTME: FeatureChat/Timeline/ChatTimelineWidget.swift
// ROLE: Корневой хост конвейерной ленты чата с изолированными секциями истории, живого стрима и нижних оверлеев.
// BOUNDARIES: Читает только @Environment(ChatSessionStore.self) и DesignSystem; якорная полоса монтируется снаружи в leadingGutter.
// CONTEXT: Главный контейнер конвейера сообщений чата, координирующий историю, стриминг ответов агента и интерактивные оверлеи.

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
        static let streamScrollThrottleSeconds: TimeInterval = 0.12
        static let scrollStabilizeDelayMs = 520
    }

    @Environment(ChatSessionStore.self) var chatSession
    @Environment(LanguageManager.self) var injectedLanguageManager: LanguageManager?

    @State private var scrollSpyStorage = ChatScrollSpyStorage()
    @State private var isPinnedToBottom = true
    @State private var scrollToBottomNonce: Int = 0

    package init() {}

    var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    package var body: some View {
        VStack(spacing: 0) {
            ChatSquadAndHandoffsHeaderView(languageManager: languageManager)

            ZStack(alignment: .bottom) {
                ChatTimelineScrollHostView(
                    isPinnedToBottom: $isPinnedToBottom,
                    scrollToBottomNonce: $scrollToBottomNonce,
                    scrollSpyStorage: scrollSpyStorage,
                    languageManager: languageManager
                )

                ChatTimelineOverlayHostView(
                    isPinnedToBottom: isPinnedToBottom,
                    languageManager: languageManager
                ) {
                    scrollToBottomNonce &+= 1
                }
            }
        }
        .onChange(of: chatSession.activeSessionID) { _, _ in
            scrollSpyStorage.resetForSessionSwitch()
            isPinnedToBottom = true
        }
        .onDisappear {
            scrollSpyStorage.cancelAllTasks()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.Chat.timeline)
    }
}

/// Верхняя полоса плана отряда и кликабельных чипов хэндоффов `#H-N` активной сессии.
private struct ChatSquadAndHandoffsHeaderView: View {
    @Environment(ChatSessionStore.self) private var chatSession
    @State private var inspectedHandoffID: HandoffID?

    let languageManager: LanguageManager

    var body: some View {
        let roster = chatSession.activeSquadPlanRoster
        let chips = chatSession.activeHandoffChips

        if roster != nil || !chips.isEmpty {
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                if let roster {
                    ChatSquadPlanRosterBarView(roster: roster, languageManager: languageManager)
                }
                if !chips.isEmpty {
                    handoffChipsBar(chips)
                }
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.top, DSSpacing.xs)
        }
    }

    private func handoffChipsBar(_ chips: [HandoffChipProjection]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DSSpacing.xs) {
                ForEach(chips) { chip in
                    DSChip(
                        text: chip.headline,
                        codePrefix: chip.id.displayTag,
                        systemImage: AppSymbols.handoffEnvelope,
                        tone: chipTone(chip.status),
                        accessibilityID: AppAccessibilityIDs.Chat.chatHandoffChip(chip.id.rawValue),
                        onTap: {
                            inspectedHandoffID = inspectedHandoffID == chip.id ? nil : chip.id
                        }
                    )
                    .popover(
                        isPresented: Binding(
                            get: { inspectedHandoffID == chip.id },
                            set: { isPresented in
                                if !isPresented, inspectedHandoffID == chip.id {
                                    inspectedHandoffID = nil
                                }
                            }
                        ),
                        arrowEdge: .bottom
                    ) {
                        ChatHandoffEnvelopePopoverView(
                            chip: chip,
                            sessionID: chatSession.activeSessionID,
                            languageManager: languageManager
                        )
                    }
                }
            }
        }
    }

    private func chipTone(_ status: HandoffOutcomeStatus) -> DSTone {
        switch status {
        case .completed: .success
        case .partial: .warning
        case .architecturalBlocker: .danger
        }
    }
}

/// Хост прокручиваемой области ленты и пустого экрана приветствия.
private struct ChatTimelineScrollHostView: View {
    @Environment(ChatSessionStore.self) private var chatSession

    @State private var scrollViewportSize: CGSize = .zero
    @Binding var isPinnedToBottom: Bool
    @Binding var scrollToBottomNonce: Int
    let scrollSpyStorage: ChatScrollSpyStorage
    let languageManager: LanguageManager

    private var isTimelineEmpty: Bool {
        chatSession.messages.isEmpty
            && !chatSession.isTurnInFlight
            && chatSession.queuedPrompts.isEmpty
    }

    var body: some View {
        if isTimelineEmpty {
            DSEmptyState(
                assetImageName: AppBackgroundAssetTokens.chatWelcomeLogoName,
                maxImageWidth: DSChatMetrics.welcomeLogoMaxWidth,
                accessibilityID: AppAccessibilityIDs.Chat.emptyState
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { proxy in
                attachSessionScrollObservers(to: timelineScrollList(proxy: proxy), proxy: proxy)
            }
        }
    }

    private func timelineScrollList(proxy: ScrollViewProxy) -> some View {
        ScrollView(.vertical) {
            LazyVStack(alignment: .leading, spacing: DSChatMetrics.turnBlockSpacing) {
                ChatHistoryMessagesSectionView(
                    containerWidth: scrollViewportSize.width,
                    viewportHeight: scrollViewportSize.height,
                    languageManager: languageManager,
                    scrollSpyStorage: scrollSpyStorage,
                    onScheduleScrollSpy: scheduleScrollSpyRecompute
                )

                ChatLiveStreamSectionView(
                    containerWidth: scrollViewportSize.width,
                    languageManager: languageManager
                )

                Color.clear
                    .frame(height: 1)
                    .id(ChatTimelineWidget.Tokens.bottomSentinelID)
            }
            .padding(.leading, DSSpacing.lg)
            .padding(.trailing, DSSpacing.lg + DSChatMetrics.macScrollbarTrailingClearance)
            .padding(.top, DSChatMetrics.timelineTopPadding)
            .modifier(ChatTimelineBottomPaddingModifier())
        }
        .background {
            ChatLiveAutoScrollObserverView(
                proxy: proxy,
                isPinnedToBottom: isPinnedToBottom,
                scrollSpyStorage: scrollSpyStorage
            )
        }
        .coordinateSpace(name: ChatTimelineWidget.Tokens.scrollCoordinateSpace)
        .dsScrollEdgeFade()
        .onGeometryChange(for: CGSize.self) { geo in
            geo.size
        } action: { newSize in
            scrollViewportSize = newSize
            scheduleScrollSpyRecompute()
        }
        .onScrollPhaseChange { _, newPhase in
            scrollSpyStorage.userScrollPhase = newPhase
            if newPhase == .interacting || newPhase == .decelerating {
                scrollSpyStorage.cancelStabilization()
                scrollSpyStorage.programmaticScrollTargetID = nil
            }
        }
        .onScrollGeometryChange(for: Bool.self) { geo in
            let distanceFromBottom = geo.contentSize.height - (geo.contentOffset.y + geo.visibleRect.height)
            return distanceFromBottom <= DSChatMetrics.autoScrollBottomThreshold
        } action: { _, nearBottom in
            if nearBottom {
                isPinnedToBottom = true
            } else if scrollSpyStorage.userScrollPhase == .interacting
                || scrollSpyStorage.userScrollPhase == .decelerating {
                isPinnedToBottom = false
            }
        }
    }

    private func attachSessionScrollObservers(to content: some View, proxy: ScrollViewProxy) -> some View {
        content
            .onAppear {
                isPinnedToBottom = true
                scrollToLatest(proxy: proxy, animated: false)
            }
            .onChange(of: chatSession.activeManifest?.sessionID) { _, _ in
                scrollSpyStorage.programmaticScrollTargetID = nil
                isPinnedToBottom = true
                scrollToLatest(proxy: proxy, animated: false)
            }
            .onChange(of: chatSession.userSubmitScrollNonce) { _, _ in
                scrollSpyStorage.programmaticScrollTargetID = nil
                isPinnedToBottom = true
                scrollToLatest(proxy: proxy, animated: true)
            }
            .onChange(of: chatSession.messages.count) { _, _ in
                scheduleScrollSpyRecompute()
                if isPinnedToBottom {
                    scrollToLatest(proxy: proxy, animated: true)
                }
            }
            .onChange(of: chatSession.scrollRequestNonce) { _, _ in
                handleAnchorRailScrollRequest(proxy: proxy)
            }
            .onChange(of: scrollToBottomNonce) { _, _ in
                scrollSpyStorage.cancelStabilization()
                scrollSpyStorage.programmaticScrollTargetID = nil
                isPinnedToBottom = true
                scrollToLatest(proxy: proxy, animated: true)
            }
    }

    private func handleAnchorRailScrollRequest(proxy: ScrollViewProxy) {
        guard let targetID = chatSession.scrollRequestTargetID else { return }
        scrollSpyStorage.cancelStabilization()

        let lastUserPromptID = chatSession.messages.last(where: { $0.role == .user })?.id
        chatSession.updateActiveVisibleUserMessage(targetID)

        if targetID == lastUserPromptID {
            scrollSpyStorage.programmaticScrollTargetID = nil
            isPinnedToBottom = true
            scrollToLatest(proxy: proxy, animated: true)
            scheduleBottomStabilization(proxy: proxy)
            return
        }

        scrollSpyStorage.programmaticScrollTargetID = targetID
        isPinnedToBottom = false
        withAnimation(DSAnimation.smoothScroll) {
            proxy.scrollTo(targetID, anchor: .top)
        }
        scheduleTopStabilization(targetID: targetID, proxy: proxy)
    }

    private func scheduleTopStabilization(targetID: UUID, proxy: ScrollViewProxy) {
        scrollSpyStorage.scrollStabilizationTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(ChatTimelineWidget.Tokens.scrollStabilizeDelayMs))
            guard !Task.isCancelled,
                  scrollSpyStorage.programmaticScrollTargetID == targetID,
                  scrollSpyStorage.userScrollPhase != .interacting else {
                return
            }
            withAnimation(DSAnimation.micro) {
                proxy.scrollTo(targetID, anchor: .top)
            }
        }
    }

    private func scheduleBottomStabilization(proxy: ScrollViewProxy) {
        scrollSpyStorage.scrollStabilizationTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(ChatTimelineWidget.Tokens.scrollStabilizeDelayMs))
            guard !Task.isCancelled, isPinnedToBottom, scrollSpyStorage.userScrollPhase != .interacting else {
                return
            }
            withAnimation(DSAnimation.micro) {
                proxy.scrollTo(ChatTimelineWidget.Tokens.bottomSentinelID, anchor: .bottom)
            }
        }
    }

    private func scheduleScrollSpyRecompute() {
        scrollSpyStorage.scheduleThrottledRecompute {
            recomputeScrollSpyNow()
        }
    }

    private func recomputeScrollSpyNow() {
        let messages = chatSession.messages
        if let targetID = scrollSpyStorage.programmaticScrollTargetID,
           messages.contains(where: { $0.id == targetID && $0.role == .user }) {
            chatSession.updateActiveVisibleUserMessage(targetID)
            return
        }
        let ownerMap = scrollSpyStorage.ownerMap(for: messages)
        let resolved = ChatTimelineScrollSpy.activePromptID(
            messages: messages,
            ownerByMessage: ownerMap,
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
            proxy.scrollTo(ChatTimelineWidget.Tokens.bottomSentinelID, anchor: .bottom)
        }
        if animated {
            withAnimation(DSAnimation.smoothScroll, scrollAction)
        } else {
            scrollAction()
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
