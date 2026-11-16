// ABOUTME: FeatureProjects/Projects/ProjectsFolderTreeView.swift
// ROLE: Two-level project folder tree with local search filtering and recent-first sorting.
// BOUNDARIES: Pure SwiftUI view delegating mutations to ProjectsStore via @Environment.
// CONTEXT: spec/swift6-modular-architecture-sdd.md

import DesignSystem
import Domain
import PresentationState
import SwiftUI

struct ProjectsFolderTreeView: View {
    private enum Symbols {
        static let archive = "archivebox"
        static let ellipsis = "ellipsis"
        static let trash = "trash"
        static let trustToggle = "checkmark.shield"
    }

    let searchQuery: String

    @Environment(ProjectsStore.self) private var projectsStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    @State private var expandedArchivedProjectIDs: Set<UUID> = []

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var trimmedNeedle: String? {
        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private var sortedFilteredProjects: [ProjectResourceConfig] {
        let latestSessionDateByProject = Dictionary(
            grouping: projectsStore.sessions.compactMap { session -> (UUID, Date)? in
                guard let projectID = session.projectID else { return nil }
                return (projectID, session.updatedAt)
            },
            by: \.0
        ).compactMapValues { pairs in
            pairs.map(\.1).max()
        }

        let matching = projectsStore.projects.filter { project in
            guard let needle = trimmedNeedle else { return true }
            if project.name.localizedStandardContains(needle)
                || project.rootDirectoryPath.localizedStandardContains(needle)
            {
                return true
            }
            return projectsStore.sessions.contains { session in
                session.projectID == project.id && session.title.localizedStandardContains(needle)
            }
        }

        return matching.sorted { lhs, rhs in
            let lhsDate = latestSessionDateByProject[lhs.id] ?? lhs.updatedAt
            let rhsDate = latestSessionDateByProject[rhs.id] ?? rhs.updatedAt
            if lhsDate != rhsDate {
                return lhsDate > rhsDate
            }
            let nameOrder = lhs.name.localizedCaseInsensitiveCompare(rhs.name)
            if nameOrder != .orderedSame {
                return nameOrder == .orderedAscending
            }
            return lhs.id.uuidString < rhs.id.uuidString
        }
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
                                systemImage: Symbols.trustToggle
                            )
                        }

                        Divider()

                        Button(role: .destructive) {
                            Task { await projectsStore.removeProject(id: project.id) }
                        } label: {
                            Label(
                                AppStrings.Projects.projectDelete(manager: languageManager),
                                systemImage: Symbols.trash
                            )
                        }
                    } label: {
                        Image(systemName: Symbols.ellipsis)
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
            systemImage: Symbols.archive,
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
        projectsStore.sessions
            .filter { session in
                guard session.projectID == projectID, session.isArchived == isArchived else {
                    return false
                }
                guard let needle = trimmedNeedle else { return true }
                return session.title.localizedStandardContains(needle)
            }
            .sorted { lhs, rhs in
                if lhs.updatedAt != rhs.updatedAt {
                    return lhs.updatedAt > rhs.updatedAt
                }
                return lhs.sessionID.uuidString < rhs.sessionID.uuidString
            }
    }
}
