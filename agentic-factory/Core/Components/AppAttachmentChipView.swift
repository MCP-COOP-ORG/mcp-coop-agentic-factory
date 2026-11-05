//
//  AppAttachmentChipView.swift
//  MCP Coop: Agentic Factory
//  Core/Components
//  Универсальная компактная плашка прикреплённого файла контекста (AC-1 / DRY / Zero Magic)
//

import Foundation
import SwiftUI

/// Универсальная компактная плашка прикреплённого файла контекста с иконкой категории,
/// именем файла, опциональной кнопкой удаления `×` (режим ввода в `PromptComposer`)
/// или контекстным меню действий с файлом (режим чтения в `AgentOutput`).
public struct AppAttachmentChipView: View {
    public let item: AgentArtifactItem
    public let onRemove: (() -> Void)?
    public let onRevealInFinder: ((String) -> Void)?
    public let onCopyPath: ((String) -> Void)?

    @Environment(\.theme) private var theme
    @State private var isHovered: Bool = false

    public init(
        item: AgentArtifactItem,
        onRemove: (() -> Void)? = nil,
        onRevealInFinder: ((String) -> Void)? = nil,
        onCopyPath: ((String) -> Void)? = nil
    ) {
        self.item = item
        self.onRemove = onRemove
        self.onRevealInFinder = onRevealInFinder
        self.onCopyPath = onCopyPath
    }

    public var body: some View {
        HStack(alignment: .center, spacing: theme.dimensions.prompt.attachmentChipItemSpacing) {
            Image(systemName: item.kind.systemImage)
                .font(theme.typography.attachmentChipCategoryIcon)
                .foregroundStyle(theme.accentTeal)
                .accessibilityHidden(true)

            Text(item.fileName)
                .font(theme.typography.tileTag)
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: theme.dimensions.prompt.attachmentChipMaxWidth, alignment: .leading)

            if let onRemove {
                Button(action: onRemove) {
                    Image(systemName: AppSymbols.promptAttachmentRemove)
                        .font(theme.typography.attachmentChipRemoveIcon)
                        .foregroundStyle(isHovered ? theme.textPrimary : theme.textSecondary)
                        .frame(
                            width: theme.dimensions.prompt.attachmentChipRemoveIconSize,
                            height: theme.dimensions.prompt.attachmentChipRemoveIconSize
                        )
                }
                .buttonStyle(.plain)
                .help(AppStrings.workspacePromptRemoveAttachmentTooltip)
                .accessibilityIdentifier(AppAccessibilityIDs.workspacePromptAttachmentRemoveButton(id: item.fileName))
            }
        }
        .padding(.horizontal, theme.dimensions.prompt.attachmentChipHorizontalPadding)
        .frame(height: theme.dimensions.prompt.attachmentChipHeight)
        .background(
            RoundedRectangle(
                cornerRadius: theme.dimensions.prompt.attachmentChipCornerRadius,
                style: .continuous
            )
            .fill(theme.surfaceHover)
        )
        .overlay(
            RoundedRectangle(
                cornerRadius: theme.dimensions.prompt.attachmentChipCornerRadius,
                style: .continuous
            )
            .strokeBorder(theme.borderSubtle, lineWidth: theme.dimensions.dividerThickness)
        )
        .inspectorFileRowContextMenu(
            filePath: onRemove == nil ? item.artifactFilePath : nil,
            onRevealInFinder: onRevealInFinder,
            onCopyPath: onCopyPath
        )
        .accessibilityIdentifier(AppAccessibilityIDs.workspacePromptAttachmentChip(id: item.fileName))
        .onHover { hovering in
            withAnimation(AppAnimations.microInteraction) {
                isHovered = hovering
            }
        }
    }
}

#Preview {
    let theme = WarmGraphiteTheme()
    let planItem = AgentArtifactItem(fileName: "implementation_plan.md", kind: .plan)
    let imageItem = AgentArtifactItem(fileName: "screenshot.png", kind: .image)

    return HStack(spacing: theme.dimensions.prompt.attachmentChipItemSpacing) {
        AppAttachmentChipView(item: planItem, onRemove: {})
        AppAttachmentChipView(item: imageItem)
    }
    .padding(theme.dimensions.workspacePadding)
    .background(theme.surfaceContent)
    .appTheme(theme)
}
