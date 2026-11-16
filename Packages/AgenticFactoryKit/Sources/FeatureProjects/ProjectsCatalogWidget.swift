// ABOUTME: FeatureProjects/ProjectsCatalogWidget.swift
// ROLE: Position-independent workbench widget hosting the Projects and Conversations tabs.
// BOUNDARIES: Pure SwiftUI view reading ProjectsStore via @Environment; zero business logic or I/O.
// CONTEXT: Модуль FeatureProjects пакета AgenticFactoryKit.

package import DesignSystem
package import SwiftUI
import PresentationState

package struct ProjectsCatalogWidget: View {
    private enum LayoutTokens {
        static let headerDividerThickness: CGFloat = 2
    }

    private let activeTab: WorkbenchLeadingSidebarTab

    @Environment(ProjectsStore.self) private var projectsStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    @State private var projectsSearchQuery = ""
    @State private var conversationsSearchQuery = ""

    package init(activeTab: WorkbenchLeadingSidebarTab) {
        self.activeTab = activeTab
    }

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var activeSearchBinding: Binding<String> {
        switch activeTab {
        case .projects:
            return $projectsSearchQuery
        case .conversations:
            return $conversationsSearchQuery
        }
    }

    private var activeSearchAccessibilityID: String {
        switch activeTab {
        case .projects:
            return AppAccessibilityIDs.Projects.projectsSearchField
        case .conversations:
            return AppAccessibilityIDs.Projects.conversationsSearchField
        }
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerControlsRow
            Rectangle()
                .fill(theme.borderSubtle)
                .frame(height: LayoutTokens.headerDividerThickness)
                .optionalAccessibilityIdentifier(AppAccessibilityIDs.Projects.headerDivider)

            if let errorMessage = projectsStore.lastErrorMessage {
                DSBanner(
                    tone: .danger,
                    leadingSymbol: AppSymbols.statusError,
                    title: AppStrings.Projects.errorBannerTitle(manager: languageManager),
                    message: errorMessage,
                    accessibilityID: AppAccessibilityIDs.Projects.errorBanner,
                    onDismiss: {
                        projectsStore.dismissError()
                    }
                )
                .padding(.horizontal, DSSpacing.sm)
                .padding(.top, DSSpacing.sm)
            }

            tabContent
        }
        .optionalAccessibilityIdentifier(AppAccessibilityIDs.Projects.root)
    }

    private var headerControlsRow: some View {
        HStack(spacing: DSSpacing.sm) {
            addActionButton
            DSTextField(
                placeholder: AppStrings.Projects.searchPlaceholder(manager: languageManager),
                text: activeSearchBinding,
                isSearch: true,
                clearTooltip: AppStrings.Projects.searchClearTooltip(manager: languageManager),
                accessibilityID: activeSearchAccessibilityID
            )
        }
        .padding(.horizontal, DSSpacing.sm)
        .padding(.vertical, DSSpacing.sm)
    }

    private var addActionButton: some View {
        DSIconButton(
            systemImage: AppSymbols.plus,
            tooltip: activeTab == .projects
                ? AppStrings.Projects.newProjectTooltip(manager: languageManager)
                : AppStrings.Projects.newConversationTooltip(manager: languageManager),
            variant: .outlined,
            size: .regular,
            accessibilityID: activeTab == .projects
                ? AppAccessibilityIDs.Projects.addProjectButton
                : AppAccessibilityIDs.Projects.newConversationButton
        ) {
            Task {
                switch activeTab {
                case .projects:
                    await projectsStore.pickAndAddProject()
                case .conversations:
                    _ = await projectsStore.createScratchSession()
                }
            }
        }
    }

    @ViewBuilder
    private var tabContent: some View {
        switch activeTab {
        case .projects:
            ProjectsFolderTreeView(searchQuery: projectsSearchQuery)
        case .conversations:
            ConversationsListView(searchQuery: conversationsSearchQuery)
        }
    }
}

#Preview("Projects Tab") {
    ProjectsCatalogWidget(activeTab: .projects)
        .environment(ProjectsStore.previewMock())
        .environment(LanguageManager.shared)
        .frame(width: 280, height: 520)
}

#Preview("Conversations Tab") {
    ProjectsCatalogWidget(activeTab: .conversations)
        .environment(ProjectsStore.previewMock())
        .environment(LanguageManager.shared)
        .frame(width: 280, height: 520)
}
