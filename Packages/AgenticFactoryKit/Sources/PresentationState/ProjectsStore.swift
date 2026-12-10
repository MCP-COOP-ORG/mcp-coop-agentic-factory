// ABOUTME: PresentationState/ProjectsStore.swift
// ROLE: Реактивный стор каталога проектов, сессий диалогов, фильтрации по тегам и переключения активного проекта.
// BOUNDARIES: Запрещены импорты SwiftUI, AppKit и Engine*; операции ввода-вывода строго через ProjectsActionPort.
// CONTEXT: Координирует каталог проектов и список диалогов FeatureProjects, обновляя выбор в AppWorkspaceContext.

package import Domain
package import Foundation
package import Observation

/// Режим сортировки проектов в навигационной панели.
package nonisolated enum ProjectSortOrder: String, CaseIterable, Sendable {
    case recent
    case name
}

/// Реактивный стор проектов и сессий, не привязанный к конкретной геометрии навигационной панели.
@Observable
package final class ProjectsStore {
    package static let minimumSearchQueryLength = 3

    package private(set) var projects: [ProjectResourceConfig]
    package private(set) var sessions: [AgentSessionManifest]
    package private(set) var selectedSessionID: UUID?
    package private(set) var pendingNewChatProjectID: UUID?
    package private(set) var searchQuery: String = ""
    package internal(set) var expandedProjectID: UUID?
    package internal(set) var isActiveProjectExpanded: Bool = true
    package private(set) var sortOrder: ProjectSortOrder = .recent
    package private(set) var showArchived: Bool = true
    package internal(set) var expandedArchivedProjectIDs: Set<UUID> = []
    package internal(set) var isStandaloneArchivedExpanded: Bool = false
    package private(set) var isLoading: Bool = false
    package private(set) var lastErrorMessage: String?
    /// Множество идентификаторов сессий, в которых прямо сейчас выполняется ход агента.
    package private(set) var runningSessionIDs: Set<UUID> = []

    /// Хук уведомления композиционного слоя (`AppComposition`) о смене выбранной сессии.
    @ObservationIgnored package var onSessionSelected: ((UUID?) -> Void)?
    /// Хук уведомления о добавлении нового недоверенного проекта для показа диалога доверия.
    @ObservationIgnored package var onProjectAddedUntrusted: ((ProjectResourceConfig) -> Void)?
    /// Хук уведомления о переводе проекта в доверенный статус (снимает устаревшие ожидания доверия).
    @ObservationIgnored package var onProjectTrusted: ((UUID) -> Void)?
    /// Хук уведомления об удалении проекта для очистки связанных ожидающих эскалаций.
    @ObservationIgnored package var onProjectRemoved: ((UUID) -> Void)?
    @ObservationIgnored private let port: ProjectsActionPort
    @ObservationIgnored private let formatError: PresentationErrorFormatter

    package init(
        initialSnapshot: ProjectsCatalogSnapshot = .empty,
        selectedSessionID: UUID? = nil,
        port: ProjectsActionPort = .noop,
        onSessionSelected: ((UUID?) -> Void)? = nil,
        formatError: @escaping PresentationErrorFormatter = PresentationErrorFormatting.defaultFormatter
    ) {
        self.projects = initialSnapshot.projects
        self.sessions = initialSnapshot.sessions
        self.selectedSessionID = selectedSessionID
        self.expandedProjectID = Self.resolveProjectID(
            forSessionID: selectedSessionID,
            in: initialSnapshot.sessions,
            projects: initialSnapshot.projects
        )
        self.port = port
        self.onSessionSelected = onSessionSelected
        self.formatError = formatError
    }

    // MARK: - Навигация, фильтрация и выбор активной сессии

    package func setSearchQuery(_ query: String) {
        searchQuery = query
    }

    package func setSortOrder(_ order: ProjectSortOrder) {
        sortOrder = order
    }

    package func toggleShowArchived() {
        showArchived.toggle()
    }

    package func setExpandedProjectID(_ projectID: UUID?) {
        expandedProjectID = projectID
    }

    package func selectSession(_ sessionID: UUID?) {
        let previous = selectedSessionID
        let previousActiveProjectID = activeProjectID
        if sessionID != nil {
            pendingNewChatProjectID = nil
        }
        selectedSessionID = sessionID
        if let projectID = Self.resolveProjectID(forSessionID: sessionID, in: sessions, projects: projects) {
            if projectID != previousActiveProjectID {
                isActiveProjectExpanded = true
            }
            expandedProjectID = projectID
        }
        if previous != sessionID {
            onSessionSelected?(sessionID)
        }
    }

    /// Переводит рабочую область в эфемерный черновик нового чата без создания файла сессии на диске.
    package func beginNewChatDraft(projectID: UUID? = nil) {
        pendingNewChatProjectID = projectID
        if let projectID {
            expandedProjectID = projectID
        }
        selectSession(nil)
    }

    /// Материализует эфемерный черновик нового чата в реальную сессию при отправке первого промпта.
    @discardableResult
    package func materializeNewChatSession() async -> AgentSessionManifest? {
        let targetProjectID = pendingNewChatProjectID
        pendingNewChatProjectID = nil
        if let targetProjectID {
            return await createProjectSession(projectID: targetProjectID)
        }
        return await createScratchSession()
    }

    package func toggleProjectExpansion(_ projectID: UUID) {
        if projectID == activeProjectID {
            isActiveProjectExpanded.toggle()
            return
        }
        expandedProjectID = (expandedProjectID == projectID) ? nil : projectID
    }

    package func toggleProjectArchivedExpansion(_ projectID: UUID) {
        expandedArchivedProjectIDs.toggle(projectID)
    }

    package func toggleStandaloneArchivedExpansion() {
        isStandaloneArchivedExpanded.toggle()
    }

    package func dismissError() {
        lastErrorMessage = nil
    }

    /// Синхронизирует множество активных выполняющихся сессий для индикации и сортировки в сайдбаре.
    package func setRunningSessionIDs(_ sessionIDs: Set<UUID>) {
        guard runningSessionIDs != sessionIDs else { return }
        runningSessionIDs = sessionIDs
    }

    /// Возвращает `true`, если в указанной сессии прямо сейчас идёт ход агента.
    package func isSessionRunning(_ sessionID: UUID) -> Bool {
        runningSessionIDs.contains(sessionID)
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
            lastErrorMessage = formatError(error)
        }
    }

    package func applyCatalogSnapshot(_ snapshot: ProjectsCatalogSnapshot) {
        projects = snapshot.projects
        sessions = snapshot.sessions

        if let currentID = selectedSessionID,
           !sessions.contains(where: { $0.sessionID == currentID }) {
            selectSession(firstAvailableActiveSessionID())
        }

        if let currentExpanded = expandedProjectID,
           !projects.contains(where: { $0.id == currentExpanded }) {
            expandedProjectID = Self.resolveProjectID(
                forSessionID: selectedSessionID,
                in: sessions,
                projects: projects
            )
        }
    }

    package func pickAndAddProject() async {
        lastErrorMessage = nil
        do {
            guard let added = try await port.pickAndAddProject() else { return }
            finishAddingProject(added)
        } catch {
            lastErrorMessage = formatError(error)
        }
    }

    package func addProject(at url: URL) async {
        lastErrorMessage = nil
        do {
            let added = try await port.addProjectAtURL(url)
            finishAddingProject(added)
        } catch {
            lastErrorMessage = formatError(error)
        }
    }

    private func finishAddingProject(_ added: ProjectResourceConfig) {
        let isNewlyAdded = !projects.contains(where: { $0.id == added.id })
        upsertProject(added)
        expandedProjectID = added.id
        if isNewlyAdded, !added.isTrusted {
            onProjectAddedUntrusted?(added)
        }
    }

    package func removeProject(id: UUID) async {
        lastErrorMessage = nil
        let removedSessionIDs = Set(
            sessions
                .filter { matchingProject(for: $0)?.id == id }
                .map(\.sessionID)
        )
        do {
            try await port.removeProject(id)
            projects.removeAll { $0.id == id }
            sessions.removeAll { removedSessionIDs.contains($0.sessionID) }
            expandedArchivedProjectIDs.remove(id)
            if let selectedSessionID, removedSessionIDs.contains(selectedSessionID) {
                selectSession(firstAvailableActiveSessionID())
            }
            if expandedProjectID == id {
                expandedProjectID = Self.resolveProjectID(
                    forSessionID: selectedSessionID,
                    in: sessions,
                    projects: projects
                )
            }
            onProjectRemoved?(id)
        } catch {
            lastErrorMessage = formatError(error)
        }
    }

    package func setProjectTrusted(id: UUID, isTrusted: Bool) async {
        lastErrorMessage = nil
        do {
            let updated = try await port.setProjectTrusted(id, isTrusted)
            upsertProject(updated)
            if updated.isTrusted {
                onProjectTrusted?(updated.id)
            }
        } catch {
            lastErrorMessage = formatError(error)
        }
    }

    package func setProjectMaxDelegationDepth(id: UUID, maxDelegationDepth: Int) async {
        let clamped = ProjectResourceConfig.clampedDelegationDepth(maxDelegationDepth)
        let previousProjects = projects
        if let index = projects.firstIndex(where: { $0.id == id }) {
            projects[index].maxDelegationDepth = clamped
        }
        lastErrorMessage = nil
        do {
            let updated = try await port.setProjectMaxDelegationDepth(id, clamped)
            upsertProject(updated)
        } catch {
            projects = previousProjects
            lastErrorMessage = formatError(error)
        }
    }

    package func addAllowedNetworkDomain(_ domain: String, projectID: UUID) async {
        guard let trimmed = domain.trimmedNonEmpty else { return }
        lastErrorMessage = nil
        do {
            let updated = try await port.addProjectAllowedDomain(projectID, trimmed)
            upsertProject(updated)
        } catch {
            lastErrorMessage = formatError(error)
        }
    }

    package func removeAllowedNetworkDomain(_ domain: String, projectID: UUID) async {
        lastErrorMessage = nil
        do {
            let updated = try await port.removeProjectAllowedDomain(projectID, domain)
            upsertProject(updated)
        } catch {
            lastErrorMessage = formatError(error)
        }
    }

    package func revealProjectInFinder(_ project: ProjectResourceConfig) {
        port.revealProjectInFinder(project.rootDirectoryPath)
    }

    package func copyToPasteboard(_ text: String) {
        port.copyToPasteboard(text)
    }

    // MARK: - Жизненный цикл сессий и Scratch -> Project

    @discardableResult
    package func createProjectSession(projectID: UUID) async -> AgentSessionManifest? {
        await createSessionInContext(
            matchesCurrentContext: { current in
                matchingProject(for: current)?.id == projectID
            },
            onReusedCurrent: {
                expandedProjectID = projectID
            },
            onBeforeSelectCreated: {
                expandedProjectID = projectID
            },
            create: {
                try await port.createProjectSession(projectID)
            }
        )
    }

    @discardableResult
    package func createScratchSession() async -> AgentSessionManifest? {
        await createSessionInContext(
            matchesCurrentContext: { current in
                matchingProject(for: current) == nil
            },
            create: {
                try await port.createScratchSession()
            }
        )
    }

    private func createSessionInContext(
        matchesCurrentContext: (AgentSessionManifest) -> Bool,
        onReusedCurrent: () -> Void = {},
        onBeforeSelectCreated: () -> Void = {},
        create: () async throws -> AgentSessionManifest
    ) async -> AgentSessionManifest? {
        lastErrorMessage = nil
        if let current = selectedSession,
           matchesCurrentContext(current),
           await port.isSessionEmpty(current.sessionID) {
            onReusedCurrent()
            return current
        }

        let previousEmptyID: UUID? = if let current = selectedSession,
                                        await port.isSessionEmpty(current.sessionID) {
            current.sessionID
        } else {
            nil
        }

        do {
            let created = try await create()
            if let previousEmptyID, previousEmptyID != created.sessionID {
                sessions.removeAll { $0.sessionID == previousEmptyID }
            }
            upsertSessionManifest(created)
            onBeforeSelectCreated()
            selectSession(created.sessionID)
            return created
        } catch {
            lastErrorMessage = formatError(error)
            return nil
        }
    }

    package func removeCleanedEmptySession(id: UUID) {
        guard selectedSessionID != id else { return }
        sessions.removeAll { $0.sessionID == id }
    }

    package func renameSession(id: UUID, newTitle: String) async {
        guard let trimmed = newTitle.trimmedNonEmpty else { return }
        lastErrorMessage = nil
        do {
            let updated = try await port.renameSession(id, trimmed)
            upsertSessionManifest(updated)
        } catch {
            lastErrorMessage = formatError(error)
        }
    }

    package func setSessionPinned(id: UUID, isPinned: Bool) async {
        lastErrorMessage = nil
        do {
            let updated = try await port.setSessionPinned(id, isPinned)
            upsertSessionManifest(updated)
        } catch {
            lastErrorMessage = formatError(error)
        }
    }

    package func setSessionArchived(id: UUID, isArchived: Bool) async {
        lastErrorMessage = nil
        let previousProjectID = sessions.first(where: { $0.sessionID == id })
            .flatMap { matchingProject(for: $0)?.id ?? $0.projectID }

        do {
            let updated = try await port.setSessionArchived(id, isArchived)
            upsertSessionManifest(updated)
            if isArchived, selectedSessionID == id {
                selectSession(nextActiveSessionID(preferringProjectID: previousProjectID, excluding: id))
            }
        } catch {
            lastErrorMessage = formatError(error)
        }
    }

    package func markSessionRead(id: UUID, isUnread: Bool = false) async {
        lastErrorMessage = nil
        do {
            let updated = try await port.markSessionRead(id, isUnread)
            upsertSessionManifest(updated)
        } catch {
            lastErrorMessage = formatError(error)
        }
    }

    package func markSessionReadIfNeeded(id: UUID) async {
        guard sessions.first(where: { $0.sessionID == id })?.isUnread == true else { return }
        await markSessionRead(id: id, isUnread: false)
    }

    package func deleteSession(id: UUID) async {
        lastErrorMessage = nil
        let previousProjectID = sessions.first(where: { $0.sessionID == id })
            .flatMap { matchingProject(for: $0)?.id ?? $0.projectID }
        do {
            try await port.deleteSession(id)
            sessions.removeAll { $0.sessionID == id }
            if selectedSessionID == id {
                selectSession(nextActiveSessionID(preferringProjectID: previousProjectID, excluding: id))
            }
        } catch {
            lastErrorMessage = formatError(error)
        }
    }

    package func promoteScratchToProject(sessionID: UUID, projectID: UUID) async {
        lastErrorMessage = nil
        do {
            let promoted = try await port.promoteScratchToProject(sessionID, projectID)
            upsertSessionManifest(promoted)
            expandedProjectID = projectID
        } catch {
            lastErrorMessage = formatError(error)
        }
    }

    package func upsertSessionManifest(_ manifest: AgentSessionManifest) {
        if let index = sessions.firstIndex(where: { $0.sessionID == manifest.sessionID }) {
            guard sessions[index] != manifest else { return }
            sessions[index] = manifest
        } else {
            sessions.append(manifest)
        }
    }

    // MARK: - Внутренние хелперы состояния

    private func upsertProject(_ project: ProjectResourceConfig) {
        if let index = projects.firstIndex(where: { $0.id == project.id }) {
            projects[index] = project
        } else {
            projects.append(project)
        }
    }

    package static func previewMock() -> ProjectsStore {
        ProjectsStore(
            initialSnapshot: .previewSample,
            selectedSessionID: PresentationPreviewSeeds.projectSessionID,
            port: .previewMock
        )
    }
}
