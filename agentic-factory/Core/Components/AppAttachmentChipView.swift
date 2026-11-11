//
//  AppAttachmentChipView.swift
//  MCP Coop: Agentic Factory
//  Core/Components
//  Универсальная компактная плашка прикреплённого файла контекста и @-меншена (AC-1, AC-3, AC-8 / DRY / Zero Magic)
//

import Foundation
import SwiftUI

/// Универсальная компактная плашка прикреплённого файла контекста или `@`-меншена с иконкой контура,
/// опциональным мини-бейджем типа сущности, именем/заголовком, кнопкой удаления `×` (режим ввода в `PromptComposer`)
/// или контекстным меню действий Reveal in Finder / Copy Path (режим чтения в `AgentOutput`).
public struct AppAttachmentChipView: View {
    public let item: AgentArtifactItem?
    public let mention: AtMentionAttachment?
    public let isOutputBubbleChip: Bool
    public let onRemove: (() -> Void)?
    public let onRevealInFinder: ((String) -> Void)?
    public let onCopyPath: ((String) -> Void)?

    @Environment(\.theme) private var theme
    @State private var isHovered: Bool = false

    /// Инициализатор плашки контекстного файла или артефакта (+ Add Context).
    public init(
        item: AgentArtifactItem,
        onRemove: (() -> Void)? = nil,
        onRevealInFinder: ((String) -> Void)? = nil,
        onCopyPath: ((String) -> Void)? = nil
    ) {
        self.item = item
        self.mention = nil
        self.isOutputBubbleChip = false
        self.onRemove = onRemove
        self.onRevealInFinder = onRevealInFinder
        self.onCopyPath = onCopyPath
    }

    /// Инициализатор плашки @-меншена с бейджем контура (AC-3, AC-8).
    public init(
        mention: AtMentionAttachment,
        isOutputBubbleChip: Bool = false,
        onRemove: (() -> Void)? = nil,
        onRevealInFinder: ((String) -> Void)? = nil,
        onCopyPath: ((String) -> Void)? = nil
    ) {
        self.item = nil
        self.mention = mention
        self.isOutputBubbleChip = isOutputBubbleChip
        self.onRemove = onRemove
        self.onRevealInFinder = onRevealInFinder
        self.onCopyPath = onCopyPath
    }

    public var body: some View {
        let promptMetrics = theme.dimensions.prompt

        HStack(alignment: .center, spacing: promptMetrics.attachmentChipItemSpacing) {
            // 1. Иконка категории или контура
            iconView

            // 2. Мини-бейдж типа меншена ([FILE], [SYM], [AGENT] и т.д.)
            if let mention {
                badgeView(for: mention, promptMetrics: promptMetrics)
            }

            // 3. Заголовок плашки
            titleView(promptMetrics: promptMetrics)

            // 4. Опциональная кнопка удаления «×» в режиме редактирования промпта
            if let onRemove {
                removeButtonView(onRemove: onRemove, promptMetrics: promptMetrics)
            }
        }
        .padding(.horizontal, promptMetrics.attachmentChipHorizontalPadding)
        .frame(height: promptMetrics.attachmentChipHeight)
        .background(
            RoundedRectangle(
                cornerRadius: promptMetrics.attachmentChipCornerRadius,
                style: .continuous
            )
            .fill(theme.surfaceHover)
        )
        .overlay(
            RoundedRectangle(
                cornerRadius: promptMetrics.attachmentChipCornerRadius,
                style: .continuous
            )
            .strokeBorder(theme.borderSubtle, lineWidth: theme.dimensions.dividerThickness)
        )
        .help(tooltipContent)
        .inspectorFileRowContextMenu(
            filePath: onRemove == nil ? activeFilePath : nil,
            onRevealInFinder: onRevealInFinder,
            onCopyPath: onCopyPath
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(chipAccessibilityIdentifier)
        .onHover { hovering in
            withAnimation(AppAnimations.microInteraction) {
                isHovered = hovering
            }
        }
    }

    // MARK: - Подкомпоненты

    @ViewBuilder
    private var iconView: some View {
        if let mention {
            Image(systemName: mention.badge.systemImage)
                .font(theme.typography.attachmentChipCategoryIcon)
                .foregroundStyle(mention.badge.accentColor(in: theme))
                .accessibilityHidden(true)
        } else if let item {
            Image(systemName: item.kind.systemImage)
                .font(theme.typography.attachmentChipCategoryIcon)
                .foregroundStyle(theme.accentTeal)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private func badgeView(for mention: AtMentionAttachment, promptMetrics: ThemeDimensions.Prompt) -> some View {
        let badgeColor = mention.badge.accentColor(in: theme)
        Text(mention.badge.rawValue)
            .font(theme.typography.tileCodeBadge)
            .foregroundStyle(badgeColor)
            .padding(.horizontal, promptMetrics.atMentionChipBadgeHorizontalPadding)
            .padding(.vertical, promptMetrics.atMentionChipBadgeVerticalPadding)
            .background(
                badgeColor.opacity(AppAnimations.tileCodeBadgeFillOpacity)
            )
            .clipShape(
                RoundedRectangle(
                    cornerRadius: promptMetrics.atMentionChipBadgeCornerRadius,
                    style: .continuous
                )
            )
    }

    @ViewBuilder
    private func titleView(promptMetrics: ThemeDimensions.Prompt) -> some View {
        let displayTitle = mention?.displayTitle ?? item?.fileName ?? ""
        Text(displayTitle)
            .font(theme.typography.tileTag)
            .foregroundStyle(theme.textPrimary)
            .lineLimit(1)
            .truncationMode(.middle)
            .frame(maxWidth: promptMetrics.attachmentChipMaxWidth, alignment: .leading)
    }

    @ViewBuilder
    private func removeButtonView(
        onRemove: @escaping () -> Void,
        promptMetrics: ThemeDimensions.Prompt
    ) -> some View {
        Button(action: onRemove) {
            Image(systemName: AppSymbols.promptAttachmentRemove)
                .font(theme.typography.attachmentChipRemoveIcon)
                .foregroundStyle(isHovered ? theme.textPrimary : theme.textSecondary)
                .frame(
                    width: promptMetrics.attachmentChipRemoveIconSize,
                    height: promptMetrics.attachmentChipRemoveIconSize
                )
        }
        .buttonStyle(.plain)
        .help(removeButtonTooltip)
        .accessibilityIdentifier(removeButtonAccessibilityIdentifier)
    }

    // MARK: - Вспомогательные свойства вычисления

    private var activeFilePath: String? {
        mention?.revealableFilePath ?? item?.artifactFilePath
    }

    private var tooltipContent: String {
        if let mention {
            return mention.subtitle ?? mention.displayTokenWithAt
        }
        return item?.fileName ?? ""
    }

    private var removeButtonTooltip: String {
        mention != nil ? AppStrings.atMentionRemoveChipTooltip : AppStrings.workspacePromptRemoveAttachmentTooltip
    }

    private var removeButtonAccessibilityIdentifier: String {
        if let mention {
            return AppAccessibilityIDs.workspacePromptAtMentionChipRemoveButton(id: mention.id)
        }
        return AppAccessibilityIDs.workspacePromptAttachmentRemoveButton(id: item?.fileName ?? "")
    }

    private var chipAccessibilityIdentifier: String {
        if let mention {
            return isOutputBubbleChip
                ? AppAccessibilityIDs.workspaceOutputUserMentionChip(id: mention.id)
                : AppAccessibilityIDs.workspacePromptAtMentionChip(id: mention.id)
        }
        return AppAccessibilityIDs.workspacePromptAttachmentChip(id: item?.fileName ?? "")
    }
}

#Preview {
    let theme = WarmGraphiteTheme()
    let planItem = AgentArtifactItem(fileName: "implementation_plan.md", kind: .plan)
    let mentionAttachment = AtMentionAttachment(
        id: "file:AgentKernel.swift",
        badge: .file,
        insertionToken: "agentic-factory/Core/Kernel.swift",
        displayTitle: "Kernel.swift",
        subtitle: "Core/Kernel.swift",
        target: .workspaceFile(relativePath: "agentic-factory/Core/Kernel.swift")
    )

    return HStack(spacing: theme.dimensions.prompt.attachmentChipItemSpacing) {
        AppAttachmentChipView(item: planItem, onRemove: {})
        AppAttachmentChipView(mention: mentionAttachment, onRemove: {})
        AppAttachmentChipView(mention: mentionAttachment, isOutputBubbleChip: true)
    }
    .padding(theme.dimensions.workspacePadding)
    .background(theme.surfaceContent)
    .appTheme(theme)
}
