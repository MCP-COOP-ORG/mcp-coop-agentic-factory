// ABOUTME: FeatureChat/Timeline/ChatTurnRowView.swift
// ROLE: Изолированная строка хода пользователя или оркестратора с блоками кода, чекпоинтом Undo и компакцией.
// BOUNDARIES: Equatable-вьюха без бизнес-логики; точечный internal import AppKit только для NSPasteboard.
// CONTEXT: spec/swift6-modular-architecture-sdd.md (Раздел 6, FeatureChat)

internal import AppKit
import DesignSystem
import Domain
import SwiftUI

private enum TurnRowSymbols {
    static let copy = "doc.on.doc"
}

struct ChatTurnRowView: View, Equatable {
    let message: ConversationMessage
    let isLastAgentMessage: Bool
    let isStickyReadOnlyActive: Bool
    let languageManager: LanguageManager
    let onPrepareUndo: (UUID) -> Void
    let onProceedPlan: () -> Void

    @Environment(\.theme) private var theme
    @State private var isPromptExpanded = false
    @State private var isCompactionExpanded = false
    @State private var copiedBlockID: Int?
    @State private var copiedMessage = false

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.message == rhs.message &&
        lhs.isLastAgentMessage == rhs.isLastAgentMessage &&
        lhs.isStickyReadOnlyActive == rhs.isStickyReadOnlyActive &&
        lhs.languageManager.resolvedLanguageCode == rhs.languageManager.resolvedLanguageCode
    }

    var body: some View {
        Group {
            switch message.role {
            case .user:
                userTurnCard
            case .agent:
                agentTurnContent
            }
        }
        .accessibilityIdentifier(AppAccessibilityIDs.Chat.turn(message.id))
    }

    private var userTurnCard: some View {
        DSSurfaceCard(padding: DSSpacing.md) {
            VStack(alignment: .leading, spacing: DSSpacing.sm) {
                HStack(alignment: .top, spacing: DSSpacing.sm) {
                    if let slug = message.invokedSlashCommandSlug, !slug.isEmpty {
                        DSBadge(
                            text: "/\(slug)",
                            tone: .violet,
                            isMonospaced: true
                        )
                    }

                    promptTextView
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if message.isLongUserPrompt {
                        DSIconButton(
                            systemImage: isPromptExpanded ? AppSymbols.chevronDown : AppSymbols.chevronRight,
                            tooltip: AppStrings.Chat.expandPromptTooltip(manager: languageManager),
                            variant: .ghost,
                            size: .compact
                        ) {
                            withAnimation(DSAnimation.micro) {
                                isPromptExpanded.toggle()
                            }
                        }
                    }

                    DSIconButton(
                        systemImage: AppSymbols.undo,
                        tooltip: AppStrings.Chat.undoTooltip(manager: languageManager),
                        variant: .ghost,
                        size: .compact,
                        accessibilityID: AppAccessibilityIDs.Chat.undoButton(message.id)
                    ) {
                        onPrepareUndo(message.id)
                    }
                }

                if !message.attachments.isEmpty || !message.mentions.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: DSSpacing.xs) {
                            ForEach(message.attachments) { attachment in
                                DSChip(
                                    text: attachment.fileName,
                                    systemImage: AppSymbols.document,
                                    tone: .neutral
                                )
                            }
                            ForEach(message.mentions) { mention in
                                DSChip(
                                    text: mention.displayTitle,
                                    codePrefix: AppStrings.atMentionBadgeLabel(mention.badge, manager: languageManager),
                                    tone: theme.tone(for: mention.badge)
                                )
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var promptTextView: some View {
        if message.isLongUserPrompt && !isPromptExpanded {
            Text(message.firstLinePreview)
                .font(DSTypography.bodyMedium)
                .foregroundStyle(theme.textPrimary)
                .lineLimit(2)
                .textSelection(.enabled)
        } else {
            Text(message.text)
                .font(DSTypography.bodyMedium)
                .foregroundStyle(theme.textPrimary)
                .textSelection(.enabled)
        }
    }

    private var agentTurnContent: some View {
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            if let compaction = message.compactionSummary {
                compactionDivider(compaction)
            }

            if !message.externalHookSteps.isEmpty || !message.executionSteps.isEmpty {
                ChatStepsAccordionView(
                    hookSteps: message.externalHookSteps,
                    executionSteps: message.executionSteps,
                    turnID: message.id,
                    languageManager: languageManager
                )
            }

            let blocks = ConversationContentParser.parseMarkdownBlocks(from: message.text)
            ForEach(blocks) { block in
                switch block {
                case .textParagraph(_, let text):
                    Text(text)
                        .font(DSTypography.body)
                        .foregroundStyle(theme.textPrimary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                case .codeBlock(let blockID, let language, let code):
                    codeBlockView(blockID: blockID, language: language, code: code)
                }
            }

            agentFooterRow
        }
        .padding(.vertical, DSSpacing.xs)
    }

    private func compactionDivider(_ summary: ContextCompactionSummaryMetadata) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            HStack(spacing: DSSpacing.sm) {
                DSDivider()
                Button {
                    withAnimation(DSAnimation.micro) {
                        isCompactionExpanded.toggle()
                    }
                } label: {
                    DSBadge(
                        text: AppStrings.Chat.compactDividerTitle(
                            beforeTokens: summary.estimatedTokensBefore,
                            afterTokens: summary.estimatedTokensAfter,
                            manager: languageManager
                        ),
                        systemImage: isCompactionExpanded ? AppSymbols.chevronDown : AppSymbols.chevronRight,
                        tone: .info
                    )
                }
                .buttonStyle(.plain)
                .pointingHandCursor()
                .optionalHelp(AppStrings.Chat.compactShowSummaryTooltip(manager: languageManager))
                DSDivider()
            }

            if isCompactionExpanded {
                Text(summary.summaryMarkdown)
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textSecondary)
                    .padding(DSSpacing.sm)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(theme.surfaceInput)
                    .clipShape(RoundedRectangle(cornerRadius: DSRadius.sm))
            }
        }
    }

    private func codeBlockView(blockID: Int, language: String?, code: String) -> some View {
        let isCopied = copiedBlockID == blockID
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(language?.trimmedNonEmpty ?? AppStrings.Chat.defaultCodeLanguage(manager: languageManager))
                    .font(DSTypography.monoCaption)
                    .foregroundStyle(theme.textMuted)
                Spacer()
                DSIconButton(
                    systemImage: isCopied ? AppSymbols.checkmark : TurnRowSymbols.copy,
                    tooltip: isCopied
                        ? AppStrings.Chat.copiedTooltip(manager: languageManager)
                        : AppStrings.Chat.copyCodeTooltip(manager: languageManager),
                    variant: .ghost,
                    size: .compact,
                    accessibilityID: AppAccessibilityIDs.Chat.copyCodeButton(turnID: message.id, blockID: blockID)
                ) {
                    copyToPasteboard(code)
                    copiedBlockID = blockID
                }
            }
            .padding(.horizontal, DSSpacing.sm)
            .padding(.vertical, DSSpacing.xxs)
            .background(theme.surfaceElevated)

            DSDivider()

            ScrollView(.horizontal, showsIndicators: true) {
                Text(code)
                    .font(DSTypography.monoBody)
                    .foregroundStyle(theme.textPrimary)
                    .textSelection(.enabled)
                    .padding(DSSpacing.sm)
            }
        }
        .background(theme.surfaceInput)
        .clipShape(RoundedRectangle(cornerRadius: DSRadius.md))
        .overlay(
            RoundedRectangle(cornerRadius: DSRadius.md)
                .stroke(theme.borderSubtle, lineWidth: DSStroke.subtle)
        )
    }

    private var agentFooterRow: some View {
        HStack(spacing: DSSpacing.sm) {
            if message.resolvedWorkedDurationMilliseconds > 0 {
                Text(AppStrings.Chat.workedFor(
                    formattedDuration(ms: message.resolvedWorkedDurationMilliseconds),
                    manager: languageManager
                ))
                .font(DSTypography.caption)
                .foregroundStyle(theme.textMuted)
            }

            DSIconButton(
                systemImage: copiedMessage ? AppSymbols.checkmark : TurnRowSymbols.copy,
                tooltip: copiedMessage
                    ? AppStrings.Chat.copiedTooltip(manager: languageManager)
                    : AppStrings.Chat.copyTooltip(manager: languageManager),
                variant: .ghost,
                size: .compact,
                accessibilityID: AppAccessibilityIDs.Chat.copyMessageButton(message.id)
            ) {
                copyToPasteboard(message.text)
                copiedMessage = true
            }

            Spacer()

            if message.hasActionablePlanArtifact && isLastAgentMessage && isStickyReadOnlyActive {
                DSButton(
                    title: AppStrings.Chat.planProceedButton(manager: languageManager),
                    leadingSymbol: AppSymbols.bolt,
                    variant: .primary,
                    size: .compact,
                    accessibilityID: AppAccessibilityIDs.Chat.planProceedButton(message.id),
                    action: onProceedPlan
                )
                .optionalHelp(AppStrings.Chat.planProceedTooltip(manager: languageManager))
            }
        }
    }

    private func copyToPasteboard(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    private func formattedDuration(ms: Int) -> String {
        if ms >= 1_000 {
            let seconds = Double(ms) / 1_000.0
            return String(format: "%.1fs", seconds)
        }
        return "\(ms)ms"
    }
}
