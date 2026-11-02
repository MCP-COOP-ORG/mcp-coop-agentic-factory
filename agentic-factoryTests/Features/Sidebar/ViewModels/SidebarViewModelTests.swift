//
//  SidebarViewModelTests.swift
//  agentic-factoryTests
//  Features/Sidebar/ViewModels
//  Модульные SDD-тесты стейт-машины боковой панели (SidebarViewModel, SidebarCatalogBuilder, SidebarRelativeTimeFormatter): режимы ширины, двухуровневое дерево Projects, список Conversations, пин, архив, поиск, inline-переименование и системные действия (AC-1..AC-10)
//  Навигация для ИИ (Related Files):
//  - Тестируемая ViewModel: Features/Sidebar/ViewModels/SidebarViewModel.swift
//  - Построитель каталога и модели: Features/Sidebar/Models/SidebarCatalogBuilder.swift, Features/Sidebar/Models/SidebarItemModels.swift
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@MainActor
private final class MockWorkspaceSystemService: WorkspaceSystemIntegrating {
    var pickedDirectoryURL: URL?
    private(set) var revealedURLs: [URL] = []
    private(set) var copiedStrings: [String] = []

    func pickProjectDirectory() -> URL? { pickedDirectoryURL }
    func revealInFinder(url: URL) { revealedURLs.append(url) }
    func copyToPasteboard(_ text: String) { copiedStrings.append(text) }
}

@Suite("SidebarViewModel & Catalog SDD Tests (AC-1..AC-10)")
@MainActor
struct SidebarViewModelTests {
    private static let alphaProjectPath = "/tmp/alpha-project"
    private static let betaProjectPath = "/tmp/beta-project"
    private static let alphaProjectName = "alpha-project"
    private static let betaProjectName = "beta-project"
    private static let pinnedScratchTitle = "Pinned Scratch Chat"
    private static let recentScratchTitle = "Recent Scratch Chat"
    private static let archivedScratchTitle = "Archived Scratch Chat"
    private static let nestedProjectChatTitle = "Fix Seatbelt Profile"
    private static let renamedChatTitle = "  Renamed Seatbelt Chat  "
    private static let expectedTrimmedRenamedTitle = "Renamed Seatbelt Chat"
    private static let searchSeatbeltQuery = "seatbelt"
    private static let alphaUpdatedOffset: TimeInterval = -300
    private static let betaUpdatedOffset: TimeInterval = -60
    private static let nestedSessionOffset: TimeInterval = -10
    private static let recentScratchOffset: TimeInterval = -20
    private static let pinnedScratchOffset: TimeInterval = -600
    private static let archivedScratchOffset: TimeInterval = -5
    private static let justNowOffset: TimeInterval = -15
    private static let elevenMinutesOffset: TimeInterval = -660
    private static let fourHoursOffset: TimeInterval = -14_400
    private static let fourDaysOffset: TimeInterval = -345_600
    private static let expectedElevenMinutesText = "11m"
    private static let expectedFourHoursText = "4h"
    private static let expectedFourDaysText = "4d"

    @Test("Toggles sidebar mode, placement, search focus, and section expansion")
    func toggleModePlacementAndSearch() {
        let vm = SidebarViewModel()
        #expect(vm.mode == .expanded)
        #expect(vm.placement == .leading)

        vm.focusSearch()
        #expect(vm.isSearchFocused)
        vm.toggleSidebarMode()
        #expect(vm.mode == .compact)
        #expect(!vm.isSearchFocused)

        vm.focusSearch()
        #expect(vm.mode == .expanded)
        vm.searchQuery = Self.searchSeatbeltQuery
        vm.clearSearchQuery()
        #expect(vm.searchQuery.isEmpty)

        vm.toggleSidebarPlacement()
        #expect(vm.placement == .trailing)

        vm.mode = .compact
        vm.isProjectsExpanded = false
        vm.expandAndShowSection(.projects)
        #expect(vm.mode == .expanded)
        #expect(vm.isProjectsExpanded)
    }

    @Test("AC-1..AC-4, AC-6, AC-9, AC-10: Builds two-level Projects tree, standalone Conversations, Pin priority, Archive filter, Sort Order, and Search auto-expansion")
    func buildsProjectsAndConversationsCatalogWithFiltersAndSearch() {
        let vm = SidebarViewModel()
        let now = Date()
        let alphaURL = URL(fileURLWithPath: Self.alphaProjectPath, isDirectory: true)
        let betaURL = URL(fileURLWithPath: Self.betaProjectPath, isDirectory: true)

        let alphaProject = ProjectResourceConfig(
            name: Self.alphaProjectName,
            rootDirectoryURL: alphaURL,
            updatedAt: now.addingTimeInterval(Self.alphaUpdatedOffset)
        )
        let betaProject = ProjectResourceConfig(
            name: Self.betaProjectName,
            rootDirectoryURL: betaURL,
            updatedAt: now.addingTimeInterval(Self.betaUpdatedOffset)
        )

        let nestedSessionID = UUID()
        let nestedAuthority = WorkspaceAuthority(
            sessionID: nestedSessionID,
            mode: .projectFolder(bookmarkData: nil, displayPath: alphaProject.rootDirectoryPath),
            rootDirectoryURL: alphaURL
        )
        let nestedManifest = AgentSessionManifest(
            sessionID: nestedSessionID,
            title: Self.nestedProjectChatTitle,
            updatedAt: now.addingTimeInterval(Self.nestedSessionOffset),
            authority: nestedAuthority,
            projectID: alphaProject.id
        )

        let recentScratchID = UUID()
        let recentScratchManifest = AgentSessionManifest(
            sessionID: recentScratchID,
            title: Self.recentScratchTitle,
            updatedAt: now.addingTimeInterval(Self.recentScratchOffset),
            authority: WorkspaceAuthority(sessionID: recentScratchID, mode: .scratch(sessionID: recentScratchID), rootDirectoryURL: alphaURL)
        )

        let pinnedScratchID = UUID()
        let pinnedScratchManifest = AgentSessionManifest(
            sessionID: pinnedScratchID,
            title: Self.pinnedScratchTitle,
            updatedAt: now.addingTimeInterval(Self.pinnedScratchOffset),
            authority: WorkspaceAuthority(sessionID: pinnedScratchID, mode: .scratch(sessionID: pinnedScratchID), rootDirectoryURL: alphaURL),
            isPinned: true
        )

        let archivedScratchID = UUID()
        let archivedScratchManifest = AgentSessionManifest(
            sessionID: archivedScratchID,
            title: Self.archivedScratchTitle,
            updatedAt: now.addingTimeInterval(Self.archivedScratchOffset),
            authority: WorkspaceAuthority(sessionID: archivedScratchID, mode: .scratch(sessionID: archivedScratchID), rootDirectoryURL: alphaURL),
            isArchived: true
        )

        vm.applyCatalog(
            projects: [alphaProject, betaProject],
            manifests: [nestedManifest, recentScratchManifest, pinnedScratchManifest, archivedScratchManifest],
            activeSessionID: nestedSessionID
        )

        // 1. В режиме .recent проект alphaProject выше betaProject за счёт свежего вложенного разговора (-10с vs -60с)
        #expect(vm.filteredProjectItems.map(\.name) == [Self.alphaProjectName, Self.betaProjectName])
        #expect(vm.filteredProjectItems.first?.conversations.map(\.title) == [Self.nestedProjectChatTitle])

        // 2. Сортировка по имени (.name)
        vm.selectProjectSortOrder(.name)
        #expect(vm.filteredProjectItems.map(\.name) == [Self.alphaProjectName, Self.betaProjectName])

        // 3. В автономных разговорах закреплённый (isPinned) всегда выше более свежего обычного,
        // а архивный разговор вынесен в отдельную свёрнутую по умолчанию подпапку Archived (1)
        #expect(vm.filteredStandaloneConversations.map(\.title) == [Self.pinnedScratchTitle, Self.recentScratchTitle])
        #expect(vm.filteredArchivedStandaloneConversations.map(\.title) == [Self.archivedScratchTitle])
        #expect(!vm.isStandaloneArchivedExpanded)
        #expect(vm.expandedArchivedProjectIDs.isEmpty)

        vm.toggleStandaloneArchivedExpansion()
        #expect(vm.isStandaloneArchivedExpanded)
        vm.toggleStandaloneArchivedExpansion()
        #expect(!vm.isStandaloneArchivedExpanded)

        vm.toggleShowArchived()
        #expect(vm.isEffectiveStandaloneArchivedExpanded)
        vm.toggleShowArchived()
        #expect(!vm.isEffectiveStandaloneArchivedExpanded)

        // 4. Поиск по вложенному разговору автоматически раскрывает родительскую папку проекта
        vm.expandedProjectIDs.removeAll()
        vm.searchQuery = Self.searchSeatbeltQuery
        #expect(vm.filteredProjectItems.count == 1)
        #expect(vm.filteredProjectItems.first?.isExpanded == true)
        #expect(vm.filteredStandaloneConversations.isEmpty)
    }

    @Test("AC-6, AC-7, AC-8: Executes inline rename, pasteboard copy, Finder reveal, Project Settings, and Relative Time formatting")
    func executesProjectAndConversationActionsAndRelativeTimeFormatting() {
        let mockSystem = MockWorkspaceSystemService()
        let projectURL = URL(fileURLWithPath: Self.alphaProjectPath, isDirectory: true)
        mockSystem.pickedDirectoryURL = projectURL

        let vm = SidebarViewModel(systemService: mockSystem)
        var addedFolderURL: URL?
        var openedSettingsProject: ProjectResourceConfig?
        var renamedPair: (UUID, String)?

        vm.onAddProjectFolder = { addedFolderURL = $0 }
        vm.onOpenProjectSettings = { openedSettingsProject = $0 }
        vm.onRenameConversation = { renamedPair = ($0, $1) }

        vm.createNewProject()
        #expect(addedFolderURL == projectURL)

        let project = ProjectResourceConfig(name: Self.alphaProjectName, rootDirectoryURL: projectURL)
        vm.copyProjectName(project)
        vm.copyProjectPath(project)
        vm.revealProjectInFinder(project)
        vm.openProjectSettings(project)

        #expect(mockSystem.copiedStrings == [Self.alphaProjectName, project.rootDirectoryPath])
        #expect(mockSystem.revealedURLs.count == 1)
        #expect(openedSettingsProject == project)

        let item = SidebarConversationItem(
            id: UUID(),
            title: Self.recentScratchTitle,
            updatedAt: Date(),
            relativeTimeText: AppStrings.sidebarTimeJustNow,
            projectName: Self.alphaProjectName
        )
        vm.beginRenamingConversation(item)
        #expect(vm.renamingSessionID == item.id)
        vm.renameDraftText = Self.renamedChatTitle
        vm.commitRenameConversation()
        #expect(vm.renamingSessionID == nil)
        #expect(renamedPair?.0 == item.id)
        #expect(renamedPair?.1 == Self.expectedTrimmedRenamedTitle)

        let refDate = Date()
        #expect(SidebarRelativeTimeFormatter.format(from: refDate.addingTimeInterval(Self.justNowOffset), relativeTo: refDate) == AppStrings.sidebarTimeJustNow)
        #expect(SidebarRelativeTimeFormatter.format(from: refDate.addingTimeInterval(Self.elevenMinutesOffset), relativeTo: refDate) == Self.expectedElevenMinutesText)
        #expect(SidebarRelativeTimeFormatter.format(from: refDate.addingTimeInterval(Self.fourHoursOffset), relativeTo: refDate) == Self.expectedFourHoursText)
        #expect(SidebarRelativeTimeFormatter.format(from: refDate.addingTimeInterval(Self.fourDaysOffset), relativeTo: refDate) == Self.expectedFourDaysText)
    }
}
