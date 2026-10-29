//
//  SidebarView.swift
//  MCP Coop: Agentic Factory
//  Features/Sidebar/Views
//  Главный контейнер боковой панели с поддержкой Expanded (300pt) и Mini-Rail (52pt)
//

import SwiftUI

/// Боковая панель навигации.
/// Поддерживает два режима:
/// 1. `.expanded` (300pt) — строго унифицированная сетка с единым горизонтальным отступом `sidebarHorizontalPadding`
///    и одинаковым вертикальным шагом `sidebarBlockSpacing` между `New Conversation`, `Search`, `Projects` и `Conversations`.
/// 2. `.compact` (52pt) — узкая полоска, где остаются только иконки с тултипами, включая настройки внизу.
struct SidebarView: View {
    @Bindable var viewModel: SidebarViewModel
    let onOpenSettings: () -> Void

    @Environment(\.theme) private var theme
    /// Компенсация упругого скролла вверх (`overscroll > 0`), чтобы секции не уезжали под капсулу `Search`.
    @State private var upwardOverscrollOffset: CGFloat = .zero

    /// Вычисляемая ширина сайдбара на основе дизайн-токенов темы (300pt или 52pt).
    private var currentWidth: CGFloat {
        viewModel.mode.isCompact
            ? theme.dimensions.sidebarCompactWidth
            : theme.dimensions.sidebarIdealWidth
    }

    var body: some View {
        ZStack {
            // Клик по свободному фону сайдбара (вне ScrollView) снимает фокус с инпута поиска
            theme.surfaceSidebar
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture {
                    viewModel.unfocusSearch()
                }

            VStack(spacing: 0) {
                if viewModel.mode.isCompact {
                    compactMiniRailContent
                } else {
                    expandedSidebarContent
                }

                // Горизонтальный разделитель над футером настроек
                AppDivider(.horizontal)

                // Нижний футер с адаптивной кнопкой Settings
                footerToolbar
            }
        }
        .frame(width: currentWidth)
    }

    // MARK: - Expanded Mode (Полный сайдбар 300pt)

    /// Контент развёрнутого сайдбара:
    /// Все 4 элемента (`New Conversation`, `Search`, `Projects`, `Conversations`) выровнены по единым краям
    /// (`sidebarHorizontalPadding` + `sidebarRowInnerHorizontalPadding`) и разделены одинаковым вертикальным шагом `sidebarBlockSpacing`.
    private var expandedSidebarContent: some View {
        VStack(alignment: .leading, spacing: theme.dimensions.sidebarBlockSpacing) {
            SidebarTopBarView(viewModel: viewModel)
                .padding(.horizontal, theme.dimensions.sidebarHorizontalPadding)
                .padding(.top, theme.dimensions.sidebarTopPadding)

            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: theme.dimensions.sidebarBlockSpacing) {
                    // Секция Projects
                    VStack(alignment: .leading, spacing: theme.dimensions.sidebarSectionContentSpacing) {
                        SidebarSectionHeader(
                            title: SidebarSectionKind.projects.title,
                            isExpanded: $viewModel.isProjectsExpanded,
                            onHeaderTap: viewModel.unfocusSearch
                        ) {
                            AppIconButton(
                                systemImage: AppSymbols.filter,
                                tooltip: AppStrings.filterProjectsTooltip,
                                controlSize: .small,
                                imageScale: .medium,
                                action: viewModel.toggleProjectFilter
                            )

                            AppIconButton(
                                systemImage: AppSymbols.newFolder,
                                tooltip: AppStrings.newProjectTooltip,
                                controlSize: .small,
                                imageScale: .medium,
                                action: viewModel.createNewProject
                            )
                        }
                        .accessibilityIdentifier(AppAccessibilityIDs.projectsSectionHeader)

                        if viewModel.isProjectsExpanded {
                            EmptyView()
                        }
                    }

                    // Секция Conversations
                    VStack(alignment: .leading, spacing: theme.dimensions.sidebarSectionContentSpacing) {
                        SidebarSectionHeader(
                            title: SidebarSectionKind.conversations.title,
                            isExpanded: $viewModel.isConversationsExpanded,
                            onHeaderTap: viewModel.unfocusSearch
                        ) {
                            AppIconButton(
                                systemImage: AppSymbols.plus,
                                tooltip: AppStrings.newConversationTooltip,
                                controlSize: .small,
                                imageScale: .medium,
                                action: viewModel.createNewConversation
                            )
                        }
                        .accessibilityIdentifier(AppAccessibilityIDs.conversationsSectionHeader)

                        if viewModel.isConversationsExpanded {
                            EmptyView()
                        }
                    }
                }
                .padding(.horizontal, theme.dimensions.sidebarHorizontalPadding)
                .padding(.bottom, theme.dimensions.sidebarBlockSpacing)
                .offset(y: upwardOverscrollOffset)
            }
            .scrollBounceBehavior(.basedOnSize, axes: .vertical)
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                let maxScrollOffset = max(0, geometry.contentSize.height - geometry.containerSize.height)
                return max(0, geometry.contentOffset.y - maxScrollOffset)
            } action: { _, newOverscroll in
                upwardOverscrollOffset = newOverscroll
            }
            .clipped()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .onTapGesture {
                viewModel.unfocusSearch()
            }
        }
    }

    // MARK: - Compact Mode (Узкая полоска с иконками 52pt)

    /// Контент свёрнутой полоски: кнопки быстрого доступа и иконки секций в едином минималистичном стиле.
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

            // Компактный разделитель между действиями и секциями
            AppDivider(.horizontal, length: theme.dimensions.compactRailDividerWidth)
                .padding(.vertical, theme.dimensions.compactRailDividerVerticalPadding)

            // Иконки секций Projects и Conversations со стандартным масштабом .large
            ForEach(SidebarSectionKind.allCases) { section in
                AppIconButton(
                    systemImage: section.systemImage,
                    tooltip: section.tooltip,
                    controlSize: .large,
                    imageScale: .large,
                    action: {
                        viewModel.expandAndShowSection(section)
                    }
                )
            }

            Spacer(minLength: 0)
        }
        .padding(.top, theme.dimensions.sidebarTopPadding)
        .frame(maxWidth: .infinity)
    }

    // MARK: - Footer Toolbar

    /// Нижняя панель с кнопкой настроек (выровнена по тому же `theme.dimensions.sidebarHorizontalPadding`).
    private var footerToolbar: some View {
        HStack {
            if viewModel.mode.isCompact {
                Spacer(minLength: 0)
                SidebarActionRowButton(
                    title: AppStrings.settingsTitle,
                    systemImage: AppSymbols.settings,
                    tooltip: AppStrings.settingsTooltip,
                    isCompact: true,
                    action: onOpenSettings
                )
                .accessibilityIdentifier(AppAccessibilityIDs.settingsButton)
                .keyboardShortcut(AppShortcuts.settingsKey, modifiers: .command)
                Spacer(minLength: 0)
            } else {
                SidebarActionRowButton(
                    title: AppStrings.settingsTitle,
                    systemImage: AppSymbols.settings,
                    tooltip: AppStrings.settingsTooltip,
                    isCompact: false,
                    action: onOpenSettings
                )
                .accessibilityIdentifier(AppAccessibilityIDs.settingsButton)
                .keyboardShortcut(AppShortcuts.settingsKey, modifiers: .command)
            }
        }
        .padding(.horizontal, viewModel.mode.isCompact ? 0 : theme.dimensions.sidebarHorizontalPadding)
        .padding(.vertical, theme.dimensions.sidebarFooterVerticalPadding)
    }
}

#Preview("Expanded Sidebar (300pt)") {
    let theme = WarmGraphiteTheme()
    return SidebarView(viewModel: SidebarViewModel(), onOpenSettings: {})
        .appTheme(theme)
        .frame(height: theme.dimensions.previewSidebarHeight)
}

#Preview("Compact Mini-Rail (52pt)") {
    let theme = WarmGraphiteTheme()
    let vm = SidebarViewModel()
    vm.mode = .compact
    return SidebarView(viewModel: vm, onOpenSettings: {})
        .appTheme(theme)
        .frame(height: theme.dimensions.previewSidebarHeight)
}
