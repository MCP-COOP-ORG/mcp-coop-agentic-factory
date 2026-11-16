// ABOUTME: FeatureProjects/Projects/ProjectsFolderTreeView.swift
// ROLE: Two-level project folder tree with local search filtering and recent-first sorting.
// BOUNDARIES: Pure SwiftUI view delegating mutations to ProjectsStore via @Environment.
// CONTEXT: Модуль FeatureProjects (Projects) пакета AgenticFactoryKit.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

struct ProjectsFolderTreeView: View {

    let searchQuery: String

    @Environment(ProjectsStore.self) private var projectsStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    @State private var expandedArchivedProjectIDs: Set<UUID> = []

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var sortedFilteredProjects: [ProjectResourceConfig] {
        projectsStore.sortedProjects(matching: searchQuery)
    }

    var body: some View {
        let projects = sortedFilteredProjects
        if projects.isEmpty {
            emptyStateView
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: DSSpacing.xxs) {
                    ForEach(projects) { project in
                        projectSection(for: project)
                    }
                }
                .padding(.horizontal, DSSpacing.xs)
                .padding(.vertical, DSSpacing.sm)
            }
        }
    }

    private var emptyStateView: some View {
        DSEmptyState(
            systemImage: AppSymbols.folder,
            title: AppStrings.Projects.emptyProjectsTitle(manager: languageManager),
            subtitle: AppStrings.Projects.emptyProjectsSubtitle(manager: languageManager),
            actionTitle: AppStrings.Projects.newProjectTooltip(manager: languageManager),
            onAction: {
                Task { await projectsStore.pickAndAddProject() }
            },
            accessibilityID: AppAccessibilityIDs.Projects.emptyState
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func projectSection(for project: ProjectResourceConfig) -> some View {
        let isExpanded = projectsStore.expandedProjectIDs.contains(project.id)
        let activeSessions = filteredSessions(for: project.id, isArchived: false)
        let archivedSessions = filteredSessions(for: project.id, isArchived: true)

        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            DSTreeRow(
                title: project.name,
                subtitle: project.rootDirectoryPath,
                systemImage: AppSymbols.folder,
                indentLevel: 0,
                isExpandable: true,
                isExpanded: isExpanded,
                badgeText: project.isTrusted ? nil : AppStrings.Projects.untrustedBadge(manager: languageManager),
                tone: project.isTrusted ? .neutral : .warning,
                accessibilityID: AppAccessibilityIDs.Projects.projectRow(project.id),
                onToggleExpand: {
                    projectsStore.toggleProjectExpansion(project.id)
                },
                onSelect: {
                    projectsStore.toggleProjectExpansion(project.id)
                }
            ) {
                HStack(spacing: DSSpacing.xxs) {
                    DSIconButton(
                        systemImage: AppSymbols.plus,
                        tooltip: AppStrings.Projects.projectNewConversationTooltip(manager: languageManager),
                        variant: .ghost,
                        size: .compact,
                        accessibilityID: AppAccessibilityIDs.Projects.projectAddSessionButton(project.id)
                    ) {
                        Task { _ = await projectsStore.createProjectSession(projectID: project.id) }
                    }

                    Menu {
                        Button {
                            Task {
                                await projectsStore.setProjectTrusted(
                                    id: project.id,
                                    isTrusted: !project.isTrusted
                                )
                            }
                        } label: {
                            Label(
                                AppStrings.Projects.projectTrustToggle(manager: languageManager),
                                systemImage: AppSymbols.trustToggle
                            )
                        }

                        Divider()

                        Button(role: .destructive) {
                            Task { await projectsStore.removeProject(id: project.id) }
                        } label: {
                            Label(
                                AppStrings.Projects.projectDelete(manager: languageManager),
                                systemImage: AppSymbols.trash
                            )
                        }
                    } label: {
                        Image(systemName: AppSymbols.gripDots)
                            .font(DSTypography.caption)
                            .foregroundStyle(theme.textSecondary)
                            .frame(width: DSControlMetrics.iconSlot, height: DSControlMetrics.iconSlot)
                            .contentShape(.rect)
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .optionalHelp(AppStrings.Projects.projectMoreActionsTooltip(manager: languageManager))
                    .optionalAccessibilityIdentifier(AppAccessibilityIDs.Projects.projectActionsButton(project.id))
                }
            }

            if isExpanded {
                if activeSessions.isEmpty && archivedSessions.isEmpty {
                    Text(AppStrings.Projects.emptyConversations(manager: languageManager))
                        .font(DSTypography.caption)
                        .foregroundStyle(theme.textMuted)
                        .padding(.leading, DSSpacing.xxxl)
                        .padding(.vertical, DSSpacing.xs)
                } else {
                    ForEach(activeSessions) { session in
                        SessionTreeRowView(
                            manifest: session,
                            indentLevel: 1,
                            showPromoteAction: false
                        )
                    }

                    if !archivedSessions.isEmpty {
                        archivedProjectGroup(projectID: project.id, sessions: archivedSessions)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func archivedProjectGroup(projectID: UUID, sessions: [AgentSessionManifest]) -> some View {
        let isArchivedExpanded = expandedArchivedProjectIDs.contains(projectID)
        DSTreeRow(
            title: AppStrings.Projects.archivedFolderTitle(manager: languageManager),
            systemImage: AppSymbols.archive,
            indentLevel: 1,
            isExpandable: true,
            isExpanded: isArchivedExpanded,
            badgeText: "\(sessions.count)",
            tone: .neutral,
            accessibilityID: AppAccessibilityIDs.Projects.projectArchivedToggle(projectID),
            onToggleExpand: {
                toggleArchivedGroup(projectID)
            },
            onSelect: {
                toggleArchivedGroup(projectID)
            }
        )

        if isArchivedExpanded {
            ForEach(sessions) { session in
                SessionTreeRowView(
                    manifest: session,
                    indentLevel: 2,
                    showPromoteAction: false
                )
            }
        }
    }

    private func toggleArchivedGroup(_ projectID: UUID) {
        if expandedArchivedProjectIDs.contains(projectID) {
            expandedArchivedProjectIDs.remove(projectID)
        } else {
            expandedArchivedProjectIDs.insert(projectID)
        }
    }

    private func filteredSessions(for projectID: UUID, isArchived: Bool) -> [AgentSessionManifest] {
        projectsStore.sortedProjectSessions(for: projectID, isArchived: isArchived, matching: searchQuery)
    }
}
