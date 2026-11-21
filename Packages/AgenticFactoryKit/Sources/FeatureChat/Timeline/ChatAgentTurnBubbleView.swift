// ABOUTME: FeatureChat/Timeline/ChatAgentTurnBubbleView.swift
// ROLE: Групповой бабл ответа агента на 100% ширины и полную высоту с бейджем, Markdown, кодом и итогами интерактивов.
// BOUNDARIES: Equatable-вьюха без бизнес-логики и прямых зависимостей от AppKit/Engine*.
// CONTEXT: Модуль FeatureChat (Timeline) пакета AgenticFactoryKit.

package import DesignSystem
package import Domain
package import SwiftUI

/// Бабл ответа агента с цветным бейджем роли, полным Markdown без обрезания и левой нижней строкой действий.
package struct ChatAgentTurnBubbleView: View, Equatable {
    @Environment(\.theme) private var theme
    @State private var isCompactSummaryExpanded = false

    package let message: ConversationMessage
    package let languageManager: LanguageManager
    package let onRateTurn: (UUID, AgentTurnTaskRating) -> Void

    package init(
        message: ConversationMessage,
        languageManager: LanguageManager,
        onRateTurn: @escaping (UUID, AgentTurnTaskRating) -> Void = { _, _ in }
    ) {
        self.message = message
        self.languageManager = languageManager
        self.onRateTurn = onRateTurn
    }

    package static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.message == rhs.message &&
            lhs.languageManager.resolvedLanguageCode == rhs.languageManager.resolvedLanguageCode
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            if let compaction = message.compactionSummary {
                compactionCard(compaction)
            } else {
                agentResponseCard
                leftActionFooter
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier(AppAccessibilityIDs.Chat.turn(message.id))
    }

    private var agentResponseCard: some View {
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            DSAgentBadge(
                actorTag: message.actorTag,
                roleTitle: message.actorRoleTitle,
                size: .regular
            )

            let blocks = ConversationContentParser.parseMarkdownBlocks(from: message.text)
            ForEach(blocks) { block in
                switch block {
                case let .textParagraph(_, text):
                    Text(markdownAttributed(text))
                        .font(DSTypography.body)
                        .foregroundStyle(theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)

                case let .codeBlock(blockID, language, code):
                    codeBlockCard(blockID: blockID, language: language, code: code)
                }
            }

            if let outcome = message.interactiveOutcome {
                interactiveOutcomeView(outcome)
            }
        }
        .padding(.horizontal, DSSpacing.md)
        .padding(.vertical, DSSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: DSRadius.lg, style: .continuous)
                .fill(theme.surfaceContent)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DSRadius.lg, style: .continuous)
                .strokeBorder(theme.borderSubtle, lineWidth: DSStroke.subtle)
        )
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
                    Text(markdownAttributed(compaction.summaryMarkdown))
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

            Text(DSRelativeTimeFormatter.relativeTime(from: message.timestamp, manager: languageManager))
                .font(DSTypography.microBadge)
                .foregroundStyle(theme.textMuted)

            Spacer(minLength: 0)
        }
    }

    private func markdownAttributed(_ rawText: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(
            interpretedSyntax: .inlineOnlyPreservingWhitespace
        )
        return (try? AttributedString(markdown: rawText, options: options)) ?? AttributedString(rawText)
    }
}
