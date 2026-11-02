//
//  SidebarProjectRowView.swift
//  MCP Coop: Agentic Factory
//  Features/Sidebar/Components
//  Строка папки подключённого проекта в секции Projects со статичной высотой при hover, единым размером иконок, вложенным списком разговоров и свёрнутой по умолчанию папкой Archived (N) (AC-3, AC-4, AC-8 / DRY / SRP / Zero Magic)
//  Навигация для ИИ (Related Files):
//  - Вложенная строка разговора: Features/Sidebar/Components/SidebarConversationRowView.swift
//  - Подгруппа архива: Features/Sidebar/Components/SidebarArchivedGroupView.swift
//  - Стейт-машина сайдбара: Features/Sidebar/ViewModels/SidebarViewModel.swift
//

import SwiftUI

/// Строка папки проекта в секции `Projects` с раскрывающимся списком разговоров и папкой `Archived (N)` (`AC-3`, `AC-4`, `AC-8`).
struct SidebarProjectRowView: View {
    let projectItem: SidebarProjectItem
    @Bindable var viewModel: SidebarViewModel

    @Environment(\.theme) private var theme
    @State private var isHovered = false

    private var projectIDString: String {
        projectItem.id.uuidString
    }

    var body: some View {
        VStack(alignment: .leading, spacing: theme.dimensions.sidebarSectionContentSpacing) {
            projectFolderHeaderRow

            if projectItem.isExpanded {
                expandedProjectChildren
            }
        }
    }

    // MARK: - Заголовок папки проекта со статичной высотой rowContentHeight и ховер-действиями (••• и +)

    private var projectFolderHeaderRow: some View {
        HStack(spacing: theme.dimensions.sidebar.rowTrailingAccessorySpacing) {
            Button {
                viewModel.toggleProjectExpansion(projectID: projectItem.id)
            } label: {
                HStack(spacing: theme.dimensions.sidebarRowIconTextSpacing) {
                    Image(systemName: AppSymbols.folder)
                        .font(theme.typography.body)
                        .imageScale(.medium)
                        .foregroundStyle(isHovered ? theme.textPrimary : theme.textSecondary)
                        .frame(
                            width: theme.dimensions.sidebar.iconSlotSize,
                            height: theme.dimensions.sidebar.iconSlotSize,
                            alignment: .center
                        )

                    AppTruncatedTextView(
                        projectItem.name,
                        font: theme.typography.body,
                        foregroundStyle: isHovered ? theme.textPrimary : theme.textSecondary,
                        truncationMode: .tail,
                        tooltipText: projectItem.rootDirectoryPath
                    )
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(
                AppAccessibilityIDs.sidebarProjectRow(id: projectIDString)
            )

            if isHovered {
                HStack(spacing: theme.dimensions.iconGroupSpacing) {
                    AppIconMenu(
                        systemImage: AppSymbols.moreActions,
                        tooltip: AppStrings.sidebarProjectMoreActionsTooltip,
                        controlSize: .regular,
                        imageScale: .medium
                    ) {
                        projectMenuContent
                    }
                    .accessibilityIdentifier(
                        AppAccessibilityIDs.sidebarProjectMoreButton(id: projectIDString)
                    )

                    AppIconButton(
                        systemImage: AppSymbols.plus,
                        tooltip: AppStrings.sidebarProjectNewConversationTooltip,
                        controlSize: .regular,
                        imageScale: .medium
                    ) {
                        viewModel.createNewConversation(in: projectItem.config)
                    }
                    .accessibilityIdentifier(
                        AppAccessibilityIDs.sidebarProjectNewChatButton(id: projectIDString)
                    )
                }
            }
        }
        .frame(height: theme.dimensions.sidebar.rowContentHeight)
        .padding(.horizontal, theme.dimensions.sidebarRowInnerHorizontalPadding)
        .padding(.vertical, theme.dimensions.sidebarRowVerticalPadding)
        .background(
            RoundedRectangle(cornerRadius: theme.dimensions.buttonCornerRadius, style: .continuous)
                .fill(isHovered ? theme.surfaceHover : Color.clear)
        )
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovered = hovering
        }
        .contextMenu {
            projectMenuContent
        }
    }

    // MARK: - Вложенный список разговоров и папка Archived (N) внутри проекта (AC-3)

    private var expandedProjectChildren: some View {
        VStack(alignment: .leading, spacing: theme.dimensions.sidebarSectionContentSpacing) {
            if projectItem.conversations.isEmpty && projectItem.archivedConversations.isEmpty {
                Text(AppStrings.sidebarProjectEmptyConversations)
                    .font(theme.typography.body)
                    .foregroundStyle(theme.textMuted)
                    .frame(height: theme.dimensions.sidebar.rowContentHeight, alignment: .leading)
                    .padding(.horizontal, theme.dimensions.sidebarRowInnerHorizontalPadding)
                    .padding(.vertical, theme.dimensions.sidebarRowVerticalPadding)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier(
                        AppAccessibilityIDs.sidebarProjectEmptyConversations(id: projectIDString)
                    )
            } else {
                ForEach(projectItem.conversations) { conversation in
                    SidebarConversationRowView(
                        item: conversation,
                        viewModel: viewModel
                    )
                }

                SidebarArchivedGroupView(
                    archivedConversations: projectItem.archivedConversations,
                    isExpanded: projectItem.isArchivedExpanded,
                    accessibilityID: AppAccessibilityIDs.sidebarProjectArchivedFolder(id: projectIDString),
                    onToggleExpand: { viewModel.toggleProjectArchivedExpansion(projectID: projectItem.id) },
                    viewModel: viewModel
                )
            }
        }
        .padding(.leading, theme.dimensions.sidebar.projectChildrenLeadingIndent)
    }

    // MARK: - Общее меню действий папки проекта (••• и ПКМ — AC-8, 100% DRY)

    @ViewBuilder
    private var projectMenuContent: some View {
        Button {
            viewModel.copyProjectName(projectItem.config)
        } label: {
            Label(AppStrings.sidebarProjectCopyName, systemImage: AppSymbols.copy)
        }

        Button {
            viewModel.copyProjectPath(projectItem.config)
        } label: {
            Label(AppStrings.sidebarProjectCopyPath, systemImage: AppSymbols.copy)
        }

        Button {
            viewModel.openProjectSettings(projectItem.config)
        } label: {
            Label(AppStrings.sidebarProjectSettings, systemImage: AppSymbols.settings)
        }

        Button {
            viewModel.revealProjectInFinder(projectItem.config)
        } label: {
            Label(AppStrings.sidebarProjectRevealInFinder, systemImage: AppSymbols.revealInFinder)
        }

        Divider()

        Button(role: .destructive) {
            viewModel.deleteProject(id: projectItem.id)
        } label: {
            Label(AppStrings.sidebarProjectDelete, systemImage: AppSymbols.delete)
        }
    }
}
