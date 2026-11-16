// ABOUTME: PresentationState/ProjectsStore.swift
// ROLE: Реактивный каталог зарегистрированных проектов и сессий агента с поиском и группировкой.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine*, геометрические состояния сплита и файловый I/O.
// CONTEXT: Модуль PresentationState пакета AgenticFactoryKit.

package import Domain
package import Foundation
package import Observation

/// Реактивный стор проектов и сессий, не привязанный к конкретной геометрии навигационной панели.
@Observable
package final class ProjectsStore {
    package private(set) var projects: [ProjectResourceConfig]
    package private(set) var sessions: [AgentSessionManifest]
    package private(set) var selectedSessionID: UUID?
    package var searchQuery: String = ""
    package var expandedProjectIDs: Set<UUID>
    package private(set) var isLoading: Bool = false
    package private(set) var lastErrorMessage: String?

    /// Хук уведомления композиционного слоя (`AppComposition`) о смене выбранной сессии.
    @ObservationIgnored package var onSessionSelected: ((UUID?) -> Void)?
    @ObservationIgnored private let port: ProjectsActionPort

    package init(
        initialSnapshot: ProjectsCatalogSnapshot = .empty,
        selectedSessionID: UUID? = nil,
        port: ProjectsActionPort = .noop,
        onSessionSelected: ((UUID?) -> Void)? = nil
    ) {
        self.projects = initialSnapshot.projects
        self.sessions = initialSnapshot.sessions
        self.selectedSessionID = selectedSessionID
        self.expandedProjectIDs = Set(initialSnapshot.projects.map(\.id))
        self.port = port
        self.onSessionSelected = onSessionSelected
    }

    // MARK: - Вычисляемые выборки (Layout-Agnostic)

    package var selectedSession: AgentSessionManifest? {
        guard let selectedSessionID else { return nil }
        return sessions.first { $0.sessionID == selectedSessionID }
    }

    package var filteredProjects: [ProjectResourceConfig] {
        guard let needle = searchQuery.trimmedNonEmpty else { return projects }
        return projects.filter { project in
            project.name.localizedStandardContains(needle)
                || project.rootDirectoryPath.localizedStandardContains(needle)
                || sessions.contains { $0.projectID == project.id && matchesSearch($0, needle: needle) }
        }
    }

    package var pinnedSessions: [AgentSessionManifest] {
        sessions
            .filter { !$0.isArchived && $0.isPinned && matchesCurrentSearch($0) }
            .sorted(by: Self.sortByUpdatedDescending)
    }

    package var standaloneActiveSessions: [AgentSessionManifest] {
        sessions
            .filter { $0.projectID == nil && !$0.isArchived && matchesCurrentSearch($0) }
            .sorted(by: Self.sortPinnedFirstThenUpdatedDescending)
    }

    package var archivedSessions: [AgentSessionManifest] {
        sessions
            .filter { $0.isArchived && matchesCurrentSearch($0) }
            .sorted(by: Self.sortByUpdatedDescending)
    }

    package func activeSessions(forProjectID projectID: UUID) -> [AgentSessionManifest] {
        sessions
            .filter { $0.projectID == projectID && !$0.isArchived && matchesCurrentSearch($0) }
            .sorted(by: Self.sortPinnedFirstThenUpdatedDescending)
    }

    package func archivedSessions(forProjectID projectID: UUID) -> [AgentSessionManifest] {
        sessions
            .filter { $0.projectID == projectID && $0.isArchived && matchesCurrentSearch($0) }
            .sorted(by: Self.sortByUpdatedDescending)
    }

    // MARK: - Навигация и выбор активной сессии

    package func selectSession(_ sessionID: UUID?) {
        let previous = selectedSessionID
        selectedSessionID = sessionID
        if previous != sessionID {
            onSessionSelected?(sessionID)
        }
    }

    package func toggleProjectExpansion(_ projectID: UUID) {
        expandedProjectIDs.toggle(projectID)
    }

    package func dismissError() {
        lastErrorMessage = nil
    }

    // MARK: - Операции каталога проектов

    package func loadCatalog() async {
        isLoading = true
        lastErrorMessage = nil
        defer { isLoading = false }

        do {
            let snapshot = try await port.loadCatalog()
            applyCatalogSnapshot(snapshot)
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }

    package func applyCatalogSnapshot(_ snapshot: ProjectsCatalogSnapshot) {
        let existingProjectIDs = Set(projects.map(\.id))
        for project in snapshot.projects where !existingProjectIDs.contains(project.id) {
            expandedProjectIDs.insert(project.id)
        }
        projects = snapshot.projects
        sessions = snapshot.sessions

        if let currentID = selectedSessionID,
           !sessions.contains(where: { $0.sessionID == currentID }) {
            selectSession(firstAvailableActiveSessionID())
        }
    }

    package func pickAndAddProject() async {
        lastErrorMessage = nil
        do {
            guard let added = try await port.pickAndAddProject() else { return }
            upsertProject(added)
            expandedProjectIDs.insert(added.id)
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }

    package func addProject(at url: URL) async {
        lastErrorMessage = nil
        do {
            let added = try await port.addProjectAtURL(url)
            upsertProject(added)
            expandedProjectIDs.insert(added.id)
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }

    package func removeProject(id: UUID) async {
        lastErrorMessage = nil
        do {
            try await port.removeProject(id)
            projects.removeAll { $0.id == id }
            expandedProjectIDs.remove(id)
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }

    package func setProjectTrusted(id: UUID, isTrusted: Bool) async {
        lastErrorMessage = nil
        do {
            let updated = try await port.setProjectTrusted(id, isTrusted)
            upsertProject(updated)
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }

    // MARK: - Жизненный цикл сессий и Scratch -> Project

    @discardableResult
    package func createProjectSession(projectID: UUID) async -> AgentSessionManifest? {
        lastErrorMessage = nil
        do {
            let created = try await port.createProjectSession(projectID)
            upsertSessionManifest(created)
            expandedProjectIDs.insert(projectID)
            selectSession(created.sessionID)
            return created
        } catch {
            lastErrorMessage = error.localizedDescription
            return nil
        }
    }

    @discardableResult
    package func createScratchSession() async -> AgentSessionManifest? {
        lastErrorMessage = nil
        do {
            let created = try await port.createScratchSession()
            upsertSessionManifest(created)
            selectSession(created.sessionID)
            return created
        } catch {
            lastErrorMessage = error.localizedDescription
            return nil
        }
    }

    package func renameSession(id: UUID, newTitle: String) async {
        guard let trimmed = newTitle.trimmedNonEmpty else { return }
        lastErrorMessage = nil
        do {
            let updated = try await port.renameSession(id, trimmed)
            upsertSessionManifest(updated)
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }

    package func setSessionPinned(id: UUID, isPinned: Bool) async {
        lastErrorMessage = nil
        do {
            let updated = try await port.setSessionPinned(id, isPinned)
            upsertSessionManifest(updated)
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }

    package func setSessionArchived(id: UUID, isArchived: Bool) async {
        lastErrorMessage = nil
        do {
            let updated = try await port.setSessionArchived(id, isArchived)
            upsertSessionManifest(updated)
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }

    package func markSessionRead(id: UUID, isUnread: Bool = false) async {
        lastErrorMessage = nil
        do {
            let updated = try await port.markSessionRead(id, isUnread)
            upsertSessionManifest(updated)
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }

    package func deleteSession(id: UUID) async {
        lastErrorMessage = nil
        do {
            try await port.deleteSession(id)
            sessions.removeAll { $0.sessionID == id }
            if selectedSessionID == id {
                selectSession(firstAvailableActiveSessionID())
            }
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }

    package func promoteScratchToProject(sessionID: UUID, projectID: UUID) async {
        lastErrorMessage = nil
        do {
            let promoted = try await port.promoteScratchToProject(sessionID, projectID)
            upsertSessionManifest(promoted)
            expandedProjectIDs.insert(projectID)
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }

    package func upsertSessionManifest(_ manifest: AgentSessionManifest) {
        if let index = sessions.firstIndex(where: { $0.sessionID == manifest.sessionID }) {
            sessions[index] = manifest
        } else {
            sessions.append(manifest)
        }
    }

    // MARK: - Детерминированные проекции для UI-слоя

    /// Возвращает проекты, отфильтрованные по запросу и отсортированные по свежести последней сессии (recent-first).
    package func sortedProjects(matching query: String) -> [ProjectResourceConfig] {
        let needle = query.trimmedNonEmpty
        let latestSessionDateByProject = Dictionary(
            grouping: sessions.compactMap { session -> (UUID, Date)? in
                guard let projectID = session.projectID else { return nil }
                return (projectID, session.updatedAt)
            },
            by: \.0
        ).compactMapValues { pairs in
            pairs.map(\.1).max()
        }

        let matching = projects.filter { project in
            guard let needle else { return true }
            if project.name.localizedStandardContains(needle)
                || project.rootDirectoryPath.localizedStandardContains(needle) {
                return true
            }
            return sessions.contains { session in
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

    /// Возвращает сессии проекта в указанном архивном статусе, отсортированные по убыванию даты обновления.
    package func sortedProjectSessions(
        for projectID: UUID,
        isArchived: Bool,
        matching query: String
    ) -> [AgentSessionManifest] {
        let needle = query.trimmedNonEmpty
        return sessions
            .filter { session in
                guard session.projectID == projectID, session.isArchived == isArchived else {
                    return false
                }
                guard let needle else { return true }
                return session.title.localizedStandardContains(needle)
            }
            .sorted(by: Self.sortUpdatedDescending)
    }

    /// Возвращает все сессии, отфильтрованные по заголовку и отсортированные по убыванию даты обновления.
    package func sortedSessions(matching query: String) -> [AgentSessionManifest] {
        let needle = query.trimmedNonEmpty
        return sessions
            .filter { session in
                guard let needle else { return true }
                return session.title.localizedStandardContains(needle)
            }
            .sorted(by: Self.sortUpdatedDescending)
    }

    // MARK: - Внутренние хелперы фильтрации и сортировки

    private static func sortUpdatedDescending(_ lhs: AgentSessionManifest, _ rhs: AgentSessionManifest) -> Bool {
        if lhs.updatedAt != rhs.updatedAt {
            return lhs.updatedAt > rhs.updatedAt
        }
        return lhs.sessionID.uuidString < rhs.sessionID.uuidString
    }

    private func upsertProject(_ project: ProjectResourceConfig) {
        if let index = projects.firstIndex(where: { $0.id == project.id }) {
            projects[index] = project
        } else {
            projects.append(project)
        }
    }

    private func firstAvailableActiveSessionID() -> UUID? {
        sessions
            .filter { !$0.isArchived }
            .sorted(by: Self.sortPinnedFirstThenUpdatedDescending)
            .first?
            .sessionID
    }

    private func matchesCurrentSearch(_ session: AgentSessionManifest) -> Bool {
        guard let needle = searchQuery.trimmedNonEmpty else { return true }
        return matchesSearch(session, needle: needle)
    }

    private func matchesSearch(_ session: AgentSessionManifest, needle: String) -> Bool {
        if session.title.localizedStandardContains(needle) {
            return true
        }
        if let projectID = session.projectID,
           let project = projects.first(where: { $0.id == projectID }),
           project.name.localizedStandardContains(needle) {
            return true
        }
        return false
    }

    private static func sortByUpdatedDescending(_ lhs: AgentSessionManifest, _ rhs: AgentSessionManifest) -> Bool {
        if lhs.updatedAt != rhs.updatedAt { return lhs.updatedAt > rhs.updatedAt }
        return lhs.sessionID.uuidString < rhs.sessionID.uuidString
    }

    private static func sortPinnedFirstThenUpdatedDescending(_ lhs: AgentSessionManifest, _ rhs: AgentSessionManifest) -> Bool {
        if lhs.isPinned != rhs.isPinned { return lhs.isPinned && !rhs.isPinned }
        return sortByUpdatedDescending(lhs, rhs)
    }

    package static func previewMock() -> ProjectsStore {
        ProjectsStore(
            initialSnapshot: .previewSample,
            selectedSessionID: PresentationPreviewSeeds.projectSessionID,
            port: .previewMock
        )
    }
}
