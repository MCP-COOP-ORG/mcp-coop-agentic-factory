//
//  SidebarArchivedGroupView.swift
//  MCP Coop: Agentic Factory
//  Features/Sidebar/Components
//  Сворачиваемая подгруппа Archived (N) для архивированных разговоров (внутри папки проекта и внизу секции Conversations), свёрнутая по умолчанию при запуске приложения (DRY / SRP / Zero Magic)
//  Навигация для ИИ (Related Files):
//  - Вложенная строка разговора: Features/Sidebar/Components/SidebarConversationRowView.swift
//  - Строка папки проекта: Features/Sidebar/Components/SidebarProjectRowView.swift
//  - Корневое представление сайдбара: Features/Sidebar/Views/SidebarView.swift
//

import SwiftUI

/// Компактная сворачиваемая папка `Archived (N)` для архивных разговоров (`100% DRY` между `Projects` и `Conversations`).
struct SidebarArchivedGroupView: View {
    let archivedConversations: [SidebarConversationItem]
    let isExpanded: Bool
    let accessibilityID: String
    let onToggleExpand: () -> Void
    @Bindable var viewModel: SidebarViewModel

    @Environment(\.theme) private var theme
    @State private var isHovered = false

    private var folderTitle: String {
        AppStrings.sidebarArchivedFolderTitle(count: archivedConversations.count)
    }

    var body: some View {
        if !archivedConversations.isEmpty {
            VStack(alignment: .leading, spacing: theme.dimensions.sidebarSectionContentSpacing) {
                archiveFolderHeaderRow

                if isExpanded {
                    VStack(alignment: .leading, spacing: theme.dimensions.sidebarSectionContentSpacing) {
                        ForEach(archivedConversations) { conversation in
                            SidebarConversationRowView(
                                item: conversation,
                                viewModel: viewModel
                            )
                        }
                    }
                    .padding(.leading, theme.dimensions.sidebar.projectChildrenLeadingIndent)
                }
            }
        }
    }

    private var archiveFolderHeaderRow: some View {
        Button(action: onToggleExpand) {
            HStack(spacing: theme.dimensions.sidebarRowIconTextSpacing) {
                Image(systemName: AppSymbols.archive)
                    .font(theme.typography.body)
                    .imageScale(.medium)
                    .foregroundStyle(isHovered ? theme.textPrimary : theme.textMuted)
                    .frame(
                        width: theme.dimensions.sidebar.iconSlotSize,
                        height: theme.dimensions.sidebar.iconSlotSize,
                        alignment: .center
                    )

                AppTruncatedTextView(
                    folderTitle,
                    font: theme.typography.body,
                    foregroundStyle: isHovered ? theme.textPrimary : theme.textMuted,
                    truncationMode: .tail,
                    tooltipText: folderTitle
                )

                Image(systemName: AppSymbols.chevronRight)
                    .font(theme.typography.chevron)
                    .foregroundStyle(isHovered ? theme.textSecondary : theme.textMuted)
                    .rotationEffect(
                        .degrees(
                            isExpanded
                                ? AppAnimations.chevronExpandedDegrees
                                : AppAnimations.chevronCollapsedDegrees
                        )
                    )

                Spacer(minLength: .zero)
            }
            .frame(height: theme.dimensions.sidebar.rowContentHeight)
            .padding(.horizontal, theme.dimensions.sidebarRowInnerHorizontalPadding)
            .padding(.vertical, theme.dimensions.sidebarRowVerticalPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: theme.dimensions.buttonCornerRadius, style: .continuous)
                    .fill(isHovered ? theme.surfaceHover : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(accessibilityID)
        .onHover { hovering in
            isHovered = hovering
        }
    }
}
