//
//  SidebarCatalogBuilder.swift
//  MCP Coop: Agentic Factory
//  Features/Sidebar/Models
//  Чистый построитель двухуровневого дерева Projects, списка автономных Conversations и свёрнутых по умолчанию папок Archived (N) с реактивным поиском (⌘F) и сортировкой (AC-3, AC-9, SRP / 100% DRY)
//  Навигация для ИИ (Related Files):
//  - Модели элементов сайдбара: Features/Sidebar/Models/SidebarItemModels.swift
//  - Стейт-машина сайдбара: Features/Sidebar/ViewModels/SidebarViewModel.swift
//

import Foundation

/// Результат построения каталога `Sidebar` (`Projects` + активные и архивные `Conversations`).
public struct SidebarBuiltCatalog: Equatable, Sendable {
    public let projectItems: [SidebarProjectItem]
    public let standaloneConversations: [SidebarConversationItem]
    public let archivedStandaloneConversations: [SidebarConversationItem]
    public let isStandaloneArchivedExpanded: Bool
}

/// Чистый `@MainActor` построитель представления каталога `Sidebar` (`Projects` + `Conversations`).
@MainActor
public enum SidebarCatalogBuilder {
    public static func buildCatalog(
        projects: [ProjectResourceConfig],
        manifests: [AgentSessionManifest],
        activeSessionID: UUID?,
        expandedProjectIDs: Set<UUID>,
        expandedArchivedProjectIDs: Set<UUID> = [],
        isStandaloneArchivedExpanded: Bool = false,
        filterState: SidebarProjectFilterState,
        searchQuery: String,
        referenceDate: Date = Date()
    ) -> SidebarBuiltCatalog {
        let normalizedQuery = searchQuery.trimmedNonEmpty?.lowercased()

        var manifestsByProjectID: [UUID: [AgentSessionManifest]] = [:]
        var unassignedManifests: [AgentSessionManifest] = []

        for manifest in manifests {
            if let matchedProject = matchingProject(for: manifest, in: projects) {
                manifestsByProjectID[matchedProject.id, default: []].append(manifest)
            } else {
                unassignedManifests.append(manifest)
            }
        }

        let sortedProjects = sortProjects(
            projects,
            manifestsByProjectID: manifestsByProjectID,
            sortOrder: filterState.sortOrder
        )

        var builtProjects: [SidebarProjectItem] = []
        for project in sortedProjects {
            let projectManifests = sortManifests(manifestsByProjectID[project.id] ?? [])
            let allProjectItems = projectManifests.map { manifest in
                makeConversationItem(
                    from: manifest,
                    project: project,
                    activeSessionID: activeSessionID,
                    referenceDate: referenceDate
                )
            }
            let activeNested = allProjectItems.filter { !$0.isArchived }
            let archivedNested = allProjectItems.filter(\.isArchived)

            if let query = normalizedQuery {
                let projectMatchesDirectly = project.name.lowercased().contains(query)
                    || project.rootDirectoryPath.lowercased().contains(query)
                let matchingActive = activeNested.filter { $0.title.lowercased().contains(query) }
                let matchingArchived = archivedNested.filter { $0.title.lowercased().contains(query) }

                guard projectMatchesDirectly || !matchingActive.isEmpty || !matchingArchived.isEmpty else {
                    continue
                }

                let displayedActive = projectMatchesDirectly && matchingActive.isEmpty ? activeNested : matchingActive
                let displayedArchived = projectMatchesDirectly && matchingArchived.isEmpty ? archivedNested : matchingArchived
                let shouldExpandProject = !matchingActive.isEmpty || !matchingArchived.isEmpty || expandedProjectIDs.contains(project.id)
                let shouldExpandArchive = !matchingArchived.isEmpty || filterState.showArchived || expandedArchivedProjectIDs.contains(project.id)

                builtProjects.append(
                    SidebarProjectItem(
                        config: project,
                        isExpanded: shouldExpandProject,
                        conversations: displayedActive,
                        archivedConversations: displayedArchived,
                        isArchivedExpanded: shouldExpandArchive
                    )
                )
            } else {
                builtProjects.append(
                    SidebarProjectItem(
                        config: project,
                        isExpanded: expandedProjectIDs.contains(project.id),
                        conversations: activeNested,
                        archivedConversations: archivedNested,
                        isArchivedExpanded: filterState.showArchived || expandedArchivedProjectIDs.contains(project.id)
                    )
                )
            }
        }

        let allStandalone = sortManifests(unassignedManifests).map { manifest in
            makeConversationItem(
                from: manifest,
                project: nil,
                activeSessionID: activeSessionID,
                referenceDate: referenceDate
            )
        }
        let filteredStandalone = allStandalone.filter { item in
            guard let query = normalizedQuery else { return true }
            return item.title.lowercased().contains(query)
        }
        let activeStandalone = filteredStandalone.filter { !$0.isArchived }
        let archivedStandalone = filteredStandalone.filter(\.isArchived)
        let shouldExpandStandaloneArchive = filterState.showArchived
            || isStandaloneArchivedExpanded
            || (normalizedQuery != nil && !archivedStandalone.isEmpty)

        return SidebarBuiltCatalog(
            projectItems: builtProjects,
            standaloneConversations: activeStandalone,
            archivedStandaloneConversations: archivedStandalone,
            isStandaloneArchivedExpanded: shouldExpandStandaloneArchive
        )
    }

    /// Определяет, к какому зарегистрированному проекту относится манифест сессии (по `projectID` или каноническому `rootDirectoryPath`).
    public static func matchingProject(
        for manifest: AgentSessionManifest,
        in projects: [ProjectResourceConfig]
    ) -> ProjectResourceConfig? {
        if let projectID = manifest.projectID,
           let matchedByID = projects.first(where: { $0.id == projectID }) {
            return matchedByID
        }
        guard !manifest.authority.mode.isScratch else {
            return nil
        }
        return projects.first { $0.rootDirectoryPath == manifest.authority.rootDirectoryPath }
    }

    private static func sortManifests(_ manifests: [AgentSessionManifest]) -> [AgentSessionManifest] {
        manifests.sorted { lhs, rhs in
            if lhs.isPinned != rhs.isPinned {
                return lhs.isPinned && !rhs.isPinned
            }
            return lhs.updatedAt > rhs.updatedAt
        }
    }

    private static func sortProjects(
        _ projects: [ProjectResourceConfig],
        manifestsByProjectID: [UUID: [AgentSessionManifest]],
        sortOrder: SidebarProjectSortOrder
    ) -> [ProjectResourceConfig] {
        switch sortOrder {
        case .recent:
            return projects.sorted { lhs, rhs in
                let lhsLatest = latestActivityDate(for: lhs, manifests: manifestsByProjectID[lhs.id] ?? [])
                let rhsLatest = latestActivityDate(for: rhs, manifests: manifestsByProjectID[rhs.id] ?? [])
                if lhsLatest != rhsLatest {
                    return lhsLatest > rhsLatest
                }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
        case .name:
            return projects.sorted { lhs, rhs in
                lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
        }
    }

    private static func latestActivityDate(
        for project: ProjectResourceConfig,
        manifests: [AgentSessionManifest]
    ) -> Date {
        let latestNested = manifests.filter { !$0.isArchived }.map(\.updatedAt).max() ?? project.updatedAt
        return max(project.updatedAt, latestNested)
    }

    private static func makeConversationItem(
        from manifest: AgentSessionManifest,
        project: ProjectResourceConfig?,
        activeSessionID: UUID?,
        referenceDate: Date
    ) -> SidebarConversationItem {
        SidebarConversationItem(
            id: manifest.sessionID,
            title: manifest.title,
            updatedAt: manifest.updatedAt,
            relativeTimeText: SidebarRelativeTimeFormatter.format(from: manifest.updatedAt, relativeTo: referenceDate),
            isPinned: manifest.isPinned,
            isArchived: manifest.isArchived,
            isUnread: manifest.isUnread,
            isSelected: manifest.sessionID == activeSessionID,
            isScratch: project == nil && manifest.authority.mode.isScratch,
            projectID: project?.id ?? manifest.projectID,
            projectName: project?.name
        )
    }
}
