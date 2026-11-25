// ABOUTME: FeatureChat/Timeline/ChatConveyorCenterPillView.swift
// ROLE: Центрированные пилюли конвейерной ленты: Thinking с рассуждениями, карточки ошибок/остановки и управление паузой очереди.
// BOUNDARIES: Equatable-вьюхи поверх DesignSystem и Domain; не импортируют Engine* и PlatformServices.
// CONTEXT: Модуль FeatureChat (Timeline) пакета AgenticFactoryKit.

package import DesignSystem
package import Domain
package import SwiftUI
import PresentationState

/// Центрированная живая пилюля ожидания ответа LLM (`Thinking…`) с мини-аватаром, таймером и раскрытием рассуждений.
struct ChatThinkingCenterPillView: View, Equatable {
    @Environment(\.theme) private var theme
    @State private var isReasoningExpanded = false

    let thinking: ChatActorThinkingState
    let languageManager: LanguageManager

    init(thinking: ChatActorThinkingState, languageManager: LanguageManager) {
        self.thinking = thinking
        self.languageManager = languageManager
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.thinking == rhs.thinking &&
            lhs.languageManager.resolvedLanguageCode == rhs.languageManager.resolvedLanguageCode
    }

    var body: some View {
        let actorTone = theme.tone(for: thinking.actorTag)
        let pillTone: DSTone = thinking.isWarning ? .warning : actorTone
        let statusLabel = thinking.statusDetail?.trimmedNonEmpty
            ?? AppStrings.Chat.thinkingStatus(manager: languageManager)
        let hasReasoning = !thinking.reasoningText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        DSCenteredStatusPill(tone: pillTone) {
            Button {
                guard hasReasoning else { return }
                withAnimation(DSAnimation.micro) {
                    isReasoningExpanded.toggle()
                }
            } label: {
                HStack(spacing: DSSpacing.xs) {
                    DSActivityRing(isActive: true, tone: pillTone, size: DSActivityRing.SizeTokens.compact)
                    DSAgentAvatar(actorTag: thinking.actorTag, size: .micro, isActive: false)
                    Text(verbatim: statusLabel)
                        .font(DSTypography.captionMedium)
                        .foregroundStyle(thinking.isWarning ? theme.statusWarning : theme.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    DSBadge(
                        text: AppStrings.cognitiveNodeBadge(thinking.moduleSlot),
                        tone: actorTone,
                        isMonospaced: true
                    )
                    Spacer(minLength: DSSpacing.xs)
                    TimelineView(.periodic(
                        from: thinking.startedAt,
                        by: DSChatMetrics.liveTimerTickSeconds
                    )) { context in
                        let elapsedMs = max(
                            0,
                            Int(context.date.timeIntervalSince(thinking.startedAt) * DSChatMetrics
                                .millisecondsPerSecond)
                        )
                        Text(verbatim: DSRelativeTimeFormatter.duration(milliseconds: elapsedMs))
                            .font(DSTypography.monoMicro)
                            .foregroundStyle(theme.textMuted)
                    }
                    if hasReasoning {
                        Image(systemName: isReasoningExpanded ? AppSymbols.chevronDown : AppSymbols.chevronRight)
                            .font(.system(size: DSChatMetrics.microIconSize, weight: .medium))
                            .foregroundStyle(theme.textMuted)
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .optionalHelp(hasReasoning ? AppStrings.Chat.reasoningToggleTooltip(manager: languageManager) : "")
            .accessibilityIdentifier(AppAccessibilityIDs.Chat.thinkingReasoningToggle(thinking.actorTag.code))
        } detail: {
            if isReasoningExpanded, hasReasoning {
                DSCodeScrollSurface(text: thinking.reasoningText, maxHeight: DSChatMetrics.stepDetailMaxHeight)
            }
        }
        .accessibilityIdentifier(AppAccessibilityIDs.Chat.thinkingPill(thinking.actorTag.code))
    }
}

/// Контекст действий восстановления для центрированной карточки ошибки/остановки хода.
struct ChatErrorRecoveryActions {
    let onRetry: (() -> Void)?
    let onResumeQueue: (() -> Void)?
    let onClearQueue: (() -> Void)?

    init(
        onRetry: (() -> Void)? = nil,
        onResumeQueue: (() -> Void)? = nil,
        onClearQueue: (() -> Void)? = nil
    ) {
        self.onRetry = onRetry
        self.onResumeQueue = onResumeQueue
        self.onClearQueue = onClearQueue
    }
}

/// Центрированная системная карточка ошибки или остановки хода (`Stop`) с кнопками восстановления.
struct ChatErrorCenterCardView: View, Equatable {
    @Environment(\.theme) private var theme
    @State private var isDetailExpanded = false

    let messageID: UUID
    let errorInfo: ConversationTurnErrorInfo
    let showsQueueControls: Bool
    let languageManager: LanguageManager
    let actions: ChatErrorRecoveryActions

    init(
        messageID: UUID,
        errorInfo: ConversationTurnErrorInfo,
        showsQueueControls: Bool = false,
        languageManager: LanguageManager,
        actions: ChatErrorRecoveryActions = .init()
    ) {
        self.messageID = messageID
        self.errorInfo = errorInfo
        self.showsQueueControls = showsQueueControls
        self.languageManager = languageManager
        self.actions = actions
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.messageID == rhs.messageID &&
            lhs.errorInfo == rhs.errorInfo &&
            lhs.showsQueueControls == rhs.showsQueueControls &&
            lhs.languageManager.resolvedLanguageCode == rhs.languageManager.resolvedLanguageCode
    }

    var body: some View {
        let tone: DSTone = errorInfo.isCancellation ? .warning : .danger
        let title = errorInfo.isCancellation
            ? AppStrings.Chat.stoppedByUserTitle(manager: languageManager)
            : errorInfo.title
        let hasDetail = errorInfo.detail?.trimmedNonEmpty != nil

        DSCenteredStatusPill(tone: tone) {
            HStack(spacing: DSSpacing.xs) {
                Image(systemName: errorInfo.isCancellation ? AppSymbols.statusWarning : AppSymbols.statusError)
                    .font(.system(size: DSChatMetrics.microIconSize, weight: .semibold))
                    .foregroundStyle(theme.toneColor(for: tone))
                DSAgentAvatar(actorTag: errorInfo.actorTag, size: .micro, isActive: false)
                Text(verbatim: title)
                    .font(DSTypography.captionMedium)
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(2)
                Spacer(minLength: DSSpacing.xs)
                if hasDetail {
                    Button {
                        withAnimation(DSAnimation.micro) {
                            isDetailExpanded.toggle()
                        }
                    } label: {
                        DSButtonLabel(
                            isDetailExpanded
                                ? AppStrings.Chat.errorDetailsHide(manager: languageManager)
                                : AppStrings.Chat.errorDetailsShow(manager: languageManager)
                        )
                    }
                    .buttonStyle(.ds(.bare(tone: .neutral, size: .s)))
                    .accessibilityIdentifier(AppAccessibilityIDs.Chat.errorDetailsToggle(messageID))
                }
            }
        } detail: {
            if isDetailExpanded, let detail = errorInfo.detail?.trimmedNonEmpty {
                DSCodeScrollSurface(text: detail, maxHeight: DSChatMetrics.stepDetailMaxHeight)
            }

            if errorInfo.sourceUserMessageID != nil || showsQueueControls {
                actionButtonsRow
            }
        }
        .accessibilityIdentifier(AppAccessibilityIDs.Chat.errorCard(messageID))
    }

    private var actionButtonsRow: some View {
        HStack(spacing: DSSpacing.sm) {
            if errorInfo.sourceUserMessageID != nil, let onRetry = actions.onRetry {
                Button(action: onRetry) {
                    DSButtonLabel(
                        AppStrings.Chat.retryTurnAction(manager: languageManager),
                        leadingSymbol: AppSymbols.refresh
                    )
                }
                .buttonStyle(.ds(.bare(tone: .accent, size: .s)))
                .accessibilityIdentifier(AppAccessibilityIDs.Chat.errorRetryButton(messageID))
            }

            if showsQueueControls {
                if let onResumeQueue = actions.onResumeQueue {
                    Button(action: onResumeQueue) {
                        DSButtonLabel(
                            AppStrings.Chat.resumeQueueAction(manager: languageManager),
                            leadingSymbol: AppSymbols.playFill
                        )
                    }
                    .buttonStyle(.ds(.bare(tone: .success, size: .s)))
                    .accessibilityIdentifier(AppAccessibilityIDs.Chat.resumeQueueButton)
                }

                if let onClearQueue = actions.onClearQueue {
                    Button(action: onClearQueue) {
                        DSButtonLabel(
                            AppStrings.Chat.clearQueueAction(manager: languageManager),
                            leadingSymbol: AppSymbols.trash
                        )
                    }
                    .buttonStyle(.ds(.bare(tone: .danger, size: .s)))
                    .accessibilityIdentifier(AppAccessibilityIDs.Chat.clearQueueButton)
                }
            }
            Spacer(minLength: 0)
        }
    }
}

/// Центрированная пилюля паузы FIFO-очереди промптов с кнопками возобновления и очистки.
struct ChatQueuePausedCenterPillView: View, Equatable {
    @Environment(\.theme) private var theme

    let queuedCount: Int
    let languageManager: LanguageManager
    let onResumeQueue: () -> Void
    let onClearQueue: () -> Void

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.queuedCount == rhs.queuedCount &&
            lhs.languageManager.resolvedLanguageCode == rhs.languageManager.resolvedLanguageCode
    }

    var body: some View {
        DSCenteredStatusPill(tone: .warning) {
            HStack(spacing: DSSpacing.sm) {
                Image(systemName: AppSymbols.pause)
                    .font(.system(size: DSChatMetrics.microIconSize, weight: .semibold))
                    .foregroundStyle(theme.statusWarning)
                Text(AppStrings.Chat.queuePausedTitle(manager: languageManager))
                    .font(DSTypography.captionMedium)
                    .foregroundStyle(theme.textPrimary)
                DSBadge(
                    text: AppStrings.Chat.queuePausedCount(queuedCount, manager: languageManager),
                    tone: .warning
                )
                Spacer(minLength: DSSpacing.xs)
                Button(action: onResumeQueue) {
                    DSButtonLabel(
                        AppStrings.Chat.resumeQueueAction(manager: languageManager),
                        leadingSymbol: AppSymbols.playFill
                    )
                }
                .buttonStyle(.ds(.bare(tone: .success, size: .s)))
                .accessibilityIdentifier(AppAccessibilityIDs.Chat.resumeQueueButton)

                Button(action: onClearQueue) {
                    DSButtonLabel(
                        AppStrings.Chat.clearQueueAction(manager: languageManager),
                        leadingSymbol: AppSymbols.trash
                    )
                }
                .buttonStyle(.ds(.bare(tone: .danger, size: .s)))
                .accessibilityIdentifier(AppAccessibilityIDs.Chat.clearQueueButton)
            }
        }
        .accessibilityIdentifier(AppAccessibilityIDs.Chat.queuePausedBanner)
    }
}

/// Живая нижняя секция конвейера: пилюли размышлений, текущие шаги инструментов и резервный индикатор работы.
struct ChatLiveConveyorSectionView: View {
    @Environment(ChatSessionStore.self) private var chatSession
    @Environment(\.theme) private var theme

    let streamingOperationsID: UUID
    let languageManager: LanguageManager

    private var filteredLiveActorActivities: [ChatLiveActorActivity] {
        let representedCodes = Set(chatSession.thinkingActors.map(\.actorTag.code))
            .union(chatSession.liveStreamingSteps.filter { $0.status == .running }.map(\.actorTag.code))
        return chatSession.liveActorActivities.filter { !representedCodes.contains($0.actorCode) }
    }

    var body: some View {
        let extraActivities = filteredLiveActorActivities
        VStack(alignment: .center, spacing: DSSpacing.xs) {
            ForEach(chatSession.thinkingActors) { thinking in
                ChatThinkingCenterPillView(
                    thinking: thinking,
                    languageManager: languageManager
                )
                .equatable()
            }

            if !chatSession.liveStreamingSteps.isEmpty {
                ChatOperationsStripView(
                    messageID: chatSession.activeManifest?.sessionID ?? streamingOperationsID,
                    steps: chatSession.liveStreamingSteps,
                    totalDurationMilliseconds: 0,
                    isStreaming: true,
                    isGroupExpanded: true,
                    expandedStepIDs: chatSession.expandedStepIDs,
                    languageManager: languageManager,
                    onToggleGroup: {},
                    onToggleStep: { stepID in chatSession.toggleStepDetailExpansion(for: stepID) },
                    onRevealInFinder: { path in chatSession.revealFileInFinder(path) },
                    onOpenLiveBrowser: { chatSession.openLiveBrowser() }
                )
                .equatable()
            }

            if chatSession.thinkingActors.isEmpty,
               chatSession.liveStreamingSteps.isEmpty,
               chatSession.streamingResponses.isEmpty,
               extraActivities.isEmpty {
                fallbackWorkingCenterPill
            }

            ForEach(extraActivities) { activity in
                liveActivityCenterPill(activity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .padding(.vertical, DSSpacing.xs)
    }

    private func liveActivityCenterPill(_ activity: ChatLiveActorActivity) -> some View {
        let actorTag = AgentActorTag.parse(code: activity.actorCode) ?? .mainAgent
        let tone: DSTone = activity.isWarning ? .warning : theme.tone(for: actorTag)
        return DSCenteredStatusPill(tone: tone) {
            HStack(spacing: DSSpacing.xs) {
                DSActivityRing(isActive: true, tone: tone, size: DSActivityRing.SizeTokens.compact)
                DSAgentAvatar(actorTag: actorTag, size: .micro, isActive: false)
                Text(verbatim: activity.statusText)
                    .font(DSTypography.caption)
                    .foregroundStyle(activity.isWarning ? theme.statusWarning : theme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 0)
            }
        }
    }

    private var fallbackWorkingCenterPill: some View {
        DSCenteredStatusPill(tone: .accent) {
            HStack(spacing: DSSpacing.xs) {
                DSActivityRing(isActive: true, tone: .accent, size: DSActivityRing.SizeTokens.compact)
                DSAgentAvatar(actorTag: chatSession.selectedActorTag, size: .micro, isActive: false)
                Text(chatSession.activeLiveStepTitle ?? AppStrings.Chat.workingStatus(manager: languageManager))
                    .font(DSTypography.captionMedium)
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
                Spacer(minLength: DSSpacing.xs)
                if let startedAt = chatSession.turnStartedAt {
                    TimelineView(.periodic(from: startedAt, by: DSChatMetrics.liveTimerTickSeconds)) { timeline in
                        let elapsedMs = max(
                            0,
                            Int(timeline.date.timeIntervalSince(startedAt) * DSChatMetrics.millisecondsPerSecond)
                        )
                        Text(verbatim: DSRelativeTimeFormatter.duration(milliseconds: elapsedMs))
                            .font(DSTypography.monoMicro)
                            .foregroundStyle(theme.textMuted)
                    }
                }
            }
        }
    }
}

/// Нижняя секция очереди отложенных промптов и баннера её паузы.
struct ChatQueuedPromptsSectionView: View {
    @Environment(ChatSessionStore.self) private var chatSession

    let containerWidth: CGFloat
    let languageManager: LanguageManager

    var body: some View {
        VStack(alignment: .trailing, spacing: DSSpacing.sm) {
            if chatSession.isQueuePaused {
                ChatQueuePausedCenterPillView(
                    queuedCount: chatSession.queuedPrompts.count,
                    languageManager: languageManager,
                    onResumeQueue: { Task { await chatSession.resumePausedQueue() } },
                    onClearQueue: { chatSession.clearPausedQueue() }
                )
                .equatable()
            }

            ForEach(chatSession.queuedPrompts) { item in
                ChatQueuedPromptBubbleView(
                    item: item,
                    containerWidth: containerWidth,
                    languageManager: languageManager,
                    actions: ChatQueuedPromptActions(
                        onEdit: { chatSession.editQueuedPrompt(id: item.id) },
                        onRemove: { chatSession.removeQueuedPrompt(id: item.id) },
                        onRunNow: { Task { await chatSession.interruptAndRunQueuedPrompt(id: item.id) } }
                    )
                )
                .equatable()
                .id(item.id)
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}
