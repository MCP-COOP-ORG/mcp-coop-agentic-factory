// ABOUTME: FeatureChat/Timeline/ChatUserTurnBubbleView.swift
// ROLE: Адаптивный бабл пользовательского промпта (50%<->80%, затухание 4 строк, @-подсветка, чипы, zero-jump ховер и поповер отката).
// BOUNDARIES: Equatable-вьюха без бизнес-логики и прямых зависимостей от AppKit/Engine*.
// CONTEXT: Модуль FeatureChat (Timeline) пакета AgenticFactoryKit.

package import DesignSystem
package import Domain
package import SwiftUI

/// Бабл сообщения пользователя с адаптивной шириной, сворачиванием, контекстным меню чипов и поповером отката.
package struct ChatUserTurnBubbleView: View, Equatable {
    @Environment(\.theme) private var theme
    @State private var isExpanded = false
    @State private var isHovered = false
    @State private var revertFileChanges = false

    package let message: ConversationMessage
    package let hasFileChangesFromTurnOnward: Bool
    package let containerWidth: CGFloat
    package let languageManager: LanguageManager
    package let onRevealInFinder: (String) -> Void
    package let onConfirmUndo: (UUID, Bool) -> Void

    package init(
        message: ConversationMessage,
        hasFileChangesFromTurnOnward: Bool,
        containerWidth: CGFloat,
        languageManager: LanguageManager,
        onRevealInFinder: @escaping (String) -> Void,
        onConfirmUndo: @escaping (UUID, Bool) -> Void
    ) {
        self.message = message
        self.hasFileChangesFromTurnOnward = hasFileChangesFromTurnOnward
        self.containerWidth = containerWidth
        self.languageManager = languageManager
        self.onRevealInFinder = onRevealInFinder
        self.onConfirmUndo = onConfirmUndo
    }

    package static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.message == rhs.message &&
            lhs.hasFileChangesFromTurnOnward == rhs.hasFileChangesFromTurnOnward &&
            lhs.containerWidth == rhs.containerWidth &&
            lhs.languageManager.resolvedLanguageCode == rhs.languageManager.resolvedLanguageCode
    }

    private var targetBubbleWidth: CGFloat? {
        guard containerWidth > 0 else { return nil }
        let ratio = isExpanded
            ? DSChatMetrics.userBubbleExpandedWidthRatio
            : DSChatMetrics.userBubbleMaxWidthRatio
        return containerWidth * ratio
    }

    private var effectiveDeliveryStatus: PromptTurnDeliveryStatus {
        message.deliveryStatus ?? .completed
    }

    package var body: some View {
        VStack(alignment: .trailing, spacing: DSSpacing.xxs) {
            bubbleCard
                .frame(maxWidth: targetBubbleWidth, alignment: .trailing)

            hoverActionBar
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .onHover { hovering in
            withAnimation(DSAnimation.hover) {
                isHovered = hovering
            }
        }
        .accessibilityIdentifier(AppAccessibilityIDs.Chat.turn(message.id))
    }

    private var bubbleCard: some View {
        VStack(alignment: .trailing, spacing: DSSpacing.xs) {
            if !message.mentions.isEmpty || !message.attachments.isEmpty {
                chipsHeaderRow
            }

            promptTextBody

            HStack(spacing: DSSpacing.xs) {
                Text(DSRelativeTimeFormatter.relativeTime(from: message.timestamp, manager: languageManager))
                    .font(DSTypography.microBadge)
                    .foregroundStyle(theme.textMuted)

                DSMessageStatusGlyph(
                    status: effectiveDeliveryStatus,
                    accessibilityID: AppAccessibilityIDs.Chat.messageStatusGlyph(message.id)
                )
            }
        }
        .padding(.horizontal, DSSpacing.md)
        .padding(.vertical, DSSpacing.sm)
        .background(
            RoundedRectangle(cornerRadius: DSChatMetrics.telegramBubbleCornerRadius, style: .continuous)
                .fill(theme.surfaceElevated)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DSChatMetrics.telegramBubbleCornerRadius, style: .continuous)
                .strokeBorder(theme.borderSubtle, lineWidth: DSStroke.subtle)
        )
        .contentShape(.rect(cornerRadius: DSChatMetrics.telegramBubbleCornerRadius))
        .onTapGesture {
            guard message.isLongUserPrompt else { return }
            withAnimation(DSAnimation.micro) {
                isExpanded.toggle()
            }
        }
        .optionalHelp(
            message.isLongUserPrompt
                ? AppStrings.Chat.expandPromptTooltip(manager: languageManager)
                : ""
        )
    }

    private var chipsHeaderRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DSSpacing.xs) {
                ForEach(message.mentions) { mention in
                    let resolvedPath = mention.revealableFilePath?.trimmedNonEmpty ?? mentionFilePath(mention.target)
                    DSChip(
                        text: mention.displayTokenWithAt,
                        systemImage: AppSymbols.link,
                        tone: theme.tone(for: mention.badge)
                    )
                    .chatFileContextMenu(
                        filePath: resolvedPath,
                        languageManager: languageManager,
                        onRevealInFinder: onRevealInFinder
                    )
                }

                ForEach(message.attachments) { attachment in
                    DSChip(
                        text: attachment.fileName,
                        systemImage: AppSymbols.paperclip,
                        tone: .neutral
                    )
                    .chatFileContextMenu(
                        filePath: attachment.artifactFilePath,
                        languageManager: languageManager,
                        onRevealInFinder: onRevealInFinder
                    )
                }
            }
        }
    }

    @ViewBuilder
    private var promptTextBody: some View {
        let shouldCollapse = message.isLongUserPrompt && !isExpanded
        Text(highlightedPromptText)
            .font(DSTypography.body)
            .foregroundStyle(theme.textPrimary)
            .lineLimit(shouldCollapse ? DSChatMetrics.userBubbleCollapsedLineLimit : nil)
            .fixedSize(horizontal: false, vertical: true)
            .multilineTextAlignment(.leading)
            .textSelection(.enabled)
            .overlay(alignment: .bottom) {
                if shouldCollapse {
                    LinearGradient(
                        colors: [theme.surfaceElevated.opacity(0), theme.surfaceElevated],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: DSChatMetrics.userBubbleCollapsedFadeHeight)
                    .allowsHitTesting(false)
                }
            }
    }

    private var hoverActionBar: some View {
        HStack(spacing: DSSpacing.xs) {
            DSCopyIconButton(
                tooltip: AppStrings.Chat.copyTooltip(manager: languageManager),
                copiedTooltip: AppStrings.Chat.copiedTooltip(manager: languageManager),
                accessibilityID: AppAccessibilityIDs.Chat.copyMessageButton(message.id)
            ) {
                ChatPasteboard.copy(message.text)
            }

            DSDestructiveConfirmIconButton(
                systemImage: AppSymbols.undo,
                tooltip: AppStrings.Chat.undoTooltip(manager: languageManager),
                confirmTitle: AppStrings.Chat.undoTitle(manager: languageManager),
                confirmMessage: AppStrings.Chat.undoMessage(
                    hasFileChanges: hasFileChangesFromTurnOnward,
                    manager: languageManager
                ),
                confirmActionTitle: AppStrings.Chat.undoConfirm(manager: languageManager),
                cancelTitle: AppStrings.Chat.undoCancel(manager: languageManager),
                buttonAccessibilityID: AppAccessibilityIDs.Chat.undoButton(message.id),
                popoverAccessibilityID: AppAccessibilityIDs.Chat.undoConfirmationBanner,
                confirmAccessibilityID: AppAccessibilityIDs.Chat.undoConfirmButton,
                cancelAccessibilityID: AppAccessibilityIDs.Chat.undoCancelButton,
                onPopoverWillOpen: {
                    revertFileChanges = false
                },
                extraContent: {
                    if hasFileChangesFromTurnOnward {
                        DSToggle(
                            title: AppStrings.Chat.undoRevertFiles(manager: languageManager),
                            isOn: $revertFileChanges,
                            accessibilityID: AppAccessibilityIDs.Chat.undoRevertFilesToggle
                        )
                    }
                },
                onConfirm: {
                    onConfirmUndo(message.id, revertFileChanges)
                }
            )
        }
        .frame(height: DSChatMetrics.userHoverBarHeight)
        .opacity(isHovered ? 1 : 0)
        .allowsHitTesting(isHovered)
    }

    private var highlightedPromptText: AttributedString {
        var attributed = AttributedString(message.text)
        attributed.foregroundColor = theme.textPrimary
        for mention in message.mentions {
            let token = mention.displayTokenWithAt
            var searchStart = attributed.startIndex
            while searchStart < attributed.endIndex,
                  let range = attributed[searchStart...].range(of: token) {
                attributed[range].foregroundColor = theme.accentPrimary
                attributed[range].font = DSTypography.bodyMedium
                searchStart = range.upperBound
            }
        }
        return attributed
    }

    private func mentionFilePath(_ target: AtMentionTarget) -> String? {
        switch target {
        case let .workspaceFile(relativePath), let .workspaceDirectory(relativePath):
            relativePath
        case let .astSymbol(relativeFilePath, _, _, _):
            relativeFilePath
        case let .sessionArtifact(_, _, _, artifactFilePath):
            artifactFilePath
        default:
            nil
        }
    }
}
