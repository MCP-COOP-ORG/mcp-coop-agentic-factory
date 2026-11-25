// ABOUTME: FeatureChat/Timeline/ChatAgentTurnBubbleView.swift
// ROLE: Telegram-бабл ответа агента слева с круглым аватаром, группировкой, адаптивной шириной, Markdown и оценкой.
// BOUNDARIES: Equatable-вьюха без бизнес-логики и прямых зависимостей от AppKit/Engine*.
// CONTEXT: Модуль FeatureChat (Timeline) пакета AgenticFactoryKit.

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
    private nonisolated enum StreamingTokens {
        static let tickMilliseconds: Int = 18
        static let minStepChars: Int = 2
        static let lagDivisor: Int = 5
        static let maxStepChars: Int = 28
    }

    private nonisolated struct StreamingRevealKey: Equatable {
        let isStreaming: Bool
        let targetCount: Int
    }

    @Environment(\.theme) private var theme
    @State private var isCompactSummaryExpanded = false
    @State private var revealedCharCount: Int = 0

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
        return available * DSChatMetrics.agentBubbleMaxWidthRatio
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
                actorTag: message.actorTag,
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
                streamingTextBody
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
        .padding(.horizontal, DSSpacing.md)
        .padding(.vertical, DSSpacing.sm)
        .background(bubbleShape.fill(theme.surfaceContent))
        .overlay(bubbleShape.strokeBorder(theme.borderSubtle, lineWidth: DSStroke.subtle))
        .task(id: StreamingRevealKey(isStreaming: message.isStreaming, targetCount: message.text.count)) {
            await driveStreamingRevealLoop()
        }
    }

    private var streamingTextBody: some View {
        let visibleCount = min(revealedCharCount, message.text.count)
        let displayedText = String(message.text.prefix(visibleCount))
        return HStack(alignment: .bottom, spacing: DSSpacing.xxs) {
            Text(verbatim: displayedText)
                .font(DSTypography.body)
                .foregroundStyle(theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.leading)
                .textSelection(.enabled)

            RoundedRectangle(cornerRadius: DSChatMetrics.streamingCursorCornerRadius, style: .continuous)
                .fill(theme.accentPrimary.opacity(DSChatMetrics.streamingCursorOpacity))
                .frame(width: DSChatMetrics.streamingCursorWidth, height: DSChatMetrics.streamingCursorHeight)
        }
    }

    private var completedMarkdownBody: some View {
        let blocks = ChatMarkdownBlockCache.shared.blocks(for: message.text)
        return ForEach(blocks) { block in
            switch block {
            case let .textParagraph(_, text):
                Text(ChatMarkdownBlockCache.shared.attributed(for: text))
                    .font(DSTypography.body)
                    .foregroundStyle(theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
                    .textSelection(.enabled)

            case let .codeBlock(blockID, language, code):
                codeBlockCard(blockID: blockID, language: language, code: code)
            }
        }
    }

    private func driveStreamingRevealLoop() async {
        let targetCount = message.text.count
        guard message.isStreaming else {
            revealedCharCount = targetCount
            return
        }
        if revealedCharCount > targetCount {
            revealedCharCount = targetCount
            return
        }
        while !Task.isCancelled, message.isStreaming, revealedCharCount < targetCount {
            advanceRevealStep(targetCount: targetCount)
            if revealedCharCount < targetCount {
                try? await Task.sleep(for: .milliseconds(StreamingTokens.tickMilliseconds))
            }
        }
    }

    private func advanceRevealStep(targetCount: Int) {
        let lag = targetCount - revealedCharCount
        let step = min(
            StreamingTokens.maxStepChars,
            max(StreamingTokens.minStepChars, lag / StreamingTokens.lagDivisor)
        )
        revealedCharCount = min(targetCount, revealedCharCount + step)
    }

    private func codeBlockCard(blockID: Int, language: String?, code: String) -> some View {
        VStack(alignment: .leading, spacing: .zero) {
            HStack(spacing: DSSpacing.xs) {
                Text(verbatim: language?.trimmedNonEmpty ?? AppStrings.Chat
                    .defaultCodeLanguage(manager: languageManager))
                    .font(DSTypography.monoMicro)
                    .foregroundStyle(theme.textMuted)
                Spacer(minLength: 0)
                DSCopyIconButton(
                    tooltip: AppStrings.Chat.copyCodeTooltip(manager: languageManager),
                    copiedTooltip: AppStrings.Chat.copiedTooltip(manager: languageManager),
                    accessibilityID: AppAccessibilityIDs.Chat.copyCodeButton(turnID: message.id, blockID: blockID)
                ) {
                    ChatPasteboard.copy(code)
                }
            }
            .padding(.horizontal, DSSpacing.sm)
            .padding(.vertical, DSSpacing.xxs)
            .background(theme.surfaceElevated)

            DSDivider()

            ScrollView([.horizontal, .vertical]) {
                Text(verbatim: code)
                    .font(DSTypography.monoCaption)
                    .foregroundStyle(theme.textPrimary)
                    .fixedSize(horizontal: true, vertical: true)
                    .textSelection(.enabled)
                    .padding(DSSpacing.sm)
            }
            .frame(maxHeight: DSChatMetrics.codeCardMaxHeight)
            .background(theme.surfaceInput)
        }
        .clipShape(.rect(cornerRadius: DSRadius.md))
        .overlay(
            RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                .strokeBorder(theme.borderSubtle, lineWidth: DSStroke.subtle)
        )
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
                    Text(ChatMarkdownBlockCache.shared.attributed(for: compaction.summaryMarkdown))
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
                rating: message.taskRating,
                positiveTooltip: AppStrings.Chat.rateTurnPositiveTooltip(manager: languageManager),
                negativeTooltip: AppStrings.Chat.rateTurnNegativeTooltip(manager: languageManager),
                positiveAccessibilityID: AppAccessibilityIDs.Chat.rateTurnPositiveButton(message.id),
                negativeAccessibilityID: AppAccessibilityIDs.Chat.rateTurnNegativeButton(message.id)
            ) { rating in
                onRateTurn(message.id, rating)
            }
        }
    }
}

/// Ограниченный по объёму `@MainActor`-кэш разобранных Markdown-блоков и `AttributedString` для бабблов чата.
private final class ChatMarkdownBlockCache {
    private nonisolated enum Limits {
        static let maxEntries = 256
    }

    static let shared = ChatMarkdownBlockCache()

    private var blocksByText: [String: [ConversationMarkdownBlock]] = [:]
    private var attributedByText: [String: AttributedString] = [:]

    func blocks(for text: String) -> [ConversationMarkdownBlock] {
        if let cached = blocksByText[text] {
            return cached
        }
        if blocksByText.count >= Limits.maxEntries {
            blocksByText.removeAll(keepingCapacity: true)
        }
        let parsed = ConversationContentParser.parseMarkdownBlocks(from: text)
        blocksByText[text] = parsed
        return parsed
    }

    func attributed(for rawText: String) -> AttributedString {
        if let cached = attributedByText[rawText] {
            return cached
        }
        if attributedByText.count >= Limits.maxEntries {
            attributedByText.removeAll(keepingCapacity: true)
        }
        let options = AttributedString.MarkdownParsingOptions(
            interpretedSyntax: .inlineOnlyPreservingWhitespace
        )
        let parsed = (try? AttributedString(markdown: rawText, options: options)) ?? AttributedString(rawText)
        attributedByText[rawText] = parsed
        return parsed
    }
}
