//
//  AgentChangeDirectoryCardView.swift
//  MCP Coop: Agentic Factory
//  Features/AgentChanges/Components
//  Группа папки рабочей области во вкладке Changes без рамок и окаёмок: шапка папки с относительным путём (.truncationMode(.middle)), консистентным переходом textSecondary -> textPrimary при ховере, шевроном справа, тултипом полного пути только при усечении и вложенным списком изменённых файлов с отступом иерархии (Clean Architecture / Zero Magic Numbers)
//

import SwiftUI

/// Изолированный UI-компонент группы папки верхнего уровня во вкладке `Changes` (`Features/AgentChanges/Components`).
/// Рендерится чисто без рамок, окаёмок и разделителей вокруг списков:
/// сверху кликабельная шапка папки (иконка папки слева, относительный путь с `.truncationMode(.middle)`, консистентной подсветкой `textSecondary -> textPrimary` при наведении, тултипом полного пути только при усечении и шевроном справа),
/// а под ней — вертикальный список изменённых файлов с визуальным отступом вложенности (`settingsSidebarGroupItemsLeadingIndent = 8pt`), как у подгрупп в настройках.
public struct AgentChangeDirectoryCardView: View {
    public let group: AgentChangeDirectoryGroup
    public let isExpanded: Bool
    public let headerAccessibilityID: String
    public let rowAccessibilityIDProvider: (AgentChangedFileItem) -> String
    public let onToggleExpand: () -> Void

    @Environment(\.theme) private var theme
    @State private var isHeaderHovered = false

    public init(
        group: AgentChangeDirectoryGroup,
        isExpanded: Bool,
        headerAccessibilityID: String,
        rowAccessibilityIDProvider: @escaping (AgentChangedFileItem) -> String,
        onToggleExpand: @escaping () -> Void
    ) {
        self.group = group
        self.isExpanded = isExpanded
        self.headerAccessibilityID = headerAccessibilityID
        self.rowAccessibilityIDProvider = rowAccessibilityIDProvider
        self.onToggleExpand = onToggleExpand
    }

    public var body: some View {
        let dimensions = theme.dimensions

        VStack(alignment: .leading, spacing: dimensions.sectionHeaderVerticalPadding) {
            Button(action: {
                withAnimation(AppAnimations.sidebarTransition) {
                    onToggleExpand()
                }
            }) {
                HStack(alignment: .center, spacing: dimensions.inspectorLogRowItemSpacing) {
                    Image(systemName: AppSymbols.folder)
                        .font(theme.typography.sectionHeader)
                        .foregroundStyle(isHeaderHovered ? theme.textPrimary : theme.textSecondary)
                        .frame(width: dimensions.inspectorChangesFileIconWidth, alignment: .center)
                        .accessibilityHidden(true)

                    AppTruncatedTextView(
                        group.directoryPath,
                        font: theme.typography.sectionHeader,
                        foregroundStyle: isHeaderHovered ? theme.textPrimary : theme.textSecondary,
                        truncationMode: .middle
                    )

                    Image(systemName: AppSymbols.chevronRight)
                        .font(theme.typography.chevron)
                        .foregroundStyle(isHeaderHovered ? theme.textSecondary : theme.textMuted)
                        .rotationEffect(
                            .degrees(
                                isExpanded
                                    ? AppAnimations.chevronExpandedDegrees
                                    : AppAnimations.chevronCollapsedDegrees
                            )
                        )
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, dimensions.sidebarRowInnerHorizontalPadding)
                .padding(.vertical, dimensions.sidebarRowVerticalPadding)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(
                        cornerRadius: dimensions.buttonCornerRadius,
                        style: .continuous
                    )
                    .fill(isHeaderHovered ? theme.surfaceHover : Color.clear)
                )
                .contentShape(
                    RoundedRectangle(
                        cornerRadius: dimensions.buttonCornerRadius,
                        style: .continuous
                    )
                )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(headerAccessibilityID)
            .onHover { hovering in
                withAnimation(AppAnimations.microInteraction) {
                    isHeaderHovered = hovering
                }
            }

            if isExpanded {
                VStack(alignment: .leading, spacing: .zero) {
                    ForEach(group.files) { fileItem in
                        AgentChangedFileRowView(
                            item: fileItem,
                            accessibilityID: rowAccessibilityIDProvider(fileItem)
                        )
                    }
                }
                .padding(.leading, dimensions.settingsSidebarGroupItemsLeadingIndent)
            }
        }
    }
}
