// ABOUTME: FeatureProjects/ProjectsCatalogWidget.swift
// ROLE: Корневой виджет левого сайдбара с единой компактной шапкой поиска/действий и переключением вкладок.
// BOUNDARIES: Pure SwiftUI поверх PresentationState и DesignSystem; без боковых отступов и импортов Engine*.
// CONTEXT: Модуль FeatureProjects пакета AgenticFactoryKit.

package import DesignSystem
import Domain
import PresentationState
package import SwiftUI

/// Корневой виджет каталога проектов и разговоров для левой боковой панели `WorkbenchShell`.
package struct ProjectsCatalogWidget: View {
    @Environment(ProjectsStore.self) private var projectsStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    private let activeTab: WorkbenchLeadingSidebarTab

    @FocusState private var isSearchFocused: Bool
    @State private var searchCommandHandler = SidebarSearchCommandHandler()

    package init(activeTab: WorkbenchLeadingSidebarTab) {
        self.activeTab = activeTab
    }

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    package var body: some View {
        @Bindable var store = projectsStore

        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            headerControlsRow(store: $store)

            if let errorMessage = projectsStore.lastErrorMessage {
                DSBanner(
                    tone: .danger,
                    title: AppStrings.Projects.errorBannerTitle(manager: languageManager),
                    message: errorMessage,
                    accessibilityID: AppAccessibilityIDs.Projects.errorBanner,
                    onDismiss: { projectsStore.dismissError() }
                )
            }

            ScrollView(.vertical) {
                switch activeTab {
                case .projects:
                    ProjectsFolderTreeView()
                case .conversations:
                    ConversationsListView()
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .compositingGroup()
            .clipShape(Rectangle())
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear {
            searchCommandHandler.onFocus = { isSearchFocused = true }
            searchCommandHandler.onUnfocus = { isSearchFocused = false }
        }
        .focusedSceneValue(\.navigationSearchHandler, searchCommandHandler)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.Projects.root)
    }

    private func headerControlsRow(store: Bindable<ProjectsStore>) -> some View {
        HStack(spacing: DSSpacing.xs) {
            DSTextField(
                placeholder: AppStrings.Projects.searchPlaceholder(manager: languageManager),
                text: store.searchQuery,
                isSearch: true,
                accessibilityID: activeTab == .projects
                    ? AppAccessibilityIDs.Projects.projectsSearchField
                    : AppAccessibilityIDs.Projects.conversationsSearchField
            )
            .focused($isSearchFocused)

            if activeTab == .conversations {
                DSIconButton(
                    systemImage: AppSymbols.newConversation,
                    tooltip: AppStrings.Projects.newConversationTooltip(manager: languageManager),
                    variant: .chromeless,
                    iconSize: DSControlMetrics.barIconSize,
                    accessibilityID: AppAccessibilityIDs.Projects.newConversationButton
                ) {
                    Task { await projectsStore.createScratchSession() }
                }
            } else {
                DSIconButton(
                    systemImage: AppSymbols.newFolder,
                    tooltip: AppStrings.Projects.newProjectTooltip(manager: languageManager),
                    variant: .chromeless,
                    iconSize: DSControlMetrics.barIconSize,
                    accessibilityID: AppAccessibilityIDs.Projects.addProjectButton
                ) {
                    Task { await projectsStore.pickAndAddProject() }
                }
            }

            DSIconMenuButton(
                systemImage: AppSymbols.actorFilter,
                tooltip: AppStrings.Projects.filterTooltip(manager: languageManager),
                variant: .chromeless,
                iconSize: DSControlMetrics.barIconSize,
                accessibilityID: AppAccessibilityIDs.Projects.filterMenuButton
            ) {
                Button {
                    projectsStore.sortOrder = .recent
                } label: {
                    Label {
                        Text(AppStrings.Projects.filterSortRecent(manager: languageManager))
                    } icon: {
                        if projectsStore.sortOrder == .recent {
                            Image(systemName: AppSymbols.checkmark)
                        }
                    }
                }

                Button {
                    projectsStore.sortOrder = .name
                } label: {
                    Label {
                        Text(AppStrings.Projects.filterSortName(manager: languageManager))
                    } icon: {
                        if projectsStore.sortOrder == .name {
                            Image(systemName: AppSymbols.checkmark)
                        }
                    }
                }

                Divider()

                Button {
                    projectsStore.showArchived.toggle()
                } label: {
                    Label(
                        projectsStore.showArchived
                            ? AppStrings.Projects.filterHideArchived(manager: languageManager)
                            : AppStrings.Projects.filterShowArchived(manager: languageManager),
                        systemImage: AppSymbols.archive
                    )
                }
            }
        }
    }
}

private final class SidebarSearchCommandHandler: NavigationSearchCommandHandling {
    var onFocus: (() -> Void)?
    var onUnfocus: (() -> Void)?

    func focusSearch() {
        onFocus?()
    }

    func unfocusSearch() {
        onUnfocus?()
    }
}

#Preview("ProjectsCatalogWidget — Projects & Conversations") {
    HStack(spacing: DSSpacing.md) {
        ProjectsCatalogWidget(activeTab: .projects)
            .frame(width: 256, height: 420)
        ProjectsCatalogWidget(activeTab: .conversations)
            .frame(width: 256, height: 420)
    }
    .padding()
    .background(ThemePalette.warmGraphite.surfaceContent)
    .environment(ProjectsStore.previewMock())
    .environment(ModalRouter.previewMock())
    .environment(LanguageManager.shared)
    .environment(\.theme, ThemePalette.warmGraphite)
}
