// ABOUTME: PresentationStateTests/ProjectsStoreTests.swift
// ROLE: Модульные тесты группировки сессий, регистронезависимого поиска и жизненного цикла ProjectsStore.
// BOUNDARIES: Запрещены обращения к файловой системе, NSOpenPanel и живым сервисам EngineRuntime.
// CONTEXT: Тестовый сьют PresentationStateTests пакета AgenticFactoryKit.

import Domain
import Foundation
import PresentationState
import Testing

private enum ProjectsTestTokens {
    static let caseInsensitiveProjectQuery = "AGENTIC-FACTORY"
    static let caseInsensitiveScratchQuery = "concurrency"
    static let unmatchedQuery = "non-existent-token-xyz"
    static let createdScratchTitle = "Fresh Scratch Investigation"
    static let renamedScratchTitle = "  Promoted Architecture Session  "
    static let expectedTrimmedTitle = "Promoted Architecture Session"
}

@Suite("ProjectsStore Catalog Grouping, Search & Promotion")
struct ProjectsStoreTests {
    @Test
    func `ProjectsStore partitions pinned, standalone, project-scoped, and archived sessions with case-insensitive search`() {
        let store = ProjectsStore.previewMock()

        #expect(store.projects.count == 2)
        // Во вкладке Conversations (pinnedSessions) отображаются только автономные Scratch-пины, а проектные пины
        // остаются внутри своего проекта.
        #expect(store.pinnedSessions.isEmpty)
        #expect(store.standaloneActiveSessions.map(\.sessionID) == [PresentationPreviewSeeds.scratchSessionID])
        #expect(store.archivedSessions.map(\.sessionID) == [PresentationPreviewSeeds.archivedSessionID])
        #expect(
            store.activeSessions(forProjectID: PresentationPreviewSeeds.primaryProjectID).map(\.sessionID)
                == [PresentationPreviewSeeds.projectSessionID]
        )
        #expect(store.activeSessions(forProjectID: PresentationPreviewSeeds.secondaryProjectID).isEmpty)

        // Регистронезависимый поиск по имени проекта находит проект и его привязанные сессии.
        store.searchQuery = ProjectsTestTokens.caseInsensitiveProjectQuery
        #expect(store.pinnedSessions.isEmpty)
        #expect(store.standaloneActiveSessions.isEmpty)
        #expect(store.filteredProjects.map(\.id) == [PresentationPreviewSeeds.primaryProjectID])
        #expect(
            store.activeSessions(forProjectID: PresentationPreviewSeeds.primaryProjectID).map(\.sessionID)
                == [PresentationPreviewSeeds.projectSessionID]
        )

        // Регистронезависимый поиск по заголовку автономной Scratch-сессии.
        store.searchQuery = ProjectsTestTokens.caseInsensitiveScratchQuery
        #expect(store.standaloneActiveSessions.map(\.sessionID) == [PresentationPreviewSeeds.scratchSessionID])
        #expect(store.pinnedSessions.isEmpty)

        store.searchQuery = ProjectsTestTokens.unmatchedQuery
        #expect(store.standaloneActiveSessions.isEmpty)
        #expect(store.archivedSessions.isEmpty)
    }

    @Test
    func `ProjectsStore handles scratch creation, rename, Scratch -> Project promotion, deletion, and onSessionSelected`(
    ) async throws {
        let scratchID = UUID()
        let targetProject = PresentationPreviewSeeds.sampleProjects[1]

        var port = ProjectsActionPort.noop
        port.loadCatalog = { .previewSample }
        port.createScratchSession = {
            AgentSessionManifest(
                sessionID: scratchID,
                title: ProjectsTestTokens.createdScratchTitle,
                authority: PresentationPreviewSeeds.makeScratchAuthority(sessionID: scratchID)
            )
        }
        port.renameSession = { id, title in
            AgentSessionManifest(
                sessionID: id,
                title: title,
                authority: PresentationPreviewSeeds.makeScratchAuthority(sessionID: id),
                isCustomTitle: true
            )
        }
        port.promoteScratchToProject = { id, projectID in
            AgentSessionManifest(
                sessionID: id,
                title: ProjectsTestTokens.expectedTrimmedTitle,
                authority: PresentationPreviewSeeds.makeProjectAuthority(sessionID: id, project: targetProject),
                projectID: projectID,
                isCustomTitle: true
            )
        }

        var selectedHistory: [UUID?] = []
        let store = ProjectsStore(port: port) { selectedHistory.append($0) }
        await store.loadCatalog()

        let created = try #require(await store.createScratchSession())
        #expect(created.sessionID == scratchID)
        #expect(store.selectedSessionID == scratchID)
        #expect(selectedHistory == [scratchID])
        #expect(store.standaloneActiveSessions.contains(where: { $0.sessionID == scratchID }))

        // Повторный выбор уже активной сессии не дублирует вызов хука onSessionSelected.
        store.selectSession(scratchID)
        #expect(selectedHistory.count == 1)

        await store.renameSession(id: scratchID, newTitle: ProjectsTestTokens.renamedScratchTitle)
        #expect(store.selectedSession?.title == ProjectsTestTokens.expectedTrimmedTitle)

        // Сворачиваем целевой проект заранее, чтобы убедиться, что промоушен раскрывает его автоматически.
        store.expandedProjectID = nil
        await store.promoteScratchToProject(sessionID: scratchID, projectID: targetProject.id)

        #expect(store.expandedProjectID == targetProject.id)
        #expect(!store.standaloneActiveSessions.contains(where: { $0.sessionID == scratchID }))
        #expect(store.activeSessions(forProjectID: targetProject.id).map(\.sessionID) == [scratchID])

        // Удаление выбранной сессии автоматически выбирает следующую активную сессию и вызывает onSessionSelected.
        await store.deleteSession(id: scratchID)
        #expect(store.selectedSessionID == PresentationPreviewSeeds.projectSessionID)
        #expect(selectedHistory == [scratchID, PresentationPreviewSeeds.projectSessionID])
    }

    @Test
    func `ProjectsStore sortedProjects, sortedProjectSessions, and sortedSessions order recent-first and filter accurately`() {
        let olderProjectID = UUID(uuidString: "00000000-0000-0000-0000-000000000101") ?? UUID()
        let newerProjectID = UUID(uuidString: "00000000-0000-0000-0000-000000000102") ?? UUID()
        let t1 = Date(timeIntervalSince1970: 1000)
        let t2 = Date(timeIntervalSince1970: 2000)
        let t3 = Date(timeIntervalSince1970: 3000)

        let alphaURL = URL(fileURLWithPath: "/tmp/alpha", isDirectory: true)
        let betaURL = URL(fileURLWithPath: "/tmp/beta", isDirectory: true)
        let olderProject = ProjectResourceConfig(
            id: olderProjectID,
            name: "Alpha Project",
            rootDirectoryURL: alphaURL,
            updatedAt: t1
        )
        let newerProject = ProjectResourceConfig(
            id: newerProjectID,
            name: "Beta Project",
            rootDirectoryURL: betaURL,
            updatedAt: t1
        )
        let olderSessionID = UUID(uuidString: "00000000-0000-0000-0000-000000000201") ?? UUID()
        let newerSessionID = UUID(uuidString: "00000000-0000-0000-0000-000000000202") ?? UUID()
        let midSessionID = UUID(uuidString: "00000000-0000-0000-0000-000000000203") ?? UUID()
        let olderSession = AgentSessionManifest(
            sessionID: olderSessionID,
            title: "Older Alpha Run",
            createdAt: t1,
            updatedAt: t1,
            authority: WorkspaceAuthority(
                sessionID: olderSessionID,
                mode: .scratch(sessionID: olderSessionID),
                rootDirectoryURL: alphaURL
            ),
            projectID: olderProjectID
        )
        let newerSession = AgentSessionManifest(
            sessionID: newerSessionID,
            title: "Fresh Beta Run",
            createdAt: t3,
            updatedAt: t3,
            authority: WorkspaceAuthority(
                sessionID: newerSessionID,
                mode: .scratch(sessionID: newerSessionID),
                rootDirectoryURL: betaURL
            ),
            projectID: newerProjectID
        )
        let midSession = AgentSessionManifest(
            sessionID: midSessionID,
            title: "Mid Beta Run",
            createdAt: t2,
            updatedAt: t2,
            authority: WorkspaceAuthority(
                sessionID: midSessionID,
                mode: .scratch(sessionID: midSessionID),
                rootDirectoryURL: betaURL
            ),
            projectID: newerProjectID
        )

        let store = ProjectsStore(
            initialSnapshot: ProjectsCatalogSnapshot(
                projects: [olderProject, newerProject],
                sessions: [olderSession, midSession, newerSession]
            ),
            port: .noop
        )

        #expect(store.sortedProjects(matching: "").map(\.id) == [newerProjectID, olderProjectID])
        #expect(store.sortedProjects(matching: "alpha").map(\.id) == [olderProjectID])
        #expect(
            store.sortedProjectSessions(for: newerProjectID, isArchived: false, matching: "").map(\.sessionID)
                == [newerSession.sessionID, midSession.sessionID]
        )
        #expect(
            store.sortedSessions(matching: "Run").map(\.sessionID)
                == [newerSession.sessionID, midSession.sessionID, olderSession.sessionID]
        )
    }

    @Test
    func `Single-project accordion, 3-char search threshold, pinning inside project, and archive auto-switch`() async {
        let projectAID = UUID(uuidString: "00000000-0000-0000-0000-000000000301") ?? UUID()
        let projectBID = UUID(uuidString: "00000000-0000-0000-0000-000000000302") ?? UUID()
        let urlA = URL(fileURLWithPath: "/tmp/proj-a", isDirectory: true)
        let urlB = URL(fileURLWithPath: "/tmp/proj-b", isDirectory: true)
        let t1 = Date(timeIntervalSince1970: 1000)
        let t2 = Date(timeIntervalSince1970: 2000)
        let t3 = Date(timeIntervalSince1970: 3000)

        let projectA = ProjectResourceConfig(id: projectAID, name: "Zulu App", rootDirectoryURL: urlA, updatedAt: t1)
        let projectB = ProjectResourceConfig(
            id: projectBID,
            name: "Alpha Engine",
            rootDirectoryURL: urlB,
            updatedAt: t1
        )

        let sessionA1ID = UUID(uuidString: "00000000-0000-0000-0000-000000000401") ?? UUID()
        let sessionA2ID = UUID(uuidString: "00000000-0000-0000-0000-000000000402") ?? UUID()
        let sessionB1ID = UUID(uuidString: "00000000-0000-0000-0000-000000000403") ?? UUID()
        let archivedB2ID = UUID(uuidString: "00000000-0000-0000-0000-000000000404") ?? UUID()
        let scratchPinnedID = UUID(uuidString: "00000000-0000-0000-0000-000000000405") ?? UUID()

        let sessionA1 = AgentSessionManifest(
            sessionID: sessionA1ID,
            title: "Pinned Older",
            createdAt: t1,
            updatedAt: t1,
            authority: WorkspaceAuthority(
                sessionID: sessionA1ID,
                mode: .projectFolder(bookmarkData: nil, displayPath: urlA.path),
                rootDirectoryURL: urlA
            ),
            projectID: projectAID,
            isPinned: true
        )
        let sessionA2 = AgentSessionManifest(
            sessionID: sessionA2ID,
            title: "Latest Unpinned",
            createdAt: t3,
            updatedAt: t3,
            authority: WorkspaceAuthority(
                sessionID: sessionA2ID,
                mode: .projectFolder(bookmarkData: nil, displayPath: urlA.path),
                rootDirectoryURL: urlA
            ),
            projectID: projectAID
        )
        // Не-Scratch сессия с projectID == nil для проверки fallback-матчинга по пути.
        let sessionB1 = AgentSessionManifest(
            sessionID: sessionB1ID,
            title: "Fallback Matched",
            createdAt: t2,
            updatedAt: t2,
            authority: WorkspaceAuthority(
                sessionID: sessionB1ID,
                mode: .projectFolder(bookmarkData: nil, displayPath: urlB.path),
                rootDirectoryURL: urlB
            ),
            projectID: nil
        )
        let archivedB2 = AgentSessionManifest(
            sessionID: archivedB2ID,
            title: "Hidden Archive Match",
            createdAt: t1,
            updatedAt: t1,
            authority: WorkspaceAuthority(
                sessionID: archivedB2ID,
                mode: .projectFolder(bookmarkData: nil, displayPath: urlB.path),
                rootDirectoryURL: urlB
            ),
            projectID: projectBID,
            isArchived: true
        )
        let scratchPinned = AgentSessionManifest(
            sessionID: scratchPinnedID,
            title: "Scratch Pinned",
            createdAt: t2,
            updatedAt: t2,
            authority: WorkspaceAuthority(
                sessionID: scratchPinnedID,
                mode: .scratch(sessionID: scratchPinnedID),
                rootDirectoryURL: urlA
            ),
            projectID: nil,
            isPinned: true
        )

        var port = ProjectsActionPort.noop
        port.setSessionArchived = { id, isArchived in
            if id == sessionA2ID {
                return AgentSessionManifest(
                    sessionID: sessionA2ID,
                    title: "Latest Unpinned",
                    createdAt: t3,
                    updatedAt: t3,
                    authority: sessionA2.authority,
                    projectID: projectAID,
                    isArchived: isArchived
                )
            }
            return sessionA1
        }
        port.addProjectAllowedDomain = { id, domain in
            ProjectResourceConfig(
                id: id,
                name: projectA.name,
                rootDirectoryURL: urlA,
                allowedNetworkDomains: [domain]
            )
        }

        let store = ProjectsStore(
            initialSnapshot: ProjectsCatalogSnapshot(
                projects: [projectA, projectB],
                sessions: [sessionA1, sessionA2, sessionB1, archivedB2, scratchPinned]
            ),
            selectedSessionID: sessionA2ID,
            port: port
        )

        // 1. Аккордеон: при старте раскрыт только проект активной сессии; активный проект не схлопывается при хождении
        // по другим.
        #expect(store.expandedProjectID == projectAID)
        #expect(store.activeProjectID == projectAID)
        #expect(store.isProjectExpanded(projectAID))
        #expect(!store.isProjectExpanded(projectBID))

        store.toggleProjectExpansion(projectAID)
        #expect(store.isProjectExpanded(projectAID))

        store.toggleProjectExpansion(projectBID)
        #expect(store.expandedProjectID == projectBID)
        #expect(store.isProjectExpanded(projectAID))
        #expect(store.isProjectExpanded(projectBID))

        store.toggleProjectExpansion(projectBID)
        #expect(store.expandedProjectID == nil)
        #expect(store.isProjectExpanded(projectAID))
        #expect(!store.isProjectExpanded(projectBID))

        // 2. Порог поиска < 3 не фильтрует и не раскрывает проекты.
        store.searchQuery = "Al"
        #expect(!store.isSearchActive)
        #expect(store.filteredProjects.count == 2)
        #expect(!store.isProjectExpanded(projectBID))

        // 3. Поиск >= 3 фильтрует и автоматически раскрывает все совпавшие проекты и архивы.
        store.searchQuery = "Hidden"
        #expect(store.isSearchActive)
        #expect(store.filteredProjects.map(\.id) == [projectBID])
        #expect(store.isProjectExpanded(projectBID))
        #expect(store.isProjectArchivedExpanded(projectBID))
        store.searchQuery = ""

        // 4. Пины внутри проекта идут первыми, а проектные пины не попадают во вкладку Conversations.
        #expect(store.activeSessions(forProjectID: projectAID).map(\.sessionID) == [sessionA1ID, sessionA2ID])
        #expect(store.pinnedSessions.map(\.sessionID) == [scratchPinnedID])

        // 5. Fallback-матчинг по пути для не-Scratch сессий.
        #expect(store.activeSessions(forProjectID: projectBID).map(\.sessionID) == [sessionB1ID])

        // 6. Сортировка Name vs Recent.
        #expect(store.filteredProjects.map(\.id) == [projectAID, projectBID])
        store.sortOrder = .name
        #expect(store.filteredProjects.map(\.id) == [projectBID, projectAID])

        // 7. Архивация активной сессии автоматически переключает выбор на оставшуюся сессию в том же проекте.
        await store.setSessionArchived(id: sessionA2ID, isArchived: true)
        #expect(store.selectedSessionID == sessionA1ID)

        // 8. Добавление домена проекта обновляет модель.
        await store.addAllowedNetworkDomain("api.openai.com", projectID: projectAID)
        #expect(store.projects.first(where: { $0.id == projectAID })?.allowedNetworkDomains == ["api.openai.com"])
    }

    @Test
    func `Removing project removes its sessions without leaking to Conversations, and empty chats do not duplicate`(
    ) async {
        let projectAID = UUID()
        let projectBID = UUID()
        let sessionA1ID = UUID()
        let sessionB1ID = UUID()
        let urlA = URL(fileURLWithPath: "/tmp/remove-alpha", isDirectory: true)
        let urlB = URL(fileURLWithPath: "/tmp/remove-beta", isDirectory: true)

        let projectA = ProjectResourceConfig(id: projectAID, name: "Alpha", rootDirectoryURL: urlA)
        let projectB = ProjectResourceConfig(id: projectBID, name: "Beta", rootDirectoryURL: urlB)
        let sessionA1 = AgentSessionManifest(
            sessionID: sessionA1ID,
            title: "Alpha Session",
            authority: WorkspaceAuthority(
                sessionID: sessionA1ID,
                mode: .projectFolder(bookmarkData: nil, displayPath: urlA.path),
                rootDirectoryURL: urlA
            ),
            projectID: projectAID
        )
        let sessionB1 = AgentSessionManifest(
            sessionID: sessionB1ID,
            title: "Beta Session",
            authority: WorkspaceAuthority(
                sessionID: sessionB1ID,
                mode: .projectFolder(bookmarkData: nil, displayPath: urlB.path),
                rootDirectoryURL: urlB
            ),
            projectID: projectBID
        )

        var emptySessionIDs: Set<UUID> = []
        var createCount = 0
        let port = ProjectsActionPort(
            createProjectSession: { projectID in
                createCount += 1
                let newID = UUID()
                emptySessionIDs.insert(newID)
                let root = projectID == projectAID ? urlA : urlB
                return AgentSessionManifest(
                    sessionID: newID,
                    title: "New Session",
                    authority: WorkspaceAuthority(
                        sessionID: newID,
                        mode: .projectFolder(bookmarkData: nil, displayPath: root.path),
                        rootDirectoryURL: root
                    ),
                    projectID: projectID
                )
            },
            createScratchSession: {
                createCount += 1
                let newID = UUID()
                emptySessionIDs.insert(newID)
                return AgentSessionManifest(
                    sessionID: newID,
                    title: "New Scratch",
                    authority: WorkspaceAuthority(
                        sessionID: newID,
                        mode: .scratch(sessionID: newID),
                        rootDirectoryURL: URL(fileURLWithPath: "/tmp/scratch-\(newID.uuidString)", isDirectory: true)
                    )
                )
            },
            isSessionEmpty: { sessionID in
                emptySessionIDs.contains(sessionID)
            }
        )

        let store = ProjectsStore(
            initialSnapshot: ProjectsCatalogSnapshot(
                projects: [projectA, projectB],
                sessions: [sessionA1, sessionB1]
            ),
            selectedSessionID: sessionA1ID,
            port: port
        )

        // 1. Удаление проекта A удаляет его сессии и переключает выбор на оставшуюся сессию, не перенося A1 в
        // Conversations.
        await store.removeProject(id: projectAID)
        #expect(store.projects.map(\.id) == [projectBID])
        #expect(store.sessions.map(\.sessionID) == [sessionB1ID])
        #expect(store.standaloneActiveSessions.isEmpty)
        #expect(store.selectedSessionID == sessionB1ID)

        // 2. Создание нового пустого чата в проекте B не плодит дубликаты при повторном нажатии.
        let createdProjectChat = await store.createProjectSession(projectID: projectBID)
        let duplicateProjectChat = await store.createProjectSession(projectID: projectBID)
        #expect(createdProjectChat != nil)
        #expect(duplicateProjectChat?.sessionID == createdProjectChat?.sessionID)
        #expect(createCount == 1)

        // 3. Создание нового пустого Scratch-чата очищает предыдущий пустой проектный чат и не плодит дубликаты в
        // Conversations.
        let createdScratch = await store.createScratchSession()
        let duplicateScratch = await store.createScratchSession()
        #expect(createdScratch != nil)
        #expect(duplicateScratch?.sessionID == createdScratch?.sessionID)
        #expect(createCount == 2)
        #expect(!store.sessions.contains(where: { $0.sessionID == createdProjectChat?.sessionID }))
    }
}
