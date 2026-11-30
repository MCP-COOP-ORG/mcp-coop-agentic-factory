// ABOUTME: FeatureProjects/ProjectsCatalogWidget.swift
// ROLE: Корневой виджет левого сайдбара с единой компактной шапкой поиска/действий и переключением вкладок.
// BOUNDARIES: Pure SwiftUI поверх PresentationState и DesignSystem; без боковых отступов и импортов Engine*.
// CONTEXT: Главная точка входа FeatureProjects; монтируется в левый сайдбар WorkbenchShell для навигации по проектам и сессиям.

package import DesignSystem
package import SwiftUI
import Domain
import PresentationState

/// Корневой виджет каталога проектов и разговоров для левой боковой панели `WorkbenchShell`.
package struct ProjectsCatalogWidget: View {
    @Environment(ProjectsStore.self) private var projectsStore
    @Environment(WorkbenchEventDispatcher.self) private var dispatcher: WorkbenchEventDispatcher?
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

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

            switch activeTab {
            case .projects:
                ProjectsFolderTreeView()
            case .conversations:
                ConversationsListView()
            }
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

    private func headerControlsRow(store _: Bindable<ProjectsStore>) -> some View {
        let searchBinding = Binding(
            get: { projectsStore.searchQuery },
            set: { projectsStore.setSearchQuery($0) }
        )
        return HStack(spacing: DSSpacing.md) {
            DSTextField(
                placeholder: AppStrings.Projects.searchPlaceholder(manager: languageManager),
                text: searchBinding,
                isSearch: true,
                accessibilityID: activeTab == .projects
                    ? AppAccessibilityIDs.Projects.projectsSearchField
                    : AppAccessibilityIDs.Projects.conversationsSearchField
            )
            .focused($isSearchFocused)

            HStack(spacing: DSSpacing.md) {
                headerPrimaryActionButton
                headerFilterMenu
            }
        }
    }

    @ViewBuilder
    private var headerPrimaryActionButton: some View {
        if activeTab == .conversations {
            headerActionButton(
                systemImage: AppSymbols.newConversation,
                tooltip: AppStrings.Projects.newConversationTooltip(manager: languageManager),
                accessibilityID: AppAccessibilityIDs.Projects.newConversationButton
            ) {
                if let dispatcher {
                    dispatcher.dispatch(.beginNewChatDraft(projectID: nil))
                } else {
                    projectsStore.beginNewChatDraft(projectID: nil)
                }
            }
        } else {
            headerActionButton(
                systemImage: AppSymbols.newFolder,
                tooltip: AppStrings.Projects.newProjectTooltip(manager: languageManager),
                accessibilityID: AppAccessibilityIDs.Projects.addProjectButton
            ) {
                Task { await projectsStore.pickAndAddProject() }
            }
        }
    }

    private func headerActionButton(
        systemImage: String,
        tooltip: String,
        accessibilityID: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            DSButtonLabel(leadingSymbol: systemImage)
        }
        .buttonStyle(.ds(.bare(
            tone: .neutral,
            size: .m,
            behavior: DSButtonBehavior(tooltip: tooltip)
        )))
        .accessibilityIdentifier(accessibilityID)
    }

    private var headerFilterMenu: some View {
        Menu {
            DSMenuOptionButton(
                title: AppStrings.Projects.filterSortRecent(manager: languageManager),
                isSelected: projectsStore.sortOrder == .recent
            ) {
                projectsStore.setSortOrder(.recent)
            }

            DSMenuOptionButton(
                title: AppStrings.Projects.filterSortName(manager: languageManager),
                isSelected: projectsStore.sortOrder == .name
            ) {
                projectsStore.setSortOrder(.name)
            }

            Divider()

            Button {
                projectsStore.toggleShowArchived()
            } label: {
                Label(
                    projectsStore.showArchived
                        ? AppStrings.Projects.filterHideArchived(manager: languageManager)
                        : AppStrings.Projects.filterShowArchived(manager: languageManager),
                    systemImage: AppSymbols.archive
                )
            }
        } label: {
            DSButtonLabel(leadingSymbol: AppSymbols.actorFilter)
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(.ds(.bare(
            tone: .neutral,
            size: .m,
            behavior: DSButtonBehavior(tooltip: AppStrings.Projects.filterTooltip(manager: languageManager))
        )))
        .accessibilityIdentifier(AppAccessibilityIDs.Projects.filterMenuButton)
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
