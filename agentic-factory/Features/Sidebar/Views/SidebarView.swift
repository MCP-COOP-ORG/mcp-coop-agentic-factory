//
//  SidebarView.swift
//  MCP Coop: Agentic Factory
//  Features/Sidebar/Views
//  Главный контейнер боковой панели с поддержкой Expanded (300pt), Mini-Rail (52pt), двухуровневого дерева Projects, списка Conversations и свёрнутой по умолчанию папки Archived (N) (AC-1..AC-10)
//  Навигация для ИИ (Related Files):
//  - Стейт-машина сайдбара: Features/Sidebar/ViewModels/SidebarViewModel.swift
//  - Строка папки проекта: Features/Sidebar/Components/SidebarProjectRowView.swift
//  - Строка разговора и папка архива: Features/Sidebar/Components/SidebarConversationRowView.swift, Features/Sidebar/Components/SidebarArchivedGroupView.swift
//  - Заголовок секции: Features/Sidebar/Components/SidebarSectionHeader.swift
//

import SwiftUI

/// Боковая панель навигации (`Expanded 300pt` и `Mini-Rail 52pt`).
struct SidebarView: View {
    @Bindable var viewModel: SidebarViewModel
    let onOpenSettings: () -> Void

    @Environment(\.theme) private var theme
    @State private var upwardOverscrollOffset: CGFloat = .zero

    private var currentWidth: CGFloat {
        viewModel.mode.isCompact
            ? theme.dimensions.sidebarCompactWidth
            : theme.dimensions.sidebarIdealWidth
    }

    var body: some View {
        ZStack {
            theme.surfaceSidebar
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture(perform: viewModel.unfocusSearch)

            VStack(spacing: .zero) {
                if viewModel.mode.isCompact {
                    compactMiniRailContent
                } else {
                    expandedSidebarContent
                }

                AppDivider(.horizontal)
                footerToolbar
            }
        }
        .frame(width: currentWidth)
    }

    // MARK: - Expanded Mode (Полный сайдбар 300pt)

    private var expandedSidebarContent: some View {
        VStack(alignment: .leading, spacing: theme.dimensions.sidebarBlockSpacing) {
            SidebarTopBarView(viewModel: viewModel)
                .padding(.horizontal, theme.dimensions.sidebarHorizontalPadding)
                .padding(.top, theme.dimensions.sidebarTopPadding)

            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: theme.dimensions.sidebarBlockSpacing) {
                    projectsSectionView
                    conversationsSectionView
                }
                .padding(.horizontal, theme.dimensions.sidebarHorizontalPadding)
                .padding(.bottom, theme.dimensions.sidebarBlockSpacing)
                .offset(y: upwardOverscrollOffset)
            }
            .scrollBounceBehavior(.basedOnSize, axes: .vertical)
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                let maxScrollOffset = max(.zero, geometry.contentSize.height - geometry.containerSize.height)
                return max(.zero, geometry.contentOffset.y - maxScrollOffset)
            } action: { _, newOverscroll in
                upwardOverscrollOffset = newOverscroll
            }
            .clipped()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .onTapGesture(perform: viewModel.unfocusSearch)
        }
    }

    private var projectsSectionView: some View {
        VStack(alignment: .leading, spacing: theme.dimensions.sidebarSectionContentSpacing) {
            SidebarSectionHeader(
                title: SidebarSectionKind.projects.title,
                isExpanded: $viewModel.isProjectsExpanded,
                headerAccessibilityID: AppAccessibilityIDs.projectsSectionHeader,
                onHeaderTap: viewModel.unfocusSearch
            ) {
                AppIconMenu(
                    systemImage: AppSymbols.filter,
                    tooltip: AppStrings.filterProjectsTooltip,
                    controlSize: .regular,
                    imageScale: .medium,
                    isActive: viewModel.projectFilterState.showArchived
                ) {
                    ForEach(SidebarProjectSortOrder.allCases) { sortOrder in
                        Button {
                            viewModel.selectProjectSortOrder(sortOrder)
                        } label: {
                            if viewModel.projectFilterState.sortOrder == sortOrder {
                                Label(sortOrder.title, systemImage: AppSymbols.checkmark)
                            } else {
                                Text(sortOrder.title)
                            }
                        }
                    }
                    Divider()
                    Button(action: viewModel.toggleShowArchived) {
                        if viewModel.projectFilterState.showArchived {
                            Label(AppStrings.sidebarFilterShowArchived, systemImage: AppSymbols.checkmark)
                        } else {
                            Text(AppStrings.sidebarFilterShowArchived)
                        }
                    }
                }
                .accessibilityIdentifier(AppAccessibilityIDs.projectsFilterButton)

                AppIconButton(
                    systemImage: AppSymbols.newFolder,
                    tooltip: AppStrings.newProjectTooltip,
                    controlSize: .regular,
                    imageScale: .medium,
                    action: viewModel.createNewProject
                )
                .accessibilityIdentifier(AppAccessibilityIDs.newProjectButton)
            }

            if viewModel.isProjectsExpanded {
                ForEach(viewModel.filteredProjectItems) { projectItem in
                    SidebarProjectRowView(projectItem: projectItem, viewModel: viewModel)
                }
            }
        }
    }

    private var conversationsSectionView: some View {
        VStack(alignment: .leading, spacing: theme.dimensions.sidebarSectionContentSpacing) {
            SidebarSectionHeader(
                title: SidebarSectionKind.conversations.title,
                isExpanded: $viewModel.isConversationsExpanded,
                headerAccessibilityID: AppAccessibilityIDs.conversationsSectionHeader,
                onHeaderTap: viewModel.unfocusSearch
            ) {
                AppIconButton(
                    systemImage: AppSymbols.plus,
                    tooltip: AppStrings.newConversationTooltip,
                    controlSize: .regular,
                    imageScale: .medium,
                    action: viewModel.createNewConversation
                )
                .accessibilityIdentifier(AppAccessibilityIDs.sectionConversationsNewButton)
            }

            if viewModel.isConversationsExpanded {
                ForEach(viewModel.filteredStandaloneConversations) { conversation in
                    SidebarConversationRowView(item: conversation, viewModel: viewModel)
                }

                SidebarArchivedGroupView(
                    archivedConversations: viewModel.filteredArchivedStandaloneConversations,
                    isExpanded: viewModel.isEffectiveStandaloneArchivedExpanded,
                    accessibilityID: AppAccessibilityIDs.standaloneArchivedFolderButton,
                    onToggleExpand: viewModel.toggleStandaloneArchivedExpansion,
                    viewModel: viewModel
                )
            }
        }
    }

    // MARK: - Compact Mode & Footer (52pt Mini-Rail)

    private var compactMiniRailContent: some View {
        VStack(spacing: theme.dimensions.compactRailItemSpacing) {
            SidebarActionRowButton(
                title: AppStrings.newConversationTitle,
                systemImage: AppSymbols.newConversation,
                tooltip: AppStrings.newConversationTooltip,
                isCompact: true,
                action: viewModel.createNewConversation
            )
            .accessibilityIdentifier(AppAccessibilityIDs.newConversationButton)
            .keyboardShortcut(AppShortcuts.newConversationKey, modifiers: .command)

            AppIconButton(
                systemImage: AppSymbols.search,
                tooltip: AppStrings.searchTooltip,
                variant: .minimal,
                controlSize: .large,
                imageScale: .large,
                action: viewModel.focusSearch
            )
            .accessibilityIdentifier(AppAccessibilityIDs.compactSearchButton)
            .keyboardShortcut(AppShortcuts.searchKey, modifiers: .command)

            AppDivider(.horizontal, length: theme.dimensions.compactRailDividerWidth)
                .padding(.vertical, theme.dimensions.compactRailDividerVerticalPadding)

            ForEach(SidebarSectionKind.allCases) { section in
                AppIconButton(
                    systemImage: section.systemImage,
                    tooltip: section.tooltip,
                    controlSize: .large,
                    imageScale: .large,
                    action: { viewModel.expandAndShowSection(section) }
                )
            }

            Spacer(minLength: .zero)
        }
        .padding(.top, theme.dimensions.sidebarTopPadding)
        .frame(maxWidth: .infinity)
    }

    private var footerToolbar: some View {
        SidebarActionRowButton(
            title: AppStrings.settingsTitle,
            systemImage: AppSymbols.settings,
            tooltip: AppStrings.settingsTooltip,
            isCompact: viewModel.mode.isCompact,
            action: onOpenSettings
        )
        .accessibilityIdentifier(AppAccessibilityIDs.settingsButton)
        .keyboardShortcut(AppShortcuts.settingsKey, modifiers: .command)
        .frame(maxWidth: .infinity, alignment: viewModel.mode.isCompact ? .center : .leading)
        .padding(.horizontal, viewModel.mode.isCompact ? .zero : theme.dimensions.sidebarHorizontalPadding)
        .padding(.vertical, theme.dimensions.sidebarFooterVerticalPadding)
    }
}
