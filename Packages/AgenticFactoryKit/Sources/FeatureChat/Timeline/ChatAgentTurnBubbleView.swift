// ABOUTME: FeatureChat/Timeline/ChatAgentTurnBubbleView.swift
// ROLE: Telegram-бабл ответа агента слева с круглым аватаром, группировкой, адаптивной шириной, Markdown и оценкой.
// BOUNDARIES: Equatable-вьюха без бизнес-логики и прямых зависимостей от AppKit/Engine*.
// CONTEXT: Рендерится внутри ChatTimelineWidget и ChatHistoryMessagesSectionView для отображения и взаимодействия с ходом ответа агента.

package import DesignSystem
package import Domain
package import SwiftUI

/// Позиция баббла агента в визуальной группе подряд идущих сообщений одного актора.
package nonisolated enum AgentBubbleGroupPosition: Equatable, Sendable {
    case standalone
    case first
    case middle
    case last

    var showsHeader: Bool {
        self == .standalone || self == .first
    }

    var showsAvatar: Bool {
        self == .standalone || self == .last
    }

    var showsFooter: Bool {
        self == .standalone || self == .last
    }

    var topLeadingRadius: CGFloat {
        (self == .middle || self == .last)
            ? DSChatMetrics.groupedBubbleInnerCornerRadius
            : DSChatMetrics.telegramBubbleCornerRadius
    }

    var bottomLeadingRadius: CGFloat {
        (self == .first || self == .middle)
            ? DSChatMetrics.groupedBubbleInnerCornerRadius
            : DSChatMetrics.telegramBubbleCornerRadius
    }
}

/// Параметры раскладки и группировки для `ChatAgentTurnBubbleView`.
package nonisolated struct ChatAgentBubbleLayoutContext: Equatable, Sendable {
    package var containerWidth: CGFloat
    package var groupPosition: AgentBubbleGroupPosition
    package var isActorActive: Bool

    package init(
        containerWidth: CGFloat = 0,
        groupPosition: AgentBubbleGroupPosition = .standalone,
        isActorActive: Bool = false
    ) {
        self.containerWidth = containerWidth
        self.groupPosition = groupPosition
        self.isActorActive = isActorActive
    }
}

/// Бабл ответа агента в стиле Telegram слева с круглым аватаром, адаптивной шириной и футером оценки.
package struct ChatAgentTurnBubbleView: View, Equatable {
    @Environment(\.theme) private var theme
    @State private var isCompactSummaryExpanded = false

    package let message: ConversationMessage
    package let languageManager: LanguageManager
    package let layout: ChatAgentBubbleLayoutContext
    package let onRateTurn: (UUID, AgentTurnTaskRating) -> Void

    package init(
        message: ConversationMessage,
        languageManager: LanguageManager,
        layout: ChatAgentBubbleLayoutContext = .init(),
        onRateTurn: @escaping (UUID, AgentTurnTaskRating) -> Void = { _, _ in }
    ) {
        self.message = message
        self.languageManager = languageManager
        self.layout = layout
        self.onRateTurn = onRateTurn
    }

    package static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.message == rhs.message &&
            lhs.layout == rhs.layout &&
            lhs.languageManager.resolvedLanguageCode == rhs.languageManager.resolvedLanguageCode
    }

    private var targetMaxBubbleWidth: CGFloat? {
        guard layout.containerWidth > 0 else { return nil }
        let available = max(0, layout.containerWidth - DSChatMetrics.avatarSizeRegular - DSSpacing.sm)
        return min(available * DSChatMetrics.agentBubbleMaxWidthRatio, DSChatMetrics.agentBubbleMaxReadableWidth)
    }

    private var bubbleShape: UnevenRoundedRectangle {
        let outer = DSChatMetrics.telegramBubbleCornerRadius
        return UnevenRoundedRectangle(
            topLeadingRadius: layout.groupPosition.topLeadingRadius,
            bottomLeadingRadius: layout.groupPosition.bottomLeadingRadius,
            bottomTrailingRadius: outer,
            topTrailingRadius: outer,
            style: .continuous
        )
    }

    package var body: some View {
        Group {
            if let compaction = message.compactionSummary {
                compactionCard(compaction)
            } else {
                HStack(alignment: .bottom, spacing: DSSpacing.sm) {
                    avatarColumn
                    bubbleColumn
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier(AppAccessibilityIDs.Chat.turn(message.id))
    }

    @ViewBuilder
    private var avatarColumn: some View {
        if layout.groupPosition.showsAvatar {
            DSAgentAvatar(
                label: theme.actorAvatarLabel(for: message.actorTag),
                tone: theme.tone(for: message.actorTag),
                size: .regular,
                isActive: layout.isActorActive
            )
            .padding(.bottom, layout.groupPosition.showsFooter ? DSControlMetrics.compactHeight : 0)
        } else {
            Color.clear
                .frame(width: DSChatMetrics.avatarSizeRegular, height: 1)
        }
    }

    private var bubbleColumn: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            agentResponseCard
                .frame(maxWidth: targetMaxBubbleWidth, alignment: .leading)

            if layout.groupPosition.showsFooter, !message.isStreaming {
                leftActionFooter
            }
        }
    }

    private var agentResponseCard: some View {
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            if layout.groupPosition.showsHeader {
                let roleTitle = message.actorRoleTitle?.trimmedNonEmpty ?? message.actorTag.defaultRoleTitle
                let roleTone = theme.tone(for: message.actorTag)
                Text(verbatim: roleTitle)
                    .font(DSTypography.captionMedium)
                    .foregroundStyle(theme.toneColor(for: roleTone))
                    .lineLimit(1)
            }

            if message.isStreaming {
                StreamingBubbleTextView(
                    text: message.text,
                    isStreaming: message.isStreaming
                )
            } else {
                completedMarkdownBody
            }

            if let outcome = message.interactiveOutcome {
                interactiveOutcomeView(outcome)
            }

            if !message.isStreaming {
                HStack(spacing: DSSpacing.xs) {
                    Spacer(minLength: 0)
                    Text(DSRelativeTimeFormatter.relativeTime(from: message.timestamp, manager: languageManager))
                        .font(DSTypography.microBadge)
                        .foregroundStyle(theme.textMuted)
                }
            }
        }
        .padding(.horizontal, DSChatMetrics.bubblePaddingHorizontal)
        .padding(.vertical, DSChatMetrics.bubblePaddingVertical)
        .dsChatBubbleElevation(in: bubbleShape, fill: theme.surfaceContent)
    }

    private var completedMarkdownBody: some View {
        DSMarkdownBlocksView(
            turnID: message.id,
            rawText: message.text,
            languageManager: languageManager
        ) { code in
            ChatPasteboard.copy(code)
        }
        .equatable()
    }

    @ViewBuilder
    private func interactiveOutcomeView(_ outcome: ConversationInteractiveOutcome) -> some View {
        switch outcome {
        case let .grillSummary(rows):
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                Text(AppStrings.Chat.outcomeGrillTitle(manager: languageManager))
                    .font(DSTypography.captionMedium)
                    .foregroundStyle(theme.textSecondary)

                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    HStack(alignment: .top, spacing: DSSpacing.sm) {
                        Text(verbatim: row.question)
                            .font(DSTypography.caption)
                            .foregroundStyle(theme.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(verbatim: row.selectedAnswer)
                            .font(DSTypography.captionMedium)
                            .foregroundStyle(theme.accentPrimary)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    .padding(.vertical, DSSpacing.xxs)
                }
            }
            .padding(DSSpacing.sm)
            .background(
                RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                    .fill(theme.surfaceElevated)
            )
            .overlay(
                RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                    .strokeBorder(theme.borderSubtle, lineWidth: DSStroke.subtle)
            )

        case let .learnDecision(kind, slug, accepted):
            let kindLabel = kind.rawValue
            let text = accepted
                ? AppStrings.Chat.outcomeLearnSaved(kind: kindLabel, slug: slug, manager: languageManager)
                : AppStrings.Chat.outcomeLearnDismissed(kind: kindLabel, slug: slug, manager: languageManager)
            DSBadge(text: text, tone: accepted ? .success : .neutral)

        case .planConfirmed:
            DSBadge(
                text: AppStrings.Chat.outcomePlanConfirmed(manager: languageManager),
                tone: .success
            )
        }
    }

    private func compactionCard(_ compaction: ContextCompactionSummaryMetadata) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            Button {
                withAnimation(DSAnimation.micro) {
                    isCompactSummaryExpanded.toggle()
                }
            } label: {
                HStack(spacing: DSSpacing.xs) {
                    DSDivider()
                    DSBadge(
                        text: AppStrings.Chat.compactDividerTitle(
                            beforeTokens: compaction.estimatedTokensBefore,
                            afterTokens: compaction.estimatedTokensAfter,
                            manager: languageManager
                        ),
                        tone: .info
                    )
                    Image(systemName: isCompactSummaryExpanded ? AppSymbols.chevronDown : AppSymbols.chevronRight)
                        .font(.system(size: DSChatMetrics.microIconSize, weight: .medium))
                        .foregroundStyle(theme.textMuted)
                    DSDivider()
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .pointingHandCursor()
            .optionalHelp(AppStrings.Chat.compactShowSummaryTooltip(manager: languageManager))

            if isCompactSummaryExpanded {
                ScrollView(.vertical) {
                    Text(DSMarkdownBlockCache.shared.attributed(for: compaction.summaryMarkdown))
                        .font(DSTypography.caption)
                        .foregroundStyle(theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                        .padding(DSSpacing.sm)
                }
                .frame(maxHeight: DSChatMetrics.compactSummaryMaxHeight)
                .background(
                    RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                        .fill(theme.surfaceElevated)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                        .strokeBorder(theme.borderSubtle, lineWidth: DSStroke.subtle)
                )
            }
        }
    }

    private var leftActionFooter: some View {
        HStack(spacing: DSSpacing.xs) {
            DSCopyIconButton(
                tooltip: AppStrings.Chat.copyTooltip(manager: languageManager),
                copiedTooltip: AppStrings.Chat.copiedTooltip(manager: languageManager),
                accessibilityID: AppAccessibilityIDs.Chat.copyMessageButton(message.id)
            ) {
                ChatPasteboard.copy(message.text)
            }

            DSAgentTaskRatingBar(
                rating: message.taskRating.map { $0 == .positive ? .positive : .negative },
                positiveTooltip: AppStrings.Chat.rateTurnPositiveTooltip(manager: languageManager),
                negativeTooltip: AppStrings.Chat.rateTurnNegativeTooltip(manager: languageManager),
                positiveAccessibilityID: AppAccessibilityIDs.Chat.rateTurnPositiveButton(message.id),
                negativeAccessibilityID: AppAccessibilityIDs.Chat.rateTurnNegativeButton(message.id)
            ) { rating in
                onRateTurn(message.id, rating == .positive ? .positive : .negative)
            }
        }
    }
}

/// Изолированная вьюха потокового typewriter-текста с инкрементальным продвижением `String.Index` (18ms)
/// и стабильным `.task(id: isStreaming)` без перезапуска на каждом SSE-чанке.
private struct StreamingBubbleTextView: View {
    @Environment(\.theme) private var theme
    @State private var revealDriver = StreamingRevealDriver()

    let text: String
    let isStreaming: Bool

    var body: some View {
        HStack(alignment: .bottom, spacing: DSSpacing.xxs) {
            Text(verbatim: revealDriver.displayedText)
                .font(DSTypography.body)
                .foregroundStyle(theme.textPrimary)
                .lineSpacing(DSChatMetrics.bodyLineSpacing)
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.leading)
                .textSelection(.enabled)

            RoundedRectangle(cornerRadius: DSChatMetrics.streamingCursorCornerRadius, style: .continuous)
                .fill(theme.accentPrimary.opacity(DSChatMetrics.streamingCursorOpacity))
                .frame(width: DSChatMetrics.streamingCursorWidth, height: DSChatMetrics.streamingCursorHeight)
        }
        .onChange(of: text, initial: true) { _, newText in
            revealDriver.syncTarget(newText, isStreaming: isStreaming)
        }
        .task(id: isStreaming) {
            await revealDriver.runLoop(isStreaming: isStreaming)
        }
        .onDisappear {
            revealDriver.cancelWaiter()
        }
    }
}

@MainActor
@Observable
private final class StreamingRevealDriver {
    private enum Tokens {
        static let tickMilliseconds: Int = 18
        static let minStepChars: Int = 2
        static let lagDivisor: Int = 5
        static let maxStepChars: Int = 28
    }

    private(set) var displayedText: String = ""

    @ObservationIgnored private var targetText: String = ""
    @ObservationIgnored private var targetCount: Int = 0
    @ObservationIgnored private var revealedCount: Int = 0
    @ObservationIgnored private var cachedIndex: String.Index = "".startIndex
    @ObservationIgnored private var pendingWaiter: CheckedContinuation<Void, Never>?

    func syncTarget(_ newText: String, isStreaming: Bool) {
        let newCount = newText.count
        targetText = newText
        targetCount = newCount

        if !isStreaming {
            revealedCount = newCount
            cachedIndex = newText.endIndex
            displayedText = newText
            resumeWaiter()
            return
        }

        if newCount < revealedCount {
            revealedCount = newCount
            cachedIndex = newText.endIndex
            displayedText = newText
        } else {
            cachedIndex = newText.index(
                newText.startIndex,
                offsetBy: revealedCount,
                limitedBy: newText.endIndex
            ) ?? newText.endIndex
        }
        resumeWaiter()
    }

    func runLoop(isStreaming: Bool) async {
        guard isStreaming else {
            displayedText = targetText
            return
        }
        while !Task.isCancelled {
            if revealedCount < targetCount {
                advanceIncrementalStep()
                if revealedCount < targetCount {
                    try? await Task.sleep(for: .milliseconds(Tokens.tickMilliseconds))
                }
            } else {
                await waitForTargetUpdate()
            }
        }
        cancelWaiter()
    }

    func cancelWaiter() {
        resumeWaiter()
    }

    private func advanceIncrementalStep() {
        let lag = targetCount - revealedCount
        let step = min(
            Tokens.maxStepChars,
            max(Tokens.minStepChars, lag / Tokens.lagDivisor)
        )
        let nextIndex = targetText.index(
            cachedIndex,
            offsetBy: step,
            limitedBy: targetText.endIndex
        ) ?? targetText.endIndex
        let actualStep = min(lag, step)
        cachedIndex = nextIndex
        revealedCount = min(targetCount, revealedCount + actualStep)
        displayedText = String(targetText[..<cachedIndex])
    }

    private func waitForTargetUpdate() async {
        if Task.isCancelled || revealedCount < targetCount {
            return
        }
        await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                if Task.isCancelled || revealedCount < targetCount {
                    continuation.resume()
                    return
                }
                pendingWaiter = continuation
            }
        } onCancel: { [weak self] in
            Task { @MainActor [weak self] in
                self?.resumeWaiter()
            }
        }
    }

    private func resumeWaiter() {
        let waiter = pendingWaiter
        pendingWaiter = nil
        waiter?.resume()
    }
}
