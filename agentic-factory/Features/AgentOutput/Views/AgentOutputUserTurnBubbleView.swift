//
//  AgentOutputUserTurnBubbleView.swift
//  MCP Coop: Agentic Factory
//  Features/AgentOutput/Views
//  Адаптивный баббл сообщения пользователя (50% ↔ 80%) с чипами меншенов и вложений, акцентной подсветкой @токенов и ховер-панелью действий (AC-1, AC-2, AC-8 / Zero Magic / SRP)
//

import Foundation
import SwiftUI

/// Правосторонний адаптивный баббл сообщения пользователя (AC-1, AC-2).
/// Поддерживает:
/// - Адаптивную ширину (до 50% в компактном режиме и 80% в развёрнутом).
/// - Сворачивание длинных промптов в 4 строки с мягким нижним градиентным затуханием.
/// - Горизонтальную полосу прикреплённых контекстных файлов (`AppAttachmentChipView`).
/// - Зафиксированную по высоте ховер-панель действий под правым нижним краем баббла (относительное время, копирование, откат).
public struct AgentOutputUserTurnBubbleView: View {
    public let message: ConversationMessage
    public let availableWidth: CGFloat
    public let isExpanded: Bool
    public let isCopied: Bool
    public let onToggleExpand: () -> Void
    public let onCopy: () -> Void
    public let onRequestUndo: () -> Void
    public let onRevealAttachmentInFinder: ((String) -> Void)?
    public let onCopyAttachmentPath: ((String) -> Void)?

    @Environment(\.theme) private var theme
    @State private var isHovered: Bool = false

    public init(
        message: ConversationMessage,
        availableWidth: CGFloat,
        isExpanded: Bool,
        isCopied: Bool,
        onToggleExpand: @escaping () -> Void,
        onCopy: @escaping () -> Void,
        onRequestUndo: @escaping () -> Void,
        onRevealAttachmentInFinder: ((String) -> Void)? = nil,
        onCopyAttachmentPath: ((String) -> Void)? = nil
    ) {
        self.message = message
        self.availableWidth = availableWidth
        self.isExpanded = isExpanded
        self.isCopied = isCopied
        self.onToggleExpand = onToggleExpand
        self.onCopy = onCopy
        self.onRequestUndo = onRequestUndo
        self.onRevealAttachmentInFinder = onRevealAttachmentInFinder
        self.onCopyAttachmentPath = onCopyAttachmentPath
    }

    public var body: some View {
        let dimensions = theme.dimensions
        let bubbleMaxWidth = max(
            dimensions.common.buttonCornerRadius,
            availableWidth * (isExpanded ? dimensions.workspace.outputUserBubbleExpandedWidthRatio : dimensions.workspace.outputUserBubbleCompactWidthRatio)
        )

        HStack(spacing: 0) {
            Spacer(minLength: 0)

            VStack(alignment: .trailing, spacing: dimensions.workspace.outputUserHoverBarTopSpacing) {
                userBubbleCard(dimensions: dimensions, fillsMaxWidth: isExpanded)
                    .frame(maxWidth: bubbleMaxWidth, alignment: .trailing)

                hoverActionBar(dimensions: dimensions)
            }
            .contentShape(Rectangle())
            .onHover { hovering in
                withAnimation(AppAnimations.hoverTransition) {
                    isHovered = hovering
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    // MARK: - Subviews

    @ViewBuilder
    private func userBubbleCard(dimensions: ThemeDimensions, fillsMaxWidth: Bool) -> some View {
        VStack(alignment: .leading, spacing: dimensions.workspace.outputLineSpacing) {
            // Опциональный акцентный бейдж вызванной Slash-команды (/plan, /grill-me, /goal и т.д. — AC-11)
            if let slug = message.invokedSlashCommandSlug {
                Text(SlashCommandTokens.leadingSlash + slug)
                    .font(theme.typography.tileCodeBadge)
                    .foregroundStyle(theme.accentTeal)
                    .padding(.horizontal, dimensions.tile.codeBadgeHorizontalPadding)
                    .padding(.vertical, dimensions.tile.codeBadgeVerticalPadding)
                    .background(theme.accentTeal.opacity(AppAnimations.tileChipFillOpacity))
                    .clipShape(RoundedRectangle(cornerRadius: dimensions.tile.codeBadgeCornerRadius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: dimensions.tile.codeBadgeCornerRadius, style: .continuous)
                            .strokeBorder(theme.accentTeal.opacity(AppAnimations.tileChipBorderOpacity), lineWidth: dimensions.dividerThickness)
                    )
                    .accessibilityIdentifier(AppAccessibilityIDs.workspaceOutputUserSlashBadge(id: message.id.uuidString))
            }

            if !message.mentions.isEmpty || !message.attachments.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: dimensions.prompt.attachmentChipItemSpacing) {
                        ForEach(message.mentions) { mention in
                            AppAttachmentChipView(
                                mention: mention,
                                isOutputBubbleChip: true,
                                onRemove: nil,
                                onRevealInFinder: onRevealAttachmentInFinder,
                                onCopyPath: onCopyAttachmentPath
                            )
                        }

                        ForEach(message.attachments) { item in
                            AppAttachmentChipView(
                                item: item,
                                onRemove: nil,
                                onRevealInFinder: onRevealAttachmentInFinder,
                                onCopyPath: onCopyAttachmentPath
                            )
                        }
                    }
                }
            }

            textWithOptionalFade(dimensions: dimensions)
                .frame(maxWidth: fillsMaxWidth ? .infinity : nil, alignment: .leading)
        }
        .padding(.horizontal, dimensions.workspace.outputUserBubbleHorizontalPadding)
        .padding(.vertical, dimensions.workspace.outputUserBubbleVerticalPadding)
        .background(
            RoundedRectangle(
                cornerRadius: dimensions.workspace.outputUserBubbleCornerRadius,
                style: .continuous
            )
            .fill(theme.surfaceSidebar)
        )
        .overlay(
            RoundedRectangle(
                cornerRadius: dimensions.workspace.outputUserBubbleCornerRadius,
                style: .continuous
            )
            .strokeBorder(theme.borderSubtle, lineWidth: dimensions.dividerThickness)
        )
        .contentShape(Rectangle())
        .onHover { hovering in
            if hovering {
                withAnimation(AppAnimations.hoverTransition) {
                    isHovered = true
                }
            }
        }
        .onTapGesture {
            if message.isLongUserPrompt {
                withAnimation(AppAnimations.sidebarTransition) {
                    onToggleExpand()
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.workspaceOutputUserBubble(id: message.id.uuidString))
    }

    @ViewBuilder
    private func textWithOptionalFade(dimensions: ThemeDimensions) -> some View {
        let textContent = Text(highlightedPromptText)
            .font(theme.typography.body)
            .foregroundStyle(theme.textPrimary)
            .lineSpacing(dimensions.workspace.outputLineSpacing)
            .lineLimit(isExpanded ? nil : (message.isLongUserPrompt ? dimensions.workspace.outputUserBubbleCollapsedMaxLines : nil))

        if message.isLongUserPrompt && !isExpanded {
            textContent
                .mask(
                    VStack(spacing: 0) {
                        Rectangle().fill(Color.black)
                        LinearGradient(
                            colors: [Color.black, Color.clear],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: dimensions.workspace.outputUserBubbleCollapsedFadeHeight)
                    }
                )
        } else {
            textContent
        }
    }

    /// Формирует стилизованный `AttributedString` с акцентной моноширинной подсветкой всех валидных `@`-токенов (AC-8).
    private var highlightedPromptText: AttributedString {
        let rawText = message.text
        var attributed = AttributedString(rawText)
        let matches = AtMentionTokens.extractStandaloneMentions(in: rawText)
        guard !matches.isEmpty else { return attributed }

        for match in matches {
            guard
                let lowerBound = AttributedString.Index(match.tokenRange.lowerBound, within: attributed),
                let upperBound = AttributedString.Index(match.tokenRange.upperBound, within: attributed)
            else {
                continue
            }
            attributed[lowerBound..<upperBound].foregroundColor = theme.accentTeal
            attributed[lowerBound..<upperBound].font = theme.typography.body.monospaced().weight(.semibold)
        }
        return attributed
    }

    @ViewBuilder
    private func hoverActionBar(dimensions: ThemeDimensions) -> some View {
        let idleColor = Color.clear
        let mutedColor = isHovered ? theme.textMuted : idleColor
        let copyColor = isHovered ? (isCopied ? theme.accentTeal : theme.textMuted) : idleColor

        HStack(alignment: .center, spacing: dimensions.workspace.outputUserHoverBarItemSpacing) {
            Text(AppRelativeTimeFormatter.format(from: message.timestamp))
                .font(theme.typography.sidebarRelativeTime)
                .foregroundStyle(mutedColor)

            Button(action: onCopy) {
                Image(systemName: isCopied ? AppSymbols.checkmark : AppSymbols.copy)
                    .font(theme.typography.outputHoverActionIcon)
                    .foregroundStyle(copyColor)
                    .frame(
                        width: dimensions.workspace.outputUserHoverBarHeight,
                        height: dimensions.workspace.outputUserHoverBarHeight
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(isCopied ? AppStrings.workspaceOutputCopiedTooltip : AppStrings.workspaceOutputCopyTooltip)
            .accessibilityIdentifier(AppAccessibilityIDs.workspaceOutputUserCopyButton(id: message.id.uuidString))

            Button(action: onRequestUndo) {
                Image(systemName: AppSymbols.chatUndo)
                    .font(theme.typography.outputHoverActionIcon)
                    .foregroundStyle(mutedColor)
                    .frame(
                        width: dimensions.workspace.outputUserHoverBarHeight,
                        height: dimensions.workspace.outputUserHoverBarHeight
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(AppStrings.workspaceOutputUndoTooltip)
            .accessibilityIdentifier(AppAccessibilityIDs.workspaceOutputUserUndoButton(id: message.id.uuidString))
        }
        .frame(height: dimensions.workspace.outputUserHoverBarHeight)
        .animation(AppAnimations.hoverTransition, value: isHovered)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.workspaceOutputUserHoverBar(id: message.id.uuidString))
    }
}
