// ABOUTME: FeatureChat/Timeline/ChatQueuedPromptBubbleView.swift
// ROLE: Приглушённый правый Telegram-бабл промпта в FIFO-очереди со статусом ожидания и действиями управления.
// BOUNDARIES: Equatable-вьюха без бизнес-логики и прямых зависимостей от AppKit/Engine*.
// CONTEXT: Рендерится в нижней части ChatTimelineWidget для визуализации промптов, ожидающих выполнения в конвейере сессии.

package import DesignSystem
package import Domain
package import SwiftUI

/// Действия управления ожидающим промптом в FIFO-очереди.
struct ChatQueuedPromptActions {
    let onEdit: () -> Void
    let onRemove: () -> Void
    let onRunNow: () -> Void
}

/// Ожидающий промпт в FIFO-очереди: приглушённый правый бабл со статусом `🕒` и кнопками Edit / Remove / Run now.
struct ChatQueuedPromptBubbleView: View, Equatable {
    @Environment(\.theme) private var theme

    let item: QueuedPromptItem
    let containerWidth: CGFloat
    let languageManager: LanguageManager
    let actions: ChatQueuedPromptActions

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.item == rhs.item &&
            lhs.containerWidth == rhs.containerWidth &&
            lhs.languageManager.resolvedLanguageCode == rhs.languageManager.resolvedLanguageCode
    }

    private var targetMaxWidth: CGFloat? {
        guard containerWidth > 0 else { return nil }
        return containerWidth * DSChatMetrics.userBubbleMaxWidthRatio
    }

    var body: some View {
        VStack(alignment: .trailing, spacing: DSSpacing.xxs) {
            bubbleCard
                .frame(maxWidth: targetMaxWidth, alignment: .trailing)

            actionsRow
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .accessibilityIdentifier(AppAccessibilityIDs.Chat.queuedPromptBubble(item.id))
    }

    private var bubbleCard: some View {
        let shape = RoundedRectangle(cornerRadius: DSChatMetrics.telegramBubbleCornerRadius, style: .continuous)
        return VStack(alignment: .trailing, spacing: DSSpacing.sm) {
            if !item.resolvedMentions.isEmpty || !item.attachmentURLs.isEmpty {
                chipsRow
            }

            if !item.prompt.isEmpty {
                Text(verbatim: item.prompt)
                    .font(DSTypography.body)
                    .foregroundStyle(theme.textPrimary)
                    .lineSpacing(DSChatMetrics.bodyLineSpacing)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
            }

            HStack(spacing: DSSpacing.xs) {
                Text(AppStrings.Chat.queuedStatus(manager: languageManager))
                    .font(DSTypography.microBadge)
                    .foregroundStyle(theme.textMuted)

                DSMessageStatusGlyph(status: .queued)
            }
        }
        .padding(.horizontal, DSChatMetrics.bubblePaddingHorizontal)
        .padding(.vertical, DSChatMetrics.bubblePaddingVertical)
        .dsChatBubbleElevation(
            in: shape,
            fill: theme.surfaceElevated.opacity(DSChatMetrics.queuedBubbleOpacity)
        )
    }

    private var chipsRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DSSpacing.xs) {
                ForEach(item.resolvedMentions) { mention in
                    DSChip(
                        text: mention.displayTokenWithAt,
                        systemImage: AppSymbols.link,
                        tone: theme.tone(for: mention.badge)
                    )
                }

                ForEach(item.attachmentURLs, id: \.self) { url in
                    DSChip(
                        text: url.lastPathComponent,
                        systemImage: AppSymbols.paperclip,
                        tone: .neutral
                    )
                }
            }
        }
    }

    private var actionsRow: some View {
        HStack(spacing: DSSpacing.sm) {
            Button(action: actions.onEdit) {
                DSButtonLabel(
                    AppStrings.Chat.editQueuedAction(manager: languageManager),
                    leadingSymbol: AppSymbols.pencil
                )
            }
            .buttonStyle(.ds(.bare(tone: .neutral, size: .s)))
            .accessibilityIdentifier(AppAccessibilityIDs.Chat.queuedPromptEditButton(item.id))

            Button(action: actions.onRemove) {
                DSButtonLabel(
                    AppStrings.Chat.removeQueuedAction(manager: languageManager),
                    leadingSymbol: AppSymbols.trash
                )
            }
            .buttonStyle(.ds(.bare(tone: .danger, size: .s)))
            .accessibilityIdentifier(AppAccessibilityIDs.Chat.queuedPromptRemoveButton(item.id))

            Button(action: actions.onRunNow) {
                DSButtonLabel(
                    AppStrings.Chat.runNowAction(manager: languageManager),
                    leadingSymbol: AppSymbols.forward
                )
            }
            .buttonStyle(.ds(.bare(tone: .accent, size: .s)))
            .accessibilityIdentifier(AppAccessibilityIDs.Chat.queuedPromptRunNowButton(item.id))
        }
    }
}
