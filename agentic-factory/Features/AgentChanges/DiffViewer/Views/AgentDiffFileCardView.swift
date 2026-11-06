//
//  AgentDiffFileCardView.swift
//  MCP Coop: Agentic Factory
//  Features/AgentChanges/DiffViewer/Views
//  Изолированная карточка диффа одного файла (шапка с шевроном, бейджем A/M/D, путём, +N/-M, кнопками Open in IDE и Revert + тело с STTextView) (AC-2, AC-3 / SRP / DRY)
//

import SwiftUI

/// Карточка диффа одного изменённого файла в модальном потоке `AgentDiffViewerModalView` (`AC-2`, `AC-3`).
/// Переиспользует `AgentDiffLineStatsPairView`, `AppTruncatedTextView`, `AppIconButton`, `AgentDiffActionPillButton` и `AppDivider` (`100% DRY`).
public struct AgentDiffFileCardView: View {
    public let document: AgentFileDiffDocument
    public let isExpanded: Bool
    public let externalIDE: ExternalIDESelection?
    public let isReverting: Bool
    public let onToggleExpand: () -> Void
    public let onExpandRange: (UUID) -> Void
    public let onOpenInIDE: () -> Void
    public let onRevertFile: () -> Void

    @Environment(\.theme) private var theme
    @State private var isHeaderHovered = false

    public init(
        document: AgentFileDiffDocument,
        isExpanded: Bool,
        externalIDE: ExternalIDESelection?,
        isReverting: Bool = false,
        onToggleExpand: @escaping () -> Void,
        onExpandRange: @escaping (UUID) -> Void,
        onOpenInIDE: @escaping () -> Void,
        onRevertFile: @escaping () -> Void
    ) {
        self.document = document
        self.isExpanded = isExpanded
        self.externalIDE = externalIDE
        self.isReverting = isReverting
        self.onToggleExpand = onToggleExpand
        self.onExpandRange = onExpandRange
        self.onOpenInIDE = onOpenInIDE
        self.onRevertFile = onRevertFile
    }

    public var body: some View {
        let metrics = theme.dimensions.diffViewer
        let cardShape = RoundedRectangle(cornerRadius: metrics.cardCornerRadius, style: .continuous)
        let fileItem = document.fileItem

        VStack(alignment: .leading, spacing: .zero) {
            cardHeaderView(fileItem: fileItem, metrics: metrics)

            if isExpanded {
                AppDivider(.horizontal)
                cardBodyView(metrics: metrics)
            }
        }
        .background(theme.surfaceContent)
        .clipShape(cardShape)
        .overlay(
            cardShape.strokeBorder(theme.borderSubtle, lineWidth: theme.dimensions.dividerThickness)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.diffViewerFileCard(relativePath: fileItem.relativePath))
    }

    // MARK: - Шапка карточки файла (AC-2)

    private func cardHeaderView(
        fileItem: AgentChangedFileItem,
        metrics: ThemeDimensions.DiffViewer
    ) -> some View {
        HStack(alignment: .center, spacing: metrics.cardHeaderItemSpacing) {
            Button(action: {
                withAnimation(AppAnimations.sidebarTransition) {
                    onToggleExpand()
                }
            }) {
                HStack(alignment: .center, spacing: metrics.cardHeaderItemSpacing) {
                    Image(systemName: AppSymbols.chevronRight)
                        .font(theme.typography.chevron)
                        .foregroundStyle(isHeaderHovered ? theme.textPrimary : theme.textSecondary)
                        .rotationEffect(
                            .degrees(
                                isExpanded
                                    ? AppAnimations.chevronExpandedDegrees
                                    : AppAnimations.chevronCollapsedDegrees
                            )
                        )
                        .frame(width: theme.dimensions.inspectorChangesFileIconWidth, alignment: .center)

                    fileItem.kind.styledStatusIcon(
                        in: theme,
                        opacity: AppAnimations.statusIconActiveOpacity
                    )
                    .frame(width: theme.dimensions.inspectorChangesStatusBadgeIconWidth, alignment: .center)

                    AppTruncatedTextView(
                        fileItem.relativePath,
                        font: theme.typography.sectionHeader,
                        foregroundStyle: theme.textPrimary,
                        truncationMode: .middle,
                        tooltipText: fileItem.fullTooltipText
                    )
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(AppAccessibilityIDs.diffViewerFileHeader(relativePath: fileItem.relativePath))
            .onHover { hovering in
                withAnimation(AppAnimations.microInteraction) {
                    isHeaderHovered = hovering
                }
            }

            Spacer(minLength: metrics.cardHeaderItemSpacing)

            AgentDiffLineStatsPairView(item: fileItem)

            if let externalIDE {
                AppIconButton(
                    systemImage: AppSymbols.openInExternalIDE,
                    tooltip: AppStrings.diffViewerOpenFileInIDETooltip(ideName: externalIDE.displayName),
                    controlSize: .small,
                    imageScale: .medium,
                    action: onOpenInIDE
                )
                .accessibilityIdentifier(
                    AppAccessibilityIDs.diffViewerFileOpenIDEButton(relativePath: fileItem.relativePath)
                )
            }

            AgentDiffActionPillButton(
                systemImage: AppSymbols.revertChanges,
                title: AppStrings.diffViewerRevertFileButton,
                tooltip: AppStrings.diffViewerRevertFileTooltip,
                role: .destructiveOnHover,
                useCompactFont: true,
                isDisabled: isReverting,
                accessibilityID: AppAccessibilityIDs.diffViewerFileRevertButton(relativePath: fileItem.relativePath),
                action: onRevertFile
            )
        }
        .padding(.horizontal, metrics.cardHeaderHorizontalPadding)
        .padding(.vertical, metrics.cardHeaderVerticalPadding)
        .background(theme.surfaceSidebar)
    }

    // MARK: - Тело карточки с ханками STTextView и плашками раскрытия контекста (AC-3)

    @ViewBuilder
    private func cardBodyView(metrics: ThemeDimensions.DiffViewer) -> some View {
        if document.isBinary {
            placeholderRow(text: AppStrings.diffViewerBinaryFilePlaceholder, metrics: metrics)
        } else if document.segments.isEmpty {
            placeholderRow(text: AppStrings.diffViewerEmptyFilePlaceholder, metrics: metrics)
        } else {
            VStack(alignment: .leading, spacing: .zero) {
                ForEach(Array(document.segments.enumerated()), id: \.element.id) { index, segment in
                    if index > 0 {
                        AppDivider(.horizontal)
                    }

                    switch segment {
                    case let .hunk(_, lines):
                        AgentDiffCodeTextView(lines: lines)
                    case let .collapsed(range):
                        AgentDiffCollapsedRangeBarView(range: range) {
                            withAnimation(AppAnimations.microInteraction) {
                                onExpandRange(range.id)
                            }
                        }
                    }
                }
            }
        }
    }

    private func placeholderRow(
        text: String,
        metrics: ThemeDimensions.DiffViewer
    ) -> some View {
        Text(text)
            .font(theme.typography.logMessage)
            .foregroundStyle(theme.textMuted)
            .padding(.horizontal, metrics.cardHeaderHorizontalPadding)
            .padding(.vertical, metrics.cardHeaderVerticalPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
