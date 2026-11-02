//
//  SidebarCatalogBuilder.swift
//  MCP Coop: Agentic Factory
//  Features/Sidebar/Models
//  Чистый построитель двухуровневого дерева Projects и списка автономных Conversations с реактивным поиском (⌘F), фильтрацией архива и сортировкой (AC-3, AC-9, SRP / 100% DRY)
//  Навигация для ИИ (Related Files):
//  - Модели элементов сайдбара: Features/Sidebar/Models/SidebarItemModels.swift
//  - Стейт-машина сайдбара: Features/Sidebar/ViewModels/SidebarViewModel.swift
//

import Foundation

/// Чистый `@MainActor` построитель представления каталога `Sidebar` (`Projects` + `Conversations`).
/// Инкапсулирует сопоставление сессий с проектами, фильтрацию архивных чатов, поиск `⌘F` и сортировку (`SRP`).
@MainActor
public enum SidebarCatalogBuilder {
    /// Строит отфильтрованное и отсортированное дерево проектов и список автономных (`Scratch`) разговоров.
    public static func buildCatalog(
        projects: [ProjectResourceConfig],
        manifests: [AgentSessionManifest],
        activeSessionID: UUID?,
        expandedProjectIDs: Set<UUID>,
        filterState: SidebarProjectFilterState,
        searchQuery: String,
        referenceDate: Date = Date()
    ) -> (projectItems: [SidebarProjectItem], standaloneConversations: [SidebarConversationItem]) {
        let normalizedQuery = searchQuery.trimmedNonEmpty?.lowercased()
        let visibleManifests = manifests.filter { manifest in
            filterState.showArchived || !manifest.isArchived || manifest.sessionID == activeSessionID
        }

        var manifestsByProjectID: [UUID: [AgentSessionManifest]] = [:]
        var unassignedManifests: [AgentSessionManifest] = []

        for manifest in visibleManifests {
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
            let allNestedManifests = sortManifests(manifestsByProjectID[project.id] ?? [])
            let allNestedItems = allNestedManifests.map { manifest in
                makeConversationItem(
                    from: manifest,
                    project: project,
                    activeSessionID: activeSessionID,
                    referenceDate: referenceDate
                )
            }

            if let query = normalizedQuery {
                let projectMatchesDirectly = project.name.lowercased().contains(query)
                    || project.rootDirectoryPath.lowercased().contains(query)
                let matchingNestedItems = allNestedItems.filter { item in
                    item.title.lowercased().contains(query)
                }

                guard projectMatchesDirectly || !matchingNestedItems.isEmpty else {
                    continue
                }

                let displayedConversations = matchingNestedItems.isEmpty
                    ? allNestedItems
                    : matchingNestedItems
                let shouldExpand = !matchingNestedItems.isEmpty || expandedProjectIDs.contains(project.id)
                builtProjects.append(
                    SidebarProjectItem(
                        config: project,
                        isExpanded: shouldExpand,
                        conversations: displayedConversations
                    )
                )
            } else {
                builtProjects.append(
                    SidebarProjectItem(
                        config: project,
                        isExpanded: expandedProjectIDs.contains(project.id),
                        conversations: allNestedItems
                    )
                )
            }
        }

        let sortedStandalone = sortManifests(unassignedManifests)
            .map { manifest in
                makeConversationItem(
                    from: manifest,
                    project: nil,
                    activeSessionID: activeSessionID,
                    referenceDate: referenceDate
                )
            }
            .filter { item in
                guard let query = normalizedQuery else { return true }
                return item.title.lowercased().contains(query)
            }

        return (projectItems: builtProjects, standaloneConversations: sortedStandalone)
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

    // MARK: - Приватные хелперы сортировки и маппинга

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
        let latestNested = manifests.map(\.updatedAt).max() ?? project.updatedAt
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
            relativeTimeText: SidebarRelativeTimeFormatter.format(
                from: manifest.updatedAt,
                relativeTo: referenceDate
            ),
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
