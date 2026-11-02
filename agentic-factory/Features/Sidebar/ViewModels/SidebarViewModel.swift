//
//  SidebarViewModel.swift
//  MCP Coop: Agentic Factory
//  Features/Sidebar/ViewModels
//  Единая стейт-машина боковой панели: управление шириной, размещением, двухуровневым деревом Projects, списком Conversations, свёрнутыми по умолчанию папками Archived (N), поиском (⌘F), фильтрацией и контекстными действиями без импорта AppKit (AC-1..AC-10 / Clean Architecture / @Observable)
//  Навигация для ИИ (Related Files):
//  - Модели элементов сайдбара: Features/Sidebar/Models/SidebarItemModels.swift
//  - Строитель каталога и поиска: Features/Sidebar/Models/SidebarCatalogBuilder.swift
//  - Корневое представление: Features/Sidebar/Views/SidebarView.swift
//

import SwiftUI

/// Управляет состоянием боковой панели (`Expanded 300pt` / `Mini-Rail 52pt`),
/// деревом `Projects`, списком `Conversations`, свёрнутыми по умолчанию папками `Archived (N)`, поиском `⌘F` и контекстными меню (`AC-1..AC-10`).
@Observable
@MainActor
public final class SidebarViewModel: SidebarCommandHandling {
    private let systemService: (any WorkspaceSystemIntegrating)?

    public var mode: SidebarMode = .expanded
    public var placement: SidebarPlacement = .leading
    public var isProjectsExpanded: Bool = true
    public var isConversationsExpanded: Bool = true
    public var isSearchFocused: Bool = false
    public var searchQuery: String = ""

    public private(set) var projects: [ProjectResourceConfig] = []
    public private(set) var sessionManifests: [AgentSessionManifest] = []
    public private(set) var activeSessionID: UUID?
    public var expandedProjectIDs: Set<UUID> = []
    /// Раскрытые папки `Archived (N)` внутри проектов (всегда свёрнуты по умолчанию при открытии приложения).
    public var expandedArchivedProjectIDs: Set<UUID> = []
    /// Раскрыта ли папка `Archived (N)` в секции `Conversations` (всегда `false` по умолчанию при открытии приложения).
    public var isStandaloneArchivedExpanded: Bool = false
    public var projectFilterState = SidebarProjectFilterState()
    public var renamingSessionID: UUID?
    public var renameDraftText: String = ""

    public var onCreateNewConversation: (() -> Void)?
    public var onAddProjectFolder: ((URL) -> Void)?
    public var onDeleteProject: ((UUID) -> Void)?
    public var onOpenProjectSettings: ((ProjectResourceConfig) -> Void)?
    public var onCreateNewProjectConversation: ((ProjectResourceConfig) -> Void)?
    public var onSelectConversation: ((UUID) -> Void)?
    public var onRenameConversation: ((UUID, String) -> Void)?
    public var onTogglePinConversation: ((UUID) -> Void)?
    public var onToggleArchiveConversation: ((UUID) -> Void)?
    public var onToggleUnreadConversation: ((UUID) -> Void)?
    public var onDeleteConversation: ((UUID) -> Void)?
    public var onPromoteConversationToProject: ((UUID, ProjectResourceConfig) -> Void)?

    public init(
        systemService: (any WorkspaceSystemIntegrating)? = nil,
        onCreateNewConversation: (() -> Void)? = nil
    ) {
        self.systemService = systemService
        self.onCreateNewConversation = onCreateNewConversation
    }

    public var filteredProjectItems: [SidebarProjectItem] { builtCatalog.projectItems }
    public var filteredStandaloneConversations: [SidebarConversationItem] { builtCatalog.standaloneConversations }
    public var filteredArchivedStandaloneConversations: [SidebarConversationItem] { builtCatalog.archivedStandaloneConversations }
    public var isEffectiveStandaloneArchivedExpanded: Bool { builtCatalog.isStandaloneArchivedExpanded }

    private var builtCatalog: SidebarBuiltCatalog {
        SidebarCatalogBuilder.buildCatalog(
            projects: projects,
            manifests: sessionManifests,
            activeSessionID: activeSessionID,
            expandedProjectIDs: expandedProjectIDs,
            expandedArchivedProjectIDs: expandedArchivedProjectIDs,
            isStandaloneArchivedExpanded: isStandaloneArchivedExpanded,
            filterState: projectFilterState,
            searchQuery: searchQuery
        )
    }

    private var resolvedSystemService: any WorkspaceSystemIntegrating {
        systemService ?? MacOSWorkspaceSystemService()
    }

    // MARK: - Управление геометрией и поиском (⌘⌃S, ⌘⇧S, ⌘F)

    public func toggleSidebarMode() {
        withAnimation(AppAnimations.sidebarTransition) {
            if mode == .expanded { unfocusSearch(); mode = .compact } else { mode = .expanded }
        }
    }
    public func toggleSidebarPlacement() {
        withAnimation(AppAnimations.sidebarTransition) { placement.toggle() }
    }
    public func focusSearch() {
        withAnimation(AppAnimations.sidebarTransition) {
            if mode == .compact { mode = .expanded }
            isSearchFocused = true
        }
    }
    public func unfocusSearch() {
        guard isSearchFocused else { return }
        isSearchFocused = false
    }
    public func clearSearchQuery() {
        withAnimation(AppAnimations.microInteraction) { searchQuery = "" }
    }
    public func expandAndShowSection(_ section: SidebarSectionKind) {
        withAnimation(AppAnimations.sidebarTransition) {
            mode = .expanded
            switch section {
            case .projects: isProjectsExpanded = true
            case .conversations: isConversationsExpanded = true
            }
        }
    }

    // MARK: - Синхронизация каталога, папок проектов и папок Archived (N)

    public func applyCatalog(projects: [ProjectResourceConfig], manifests: [AgentSessionManifest], activeSessionID: UUID?) {
        let previousIDs = Set(self.projects.map(\.id))
        for project in projects where !previousIDs.contains(project.id) {
            expandedProjectIDs.insert(project.id)
        }
        if let activeSessionID,
           let activeManifest = manifests.first(where: { $0.sessionID == activeSessionID }),
           let matchedProject = SidebarCatalogBuilder.matchingProject(for: activeManifest, in: projects) {
            expandedProjectIDs.insert(matchedProject.id)
        }
        self.projects = projects
        self.sessionManifests = manifests
        self.activeSessionID = activeSessionID
    }

    public func createNewConversation() { unfocusSearch(); onCreateNewConversation?() }

    public func createNewProject() {
        unfocusSearch()
        guard let onAddProjectFolder, let selectedURL = resolvedSystemService.pickProjectDirectory() else { return }
        isProjectsExpanded = true
        onAddProjectFolder(selectedURL)
    }

    public func toggleProjectFilter() { unfocusSearch(); toggleShowArchived() }

    public func toggleProjectExpansion(projectID: UUID) {
        withAnimation(AppAnimations.microInteraction) {
            if expandedProjectIDs.contains(projectID) { expandedProjectIDs.remove(projectID) } else { expandedProjectIDs.insert(projectID) }
        }
    }

    public func toggleProjectArchivedExpansion(projectID: UUID) {
        withAnimation(AppAnimations.microInteraction) {
            if expandedArchivedProjectIDs.contains(projectID) {
                expandedArchivedProjectIDs.remove(projectID)
            } else {
                expandedArchivedProjectIDs.insert(projectID)
            }
        }
    }

    public func toggleStandaloneArchivedExpansion() {
        withAnimation(AppAnimations.microInteraction) {
            isStandaloneArchivedExpanded.toggle()
        }
    }

    public func selectProjectSortOrder(_ sortOrder: SidebarProjectSortOrder) {
        withAnimation(AppAnimations.microInteraction) { projectFilterState.sortOrder = sortOrder }
    }
    public func toggleShowArchived() {
        withAnimation(AppAnimations.microInteraction) {
            projectFilterState.showArchived.toggle()
            isStandaloneArchivedExpanded = projectFilterState.showArchived
        }
    }
    public func createNewConversation(in project: ProjectResourceConfig) {
        unfocusSearch()
        isProjectsExpanded = true
        expandedProjectIDs.insert(project.id)
        onCreateNewProjectConversation?(project)
    }

    public func copyProjectName(_ project: ProjectResourceConfig) { resolvedSystemService.copyToPasteboard(project.name) }
    public func copyProjectPath(_ project: ProjectResourceConfig) { resolvedSystemService.copyToPasteboard(project.rootDirectoryPath) }
    public func openProjectSettings(_ project: ProjectResourceConfig) { unfocusSearch(); onOpenProjectSettings?(project) }
    public func revealProjectInFinder(_ project: ProjectResourceConfig) {
        resolvedSystemService.revealInFinder(url: URL(fileURLWithPath: project.rootDirectoryPath, isDirectory: true))
    }
    public func deleteProject(id: UUID) {
        expandedProjectIDs.remove(id)
        expandedArchivedProjectIDs.remove(id)
        onDeleteProject?(id)
    }

    // MARK: - Действия со строками разговоров (AC-5, AC-6, AC-7)

    public func selectConversation(id: UUID) {
        unfocusSearch()
        if renamingSessionID != nil, renamingSessionID != id { cancelRenameConversation() }
        onSelectConversation?(id)
    }

    public func beginRenamingConversation(_ item: SidebarConversationItem) { renamingSessionID = item.id; renameDraftText = item.title }
    public func cancelRenameConversation() { renamingSessionID = nil; renameDraftText = "" }

    public func commitRenameConversation() {
        guard let sessionID = renamingSessionID else { return }
        let trimmed = renameDraftText.trimmedNonEmpty
        cancelRenameConversation()
        if let trimmed { onRenameConversation?(sessionID, trimmed) }
    }

    public func togglePinConversation(id: UUID) { onTogglePinConversation?(id) }
    public func toggleArchiveConversation(id: UUID) { onToggleArchiveConversation?(id) }
    public func toggleUnreadConversation(id: UUID) { onToggleUnreadConversation?(id) }
    public func copyConversationName(_ item: SidebarConversationItem) { resolvedSystemService.copyToPasteboard(item.title) }
    public func copyConversationID(_ item: SidebarConversationItem) { resolvedSystemService.copyToPasteboard(item.id.uuidString) }
    public func copyConversationProjectName(_ item: SidebarConversationItem) {
        guard let projectName = item.projectName else { return }
        resolvedSystemService.copyToPasteboard(projectName)
    }
    public func moveConversationToProject(conversationID: UUID, project: ProjectResourceConfig) {
        expandedProjectIDs.insert(project.id)
        onPromoteConversationToProject?(conversationID, project)
    }
    public func deleteConversation(id: UUID) {
        if renamingSessionID == id { cancelRenameConversation() }
        onDeleteConversation?(id)
    }
}
