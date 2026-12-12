// ABOUTME: PresentationState/ProjectsStore+Projections.swift
// ROLE: Чистые функции фильтрации, сортировки и поиска проектов и диалогов для реактивного отображения.
// BOUNDARIES: Запрещены импорты SwiftUI, AppKit и Engine*; чистые nonisolated вычисления над снимком каталога.
// CONTEXT: Расширяет ProjectsStore алгоритмами построения проекций каталога для навигационной боковой панели.

package import Domain
package import Foundation

package extension ProjectsStore {
    // MARK: - Активный проект и состояние поиска

    var selectedSession: AgentSessionManifest? {
        guard let selectedSessionID else { return nil }
        return sessions.first { $0.sessionID == selectedSessionID }
    }

    var activeProjectID: UUID? {
        guard let selectedSession else { return nil }
        return matchingProject(for: selectedSession)?.id
    }

    var isSearchActive: Bool {
        effectiveSearchNeedle(from: searchQuery) != nil
    }

    func effectiveSearchNeedle(from query: String) -> String? {
        guard let trimmed = query.trimmedNonEmpty,
              trimmed.count >= Self.minimumSearchQueryLength else {
            return nil
        }
        return trimmed
    }

    // MARK: - Состояние раскрытия (аккордеон и авто-раскрытие при поиске)

    func isProjectExpanded(_ projectID: UUID, matching query: String? = nil) -> Bool {
        if effectiveSearchNeedle(from: query ?? searchQuery) != nil {
            return true
        }
        if projectID == activeProjectID {
            return isActiveProjectExpanded
        }
        return expandedProjectID == projectID
    }

    func isProjectArchivedExpanded(_ projectID: UUID, matching query: String? = nil) -> Bool {
        let targetQuery = query ?? searchQuery
        if effectiveSearchNeedle(from: targetQuery) != nil {
            return !sortedProjectSessions(for: projectID, isArchived: true, matching: targetQuery).isEmpty
        }
        return expandedArchivedProjectIDs.contains(projectID)
    }

    func isConversationsArchivedExpanded(matching query: String? = nil) -> Bool {
        let targetQuery = query ?? searchQuery
        if effectiveSearchNeedle(from: targetQuery) != nil {
            return !standaloneArchivedSessions(matching: targetQuery).isEmpty
        }
        return isStandaloneArchivedExpanded
    }

    // MARK: - Сопоставление сессии с проектом (включая fallback по rootDirectoryPath)

    func matchingProject(for session: AgentSessionManifest) -> ProjectResourceConfig? {
        Self.resolveProject(for: session, in: projects)
    }

    static func resolveProjectID(
        forSessionID sessionID: UUID?,
        in sessions: [AgentSessionManifest],
        projects: [ProjectResourceConfig]
    ) -> UUID? {
        guard let sessionID,
              let session = sessions.first(where: { $0.sessionID == sessionID }) else {
            return nil
        }
        return resolveProject(for: session, in: projects)?.id
    }

    private static func resolveProject(
        for session: AgentSessionManifest,
        in projects: [ProjectResourceConfig]
    ) -> ProjectResourceConfig? {
        if let projectID = session.projectID,
           let directMatch = projects.first(where: { $0.id == projectID }) {
            return directMatch
        }
        return projects.first {
            session.belongsToProject(id: $0.id, rootDirectoryPath: $0.rootDirectoryPath)
        }
    }

    // MARK: - Вычисляемые выборки для UI-слоя

    var filteredProjects: [ProjectResourceConfig] {
        sortedProjects(matching: searchQuery)
    }

    /// Автономные (`Scratch`) закреплённые сессии для вкладки `Conversations`.
    var pinnedSessions: [AgentSessionManifest] {
        standalonePinnedSessions(matching: searchQuery)
    }

    /// Все автономные (`Scratch`) неархивные сессии (закреплённые сверху).
    var standaloneActiveSessions: [AgentSessionManifest] {
        standaloneActiveSessions(matching: searchQuery)
    }

    /// Автономные (`Scratch`) незакреплённые неархивные сессии для секции `Scratch`.
    var standaloneUnpinnedSessions: [AgentSessionManifest] {
        standaloneActiveSessions(matching: searchQuery).filter { !$0.isPinned }
    }

    /// Автономные (`Scratch`) архивные сессии.
    var archivedSessions: [AgentSessionManifest] {
        standaloneArchivedSessions(matching: searchQuery)
    }

    func standalonePinnedSessions(matching query: String) -> [AgentSessionManifest] {
        standaloneActiveSessions(matching: query).filter(\.isPinned)
    }

    func standaloneActiveSessions(matching query: String) -> [AgentSessionManifest] {
        let needle = effectiveSearchNeedle(from: query)
        let running = runningSessionIDs
        let fallbackSort = sortOrder == .name
            ? Self.sortPinnedFirstThenTitleAscending
            : Self.sortPinnedFirstThenUpdatedDescending
        return sessions
            .filter { session in
                matchingProject(for: session) == nil
                    && !session.isArchived
                    && matches(session: session, needle: needle)
            }
            .sorted { Self.sortRunningFirst($0, $1, running: running, fallback: fallbackSort) }
    }

    func standaloneArchivedSessions(matching query: String) -> [AgentSessionManifest] {
        let needle = effectiveSearchNeedle(from: query)
        return sessions
            .filter { session in
                matchingProject(for: session) == nil
                    && session.isArchived
                    && matches(session: session, needle: needle)
            }
            .sorted(by: sortOrder == .name ? Self.sortByTitleAscending : Self.sortByUpdatedDescending)
    }

    func activeSessions(forProjectID projectID: UUID) -> [AgentSessionManifest] {
        sortedProjectSessions(for: projectID, isArchived: false, matching: searchQuery)
    }

    func archivedSessions(forProjectID projectID: UUID) -> [AgentSessionManifest] {
        sortedProjectSessions(for: projectID, isArchived: true, matching: searchQuery)
    }

    // MARK: - Детерминированные проекции с сортировкой

    func sortedProjects(matching query: String) -> [ProjectResourceConfig] {
        let needle = effectiveSearchNeedle(from: query)
        let latestSessionDateByProject = latestSessionDatesByProject()

        let matching = projects.filter { project in
            guard let needle else { return true }
            if project.name.localizedStandardContains(needle)
                || project.rootDirectoryPath.localizedStandardContains(needle) {
                return true
            }
            return sessions.contains { session in
                matchingProject(for: session)?.id == project.id
                    && (showArchived || !session.isArchived || matches(session: session, needle: needle))
                    && matches(session: session, needle: needle)
            }
        }

        let currentActiveProjectID = activeProjectID
        let runningProjectIDs = activeRunningProjectIDs()
        return matching.sorted { lhs, rhs in
            let lhsRunning = runningProjectIDs.contains(lhs.id)
            let rhsRunning = runningProjectIDs.contains(rhs.id)
            if lhsRunning != rhsRunning {
                return lhsRunning
            }
            switch sortOrder {
            case .recent:
                if lhs.id != rhs.id {
                    if lhs.id == currentActiveProjectID {
                        return true
                    }
                    if rhs.id == currentActiveProjectID {
                        return false
                    }
                }
                let lhsDate = latestSessionDateByProject[lhs.id] ?? lhs.updatedAt
                let rhsDate = latestSessionDateByProject[rhs.id] ?? rhs.updatedAt
                if lhsDate != rhsDate {
                    return lhsDate > rhsDate
                }
            case .name:
                break
            }
            let nameOrder = lhs.name.localizedCaseInsensitiveCompare(rhs.name)
            if nameOrder != .orderedSame {
                return nameOrder == .orderedAscending
            }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }

    func sortedProjectSessions(
        for projectID: UUID,
        isArchived: Bool,
        matching query: String
    ) -> [AgentSessionManifest] {
        let needle = effectiveSearchNeedle(from: query)
        let running = runningSessionIDs
        return sessions
            .filter { session in
                guard matchingProject(for: session)?.id == projectID,
                      session.isArchived == isArchived else {
                    return false
                }
                return matches(session: session, needle: needle)
            }
            .sorted { lhs, rhs in
                if !isArchived {
                    return Self.sortRunningFirst(
                        lhs,
                        rhs,
                        running: running,
                        fallback: Self.sortPinnedFirstThenUpdatedDescending
                    )
                }
                return Self.sortByUpdatedDescending(lhs, rhs)
            }
    }

    func sortedSessions(matching query: String) -> [AgentSessionManifest] {
        let needle = effectiveSearchNeedle(from: query)
        return sessions
            .filter { matches(session: $0, needle: needle) }
            .sorted(by: Self.sortByUpdatedDescending)
    }

    // MARK: - Помощники переключения активной сессии

    func firstAvailableActiveSessionID() -> UUID? {
        nextActiveSessionID(preferringProjectID: nil, excluding: nil)
    }

    /// Возвращает упорядоченный список идентификаторов всех активных (неархивных) сессий в каноническом порядке
    /// каталога.
    func orderedActiveSessionIDs() -> [UUID] {
        var ordered: [UUID] = []
        var seen: Set<UUID> = []
        let appendUnique: ([AgentSessionManifest]) -> Void = { items in
            for item in items where seen.insert(item.sessionID).inserted {
                ordered.append(item.sessionID)
            }
        }
        appendUnique(standalonePinnedSessions(matching: ""))
        appendUnique(standaloneActiveSessions(matching: ""))
        for project in sortedProjects(matching: "") {
            appendUnique(sortedProjectSessions(for: project.id, isArchived: false, matching: ""))
        }
        return ordered
    }

    /// Возвращает идентификатор соседней активной сессии для навигации вперёд/назад с клампингом границ списка.
    func adjacentActiveSessionID(step: Int) -> UUID? {
        let ordered = orderedActiveSessionIDs()
        guard !ordered.isEmpty else { return nil }
        guard let selectedSessionID,
              let currentIndex = ordered.firstIndex(of: selectedSessionID) else {
            return step >= 0 ? ordered.first : ordered.last
        }
        let targetIndex = min(ordered.count - 1, max(0, currentIndex + step))
        return ordered[targetIndex]
    }

    func nextActiveSessionID(preferringProjectID preferredProjectID: UUID?, excluding excludedID: UUID?) -> UUID? {
        let candidates = sessions.filter { !$0.isArchived && $0.sessionID != excludedID }
        if let preferredProjectID {
            let sameProjectCandidates = candidates
                .filter { (matchingProject(for: $0)?.id ?? $0.projectID) == preferredProjectID }
                .sorted(by: Self.sortPinnedFirstThenUpdatedDescending)
            if let firstInProject = sameProjectCandidates.first {
                return firstInProject.sessionID
            }
        }
        return candidates
            .sorted(by: Self.sortPinnedFirstThenUpdatedDescending)
            .first?
            .sessionID
    }

    // MARK: - Внутренние хелперы

    /// Однопроходно (O(S)) собирает проекты с хотя бы одним выполняющимся неархивным чатом.
    private func activeRunningProjectIDs() -> Set<UUID> {
        guard !runningSessionIDs.isEmpty else { return [] }
        return Set(
            sessions.compactMap { session in
                guard !session.isArchived, runningSessionIDs.contains(session.sessionID) else {
                    return nil
                }
                return matchingProject(for: session)?.id
            }
        )
    }

    private static func sortRunningFirst(
        _ lhs: AgentSessionManifest,
        _ rhs: AgentSessionManifest,
        running: Set<UUID>,
        fallback: (AgentSessionManifest, AgentSessionManifest) -> Bool
    ) -> Bool {
        let lhsRunning = running.contains(lhs.sessionID)
        let rhsRunning = running.contains(rhs.sessionID)
        if lhsRunning != rhsRunning {
            return lhsRunning
        }
        return fallback(lhs, rhs)
    }

    private func latestSessionDatesByProject() -> [UUID: Date] {
        var latestByProject: [UUID: Date] = [:]
        for session in sessions {
            guard let projectID = matchingProject(for: session)?.id else { continue }
            if let current = latestByProject[projectID] {
                if session.updatedAt > current {
                    latestByProject[projectID] = session.updatedAt
                }
            } else {
                latestByProject[projectID] = session.updatedAt
            }
        }
        return latestByProject
    }

    private func matches(session: AgentSessionManifest, needle: String?) -> Bool {
        guard let needle else { return true }
        if session.title.localizedStandardContains(needle) {
            return true
        }
        if let project = matchingProject(for: session),
           project.name.localizedStandardContains(needle) {
            return true
        }
        return false
    }

    static func sortByUpdatedDescending(_ lhs: AgentSessionManifest, _ rhs: AgentSessionManifest) -> Bool {
        if lhs.updatedAt != rhs.updatedAt {
            return lhs.updatedAt > rhs.updatedAt
        }
        return lhs.sessionID.uuidString < rhs.sessionID.uuidString
    }

    static func sortPinnedFirstThenUpdatedDescending(_ lhs: AgentSessionManifest, _ rhs: AgentSessionManifest) -> Bool {
        if lhs.isPinned != rhs.isPinned {
            return lhs.isPinned && !rhs.isPinned
        }
        return sortByUpdatedDescending(lhs, rhs)
    }

    static func sortByTitleAscending(_ lhs: AgentSessionManifest, _ rhs: AgentSessionManifest) -> Bool {
        let titleOrder = lhs.title.localizedCaseInsensitiveCompare(rhs.title)
        if titleOrder != .orderedSame {
            return titleOrder == .orderedAscending
        }
        return sortByUpdatedDescending(lhs, rhs)
    }

    static func sortPinnedFirstThenTitleAscending(_ lhs: AgentSessionManifest, _ rhs: AgentSessionManifest) -> Bool {
        if lhs.isPinned != rhs.isPinned {
            return lhs.isPinned && !rhs.isPinned
        }
        return sortByTitleAscending(lhs, rhs)
    }
}
