// ABOUTME: FeatureChat/Timeline/ChatTimelineSections.swift
// ROLE: Изолированные View-секции ленты чата (живой стрим, автоскролл, оверлеи) и не-наблюдаемое хранилище ScrollSpy.
// BOUNDARIES: Запрещены прямые импорты Engine* и AppKit; каждая секция подписывается только на минимальный срез ChatSessionStore.
// CONTEXT: Разрезает AttributeGraph в ChatTimelineWidget, предотвращая перерисовку истории сообщений на чанках стриминга.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Не-наблюдаемое хранилище геометрии, фазы скролла, кэша владельцев и задач стабилизации ScrollSpy.
@MainActor
final class ChatScrollSpyStorage {
    private enum ThrottleTokens {
        static let scrollSpyIntervalSeconds: TimeInterval = 0.1
        static let scrollSpyTrailingMilliseconds: Int = 100
    }

    private struct OwnerMapCacheKey: Equatable {
        let count: Int
        let firstID: UUID?
        let lastID: UUID?
    }

    var visibleMessageSpans: [UUID: ChatTimelineScrollSpy.VisibleSpan] = [:]
    var userScrollPhase: ScrollPhase = .idle
    var programmaticScrollTargetID: UUID?
    var lastStreamScrollAt: Date = .distantPast
    var scrollStabilizationTask: Task<Void, Never>?
    var lastSpyRecomputeAt: Date = .distantPast
    var scrollSpyThrottleTask: Task<Void, Never>?

    private var cachedOwnerMapKey: OwnerMapCacheKey?
    private var cachedOwnerMap: [UUID: UUID] = [:]

    func ownerMap(for messages: [ConversationMessage]) -> [UUID: UUID] {
        let key = OwnerMapCacheKey(
            count: messages.count,
            firstID: messages.first?.id,
            lastID: messages.last?.id
        )
        if cachedOwnerMapKey == key {
            return cachedOwnerMap
        }
        let computed = ChatTimelineScrollSpy.ownerPromptByMessageID(in: messages)
        cachedOwnerMapKey = key
        cachedOwnerMap = computed
        return computed
    }

    func resetForSessionSwitch() {
        cancelAllTasks()
        visibleMessageSpans.removeAll()
        userScrollPhase = .idle
        programmaticScrollTargetID = nil
        lastStreamScrollAt = .distantPast
        lastSpyRecomputeAt = .distantPast
        cachedOwnerMapKey = nil
        cachedOwnerMap.removeAll()
    }

    func cancelStabilization() {
        scrollStabilizationTask?.cancel()
        scrollStabilizationTask = nil
    }

    func cancelAllTasks() {
        cancelStabilization()
        scrollSpyThrottleTask?.cancel()
        scrollSpyThrottleTask = nil
    }

    func scheduleThrottledRecompute(_ perform: @escaping @MainActor () -> Void) {
        let now = Date()
        if now.timeIntervalSince(lastSpyRecomputeAt) >= ThrottleTokens.scrollSpyIntervalSeconds {
            lastSpyRecomputeAt = now
            scrollSpyThrottleTask?.cancel()
            scrollSpyThrottleTask = nil
            perform()
            return
        }
        guard scrollSpyThrottleTask == nil else { return }
        scrollSpyThrottleTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(ThrottleTokens.scrollSpyTrailingMilliseconds))
            guard !Task.isCancelled, let self else { return }
            self.scrollSpyThrottleTask = nil
            self.lastSpyRecomputeAt = Date()
            perform()
        }
    }
}

/// Модификатор нижнего отступа ленты, изолирующий чтение `activeInteractiveOverlay` от корневого `ChatTimelineWidget`.
struct ChatTimelineBottomPaddingModifier: ViewModifier {
    @Environment(ChatSessionStore.self) private var chatSession

    func body(content: Content) -> some View {
        let hasExpandedOverlay = chatSession.activeInteractiveOverlay != nil
            && !chatSession.isInteractiveOverlayMinimized
        let bottomPadding = DSChatMetrics.timelineBottomPadding
            + (hasExpandedOverlay ? DSChatMetrics.timelineBottomOverlayExtraPadding : 0)
        content.padding(.bottom, bottomPadding)
    }
}

/// Изолированная секция живого стрима, выполняемых операций и FIFO-очереди промптов.
struct ChatLiveStreamSectionView: View {
    @Environment(ChatSessionStore.self) private var chatSession

    let containerWidth: CGFloat
    let languageManager: LanguageManager

    var body: some View {
        ForEach(chatSession.liveTimelineEntries) { entry in
            liveTimelineEntryView(entry)
                .id(entry.id)
        }

        if chatSession.isTurnInFlight {
            ChatLiveConveyorSectionView(
                languageManager: languageManager
            )
            .id(ChatTimelineWidget.Tokens.streamingTurnID)
        }

        if !chatSession.queuedPrompts.isEmpty {
            ChatQueuedPromptsSectionView(
                containerWidth: containerWidth,
                languageManager: languageManager
            )
        }
    }

    @ViewBuilder
    private func liveTimelineEntryView(_ entry: ChatLiveTimelineEntry) -> some View {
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
                    containerWidth: containerWidth,
                    groupPosition: .standalone,
                    isActorActive: true
                )
            )
            .equatable()
        case let .steps(id, _, items):
            let stepIDs = Set(items.map(\.id))
            ChatOperationsStripView(
                messageID: id,
                steps: items,
                totalDurationMilliseconds: 0,
                isStreaming: true,
                isGroupExpanded: true,
                expandedStepIDs: chatSession.expandedStepIDs.intersection(stepIDs),
                languageManager: languageManager,
                onToggleGroup: {},
                onToggleStep: { stepID in chatSession.toggleStepDetailExpansion(for: stepID) },
                onRevealInFinder: { path in chatSession.revealFileInFinder(path) },
                onOpenLiveBrowser: { chatSession.openLiveBrowser() }
            )
            .equatable()
        }
    }
}

/// Изолированный наблюдатель автоскролла стриминга, предотвращающий пересчёт `ChatTimelineWidget` на каждом чанке.
struct ChatLiveAutoScrollObserverView: View {
    @Environment(ChatSessionStore.self) private var chatSession

    let proxy: ScrollViewProxy
    let isPinnedToBottom: Bool
    let scrollSpyStorage: ChatScrollSpyStorage

    private var streamingTotalCharCount: Int {
        chatSession.streamingResponses.reduce(0) { $0 + $1.text.count }
    }

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .onChange(of: chatSession.isTurnInFlight) { _, _ in
                scrollIfPinned(animated: false)
            }
            .onChange(of: chatSession.liveStreamingSteps.count) { _, _ in
                scrollIfPinned(animated: false)
            }
            .onChange(of: chatSession.liveTimelineEntries.count) { _, _ in
                scrollIfPinned(animated: false)
            }
            .onChange(of: chatSession.thinkingActors.count) { _, _ in
                scrollIfPinned(animated: false)
            }
            .onChange(of: chatSession.queuedPrompts.count) { _, _ in
                scrollIfPinned(animated: true)
            }
            .onChange(of: streamingTotalCharCount) { _, _ in
                guard isPinnedToBottom else { return }
                let now = Date()
                guard now.timeIntervalSince(scrollSpyStorage.lastStreamScrollAt)
                    >= ChatTimelineWidget.Tokens.streamScrollThrottleSeconds else {
                    return
                }
                scrollSpyStorage.lastStreamScrollAt = now
                scrollIfPinned(animated: false)
            }
    }

    private func scrollIfPinned(animated: Bool) {
        guard isPinnedToBottom else { return }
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

/// Изолированный хост нижнего плавающего оверлея и кнопки «Вниз», читающий только `activeInteractiveOverlay` и
/// `isPinnedToBottom`.
struct ChatTimelineOverlayHostView: View {
    @Environment(ChatSessionStore.self) private var chatSession

    let isPinnedToBottom: Bool
    let languageManager: LanguageManager
    let onScrollToBottom: () -> Void

    private var isTimelineEmpty: Bool {
        chatSession.messages.isEmpty
            && !chatSession.isTurnInFlight
            && chatSession.queuedPrompts.isEmpty
    }

    private var showsScrollToBottomButton: Bool {
        !isPinnedToBottom && !isTimelineEmpty
    }

    var body: some View {
        let overlayKind = chatSession.activeInteractiveOverlay
        VStack(spacing: DSSpacing.sm) {
            if showsScrollToBottomButton {
                Button(action: onScrollToBottom) {
                    DSButtonLabel(leadingSymbol: AppSymbols.downloadCircle)
                }
                .buttonStyle(.ds(.bare(
                    tone: .neutral,
                    size: .l,
                    behavior: DSButtonBehavior(
                        tooltip: AppStrings.Chat.scrollToBottomTooltip(manager: languageManager)
                    )
                )))
                .accessibilityIdentifier(AppAccessibilityIDs.Chat.scrollToBottomButton)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .padding(
                    .bottom,
                    overlayKind == nil ? DSChatMetrics.scrollToBottomBottomPadding : 0
                )
            }

            if let overlayKind {
                ChatInteractiveOverlayView(
                    kind: overlayKind,
                    languageManager: languageManager
                )
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(DSAnimation.panelSpring, value: showsScrollToBottomButton)
    }
}
