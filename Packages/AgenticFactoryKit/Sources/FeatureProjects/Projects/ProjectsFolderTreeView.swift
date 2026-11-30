// ABOUTME: FeatureProjects/Projects/ProjectsFolderTreeView.swift
// ROLE: Компактное дерево проектов с однопроектным аккордеоном и авто-раскрытием при поиске.
// BOUNDARIES: Pure SwiftUI поверх PresentationState и DesignSystem; без боковых отступов и импортов Engine*.
// CONTEXT: Формирует рабочее дерево проектов в ProjectsCatalogWidget, отображая папки проектов и связанные диалоги.

package import PresentationState
import DesignSystem
import Domain
import SwiftUI

/// Компактный список проектов с вложенными разговорами и сохраняемыми архивами.
struct ProjectsFolderTreeView: View {
    @Environment(ProjectsStore.self) private var projectsStore
    @Environment(AppWorkspaceContext.self) private var workspaceContext: AppWorkspaceContext?
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    var body: some View {
        let projects = projectsStore.filteredProjects

        if projects.isEmpty {
            DSEmptyState(
                systemImage: AppSymbols.folder,
                title: AppStrings.Projects.emptyProjectsTitle(manager: languageManager),
                subtitle: AppStrings.Projects.emptyProjectsSubtitle(manager: languageManager),
                accessibilityID: AppAccessibilityIDs.Projects.emptyState
            )
        } else {
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: DSSpacing.xxs) {
                    ForEach(projects) { project in
                        projectSection(project)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .animation(DSAnimation.listReorder, value: projects.map(\.id))
                .animation(DSAnimation.panelSpring, value: projectsStore.activeProjectID)
                .animation(DSAnimation.panelSpring, value: projectsStore.isActiveProjectExpanded)
                .animation(DSAnimation.panelSpring, value: projectsStore.expandedProjectID)
                .animation(DSAnimation.panelSpring, value: projectsStore.expandedArchivedProjectIDs)
            }
            .scrollBounceBehavior(.basedOnSize)
            .compositingGroup()
            .clipShape(Rectangle())
        }
    }

    private func projectSection(_ project: ProjectResourceConfig) -> some View {
        let isExpanded = projectsStore.isProjectExpanded(project.id)
        let isActiveProject = projectsStore.activeProjectID == project.id

        return VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            CompactProjectRowView(
                project: project,
                isExpanded: isExpanded,
                isActiveProject: isActiveProject
            )

            if isExpanded {
                expandedProjectContent(for: project)
            }
        }
    }

    private func expandedProjectContent(for project: ProjectResourceConfig) -> some View {
        let activeSessions = projectsStore.activeSessions(forProjectID: project.id)
        let archivedSessions = projectsStore.archivedSessions(forProjectID: project.id)
        let showsArchivedGroup = !archivedSessions.isEmpty
            && (projectsStore.showArchived || projectsStore.isSearchActive)
        let selectedSessionID = workspaceContext?.selectedSessionID ?? projectsStore.selectedSessionID
        let runningSessionIDs = workspaceContext?.runningSessionIDs ?? projectsStore.runningSessionIDs

        return VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            if activeSessions.isEmpty, !showsArchivedGroup {
                Text(AppStrings.Projects.emptyConversations(manager: languageManager))
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textMuted)
                    .padding(.leading, SidebarRowMetrics.emptyNestedIndent)
                    .padding(.vertical, DSSpacing.xxs)
            } else {
                LazyVStack(alignment: .leading, spacing: DSSpacing.xxs) {
                    ForEach(activeSessions) { session in
                        SessionTreeRowView(
                            session: session,
                            projectName: project.name,
                            leadingIndent: SidebarRowMetrics.nestedIndent,
                            isSelected: selectedSessionID == session.sessionID,
                            isRunning: runningSessionIDs.contains(session.sessionID)
                        )
                        .equatable()
                    }
                }
                .animation(DSAnimation.listReorder, value: activeSessions.map(\.sessionID))

                if showsArchivedGroup {
                    ArchivedSessionsDisclosureSection(
                        sessions: archivedSessions,
                        projectName: project.name,
                        isExpanded: projectsStore.isProjectArchivedExpanded(project.id),
                        headerLeadingPadding: SidebarRowMetrics.nestedIndent,
                        rowLeadingIndent: SidebarRowMetrics.archivedRowIndent,
                        showsLeadingIcon: false,
                        toggleAccessibilityID: AppAccessibilityIDs.Projects.projectArchivedToggle(project.id)
                    ) {
                        withAnimation(DSAnimation.panelSpring) {
                            projectsStore.toggleProjectArchivedExpansion(project.id)
                        }
                    }
                }
            }
        }
        .clipped()
        // Безопасно: AnyTransition.scale в Swift 6.4 требует явной аннотации unsafe.
        .transition(unsafe .opacity.combined(with: .scale(
            scale: SidebarRowMetrics.collapseScale,
            anchor: .top
        )))
    }
}
