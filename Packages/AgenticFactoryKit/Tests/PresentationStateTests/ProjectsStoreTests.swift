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
        store.setSearchQuery(ProjectsTestTokens.caseInsensitiveProjectQuery)
        #expect(store.pinnedSessions.isEmpty)
        #expect(store.standaloneActiveSessions.isEmpty)
        #expect(store.filteredProjects.map(\.id) == [PresentationPreviewSeeds.primaryProjectID])
        #expect(
            store.activeSessions(forProjectID: PresentationPreviewSeeds.primaryProjectID).map(\.sessionID)
                == [PresentationPreviewSeeds.projectSessionID]
        )

        // Регистронезависимый поиск по заголовку автономной Scratch-сессии.
        store.setSearchQuery(ProjectsTestTokens.caseInsensitiveScratchQuery)
        #expect(store.standaloneActiveSessions.map(\.sessionID) == [PresentationPreviewSeeds.scratchSessionID])
        #expect(store.pinnedSessions.isEmpty)

        store.setSearchQuery(ProjectsTestTokens.unmatchedQuery)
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
        store.setExpandedProjectID(nil)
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
            id: olderProjectID, name: "Alpha Project", rootDirectoryURL: alphaURL, updatedAt: t1
        )
        let newerProject = ProjectResourceConfig(
            id: newerProjectID, name: "Beta Project", rootDirectoryURL: betaURL, updatedAt: t1
        )
        let olderSession = makeScratchSession(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000201") ?? UUID(),
            title: "Older Alpha Run", date: t1, url: alphaURL, projectID: olderProjectID
        )
        let newerSession = makeScratchSession(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000202") ?? UUID(),
            title: "Fresh Beta Run", date: t3, url: betaURL, projectID: newerProjectID
        )
        let midSession = makeScratchSession(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000203") ?? UUID(),
            title: "Mid Beta Run", date: t2, url: betaURL, projectID: newerProjectID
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
    func `Running sessions and projects with running sessions sort to the top`() {
        let projectAID = UUID()
        let projectBID = UUID()
        let alphaURL = URL(fileURLWithPath: "/tmp/alpha", isDirectory: true)
        let betaURL = URL(fileURLWithPath: "/tmp/beta", isDirectory: true)
        let projectA = ProjectResourceConfig(id: projectAID, name: "Alpha", rootDirectoryURL: alphaURL)
        let projectB = ProjectResourceConfig(id: projectBID, name: "Beta", rootDirectoryURL: betaURL)

        let pinnedOld = makeScratchSession(
            id: UUID(),
            title: "Pinned",
            date: Date(timeIntervalSince1970: 200),
            url: URL(fileURLWithPath: "/tmp/beta"),
            projectID: projectBID
        )
        var pinnedSession = pinnedOld
        pinnedSession.isPinned = true

        let runningSession = makeScratchSession(
            id: UUID(),
            title: "Running",
            date: Date(timeIntervalSince1970: 100),
            url: URL(fileURLWithPath: "/tmp/beta"),
            projectID: projectBID
        )
        let alphaSession = makeScratchSession(
            id: UUID(),
            title: "Alpha Recent",
            date: Date(timeIntervalSince1970: 500),
            url: URL(fileURLWithPath: "/tmp/alpha"),
            projectID: projectAID
        )

        let store = ProjectsStore(
            initialSnapshot: ProjectsCatalogSnapshot(
                projects: [projectA, projectB],
                sessions: [alphaSession, pinnedSession, runningSession]
            ),
            selectedSessionID: alphaSession.sessionID
        )
        store.setRunningSessionIDs([runningSession.sessionID])

        #expect(store.isSessionRunning(runningSession.sessionID) == true)
        #expect(store.sortedProjects(matching: "").map(\.id) == [projectBID, projectAID])
        #expect(
            store.sortedProjectSessions(for: projectBID, isArchived: false, matching: "").map(\.sessionID)
                == [runningSession.sessionID, pinnedSession.sessionID]
        )
    }

    @Test
    func `setProjectMaxDelegationDepth clamps 0...3 and updates optimistically`() async {
        let projectID = UUID()
        let project = ProjectResourceConfig(
            id: projectID,
            name: "DepthProject",
            rootDirectoryURL: URL(fileURLWithPath: "/tmp/depth-project", isDirectory: true)
        )
        #expect(project.maxDelegationDepth == AgentToolTokens.defaultMaxDelegationDepth)

        var recordedDepths: [Int] = []
        let store = ProjectsStore(
            initialSnapshot: ProjectsCatalogSnapshot(projects: [project], sessions: []),
            port: ProjectsActionPort(
                setProjectMaxDelegationDepth: { id, depth in
                    recordedDepths.append(depth)
                    return ProjectResourceConfig(
                        id: id,
                        name: "DepthProject",
                        rootDirectoryURL: URL(fileURLWithPath: "/tmp/depth-project", isDirectory: true),
                        maxDelegationDepth: depth
                    )
                }
            )
        )

        await store.setProjectMaxDelegationDepth(id: projectID, maxDelegationDepth: 99)
        #expect(recordedDepths.last == AgentToolTokens.maxConfigurableDelegationDepth)
        #expect(store.projects.first?.maxDelegationDepth == AgentToolTokens.maxConfigurableDelegationDepth)

        await store.setProjectMaxDelegationDepth(id: projectID, maxDelegationDepth: -5)
        #expect(recordedDepths.last == AgentToolTokens.minDelegationDepth)
        #expect(store.projects.first?.maxDelegationDepth == AgentToolTokens.minDelegationDepth)
    }

    @Test
    func `adjacentActiveSessionID navigates canonical active list with boundary clamping and skips archived`() {
        let emptyStore = ProjectsStore()
        #expect(emptyStore.adjacentActiveSessionID(step: 1) == nil)
        #expect(emptyStore.adjacentActiveSessionID(step: -1) == nil)

        let projectID = UUID()
        let project = ProjectResourceConfig(
            id: projectID,
            name: "NavProject",
            rootDirectoryURL: URL(fileURLWithPath: "/tmp/nav-project", isDirectory: true)
        )
        let pinnedScratch = AgentSessionManifest(
            sessionID: UUID(),
            title: "Pinned Scratch",
            updatedAt: Date(timeIntervalSince1970: 100),
            authority: PresentationPreviewSeeds.makeScratchAuthority(sessionID: UUID()),
            isPinned: true
        )
        let regularScratch = AgentSessionManifest(
            sessionID: UUID(),
            title: "Regular Scratch",
            updatedAt: Date(timeIntervalSince1970: 200),
            authority: PresentationPreviewSeeds.makeScratchAuthority(sessionID: UUID())
        )
        let projectSession = AgentSessionManifest(
            sessionID: UUID(),
            title: "Project Chat",
            updatedAt: Date(timeIntervalSince1970: 300),
            authority: PresentationPreviewSeeds.makeProjectAuthority(sessionID: UUID(), project: project),
            projectID: projectID
        )
        let archivedSession = AgentSessionManifest(
            sessionID: UUID(),
            title: "Archived Chat",
            updatedAt: Date(timeIntervalSince1970: 400),
            authority: PresentationPreviewSeeds.makeScratchAuthority(sessionID: UUID()),
            isArchived: true
        )

        let store = ProjectsStore(
            initialSnapshot: ProjectsCatalogSnapshot(
                projects: [project],
                sessions: [archivedSession, regularScratch, projectSession, pinnedScratch]
            )
        )

        // При отсутствии выбора: шаг вперёд выбирает первую активную (pinned), шаг назад — последнюю (project).
        #expect(store.adjacentActiveSessionID(step: 1) == pinnedScratch.sessionID)
        #expect(store.adjacentActiveSessionID(step: -1) == projectSession.sessionID)

        store.selectSession(pinnedScratch.sessionID)
        #expect(store.adjacentActiveSessionID(step: -1) == pinnedScratch.sessionID)
        #expect(store.adjacentActiveSessionID(step: 1) == regularScratch.sessionID)

        store.selectSession(regularScratch.sessionID)
        #expect(store.adjacentActiveSessionID(step: 1) == projectSession.sessionID)
        #expect(store.adjacentActiveSessionID(step: -1) == pinnedScratch.sessionID)

        store.selectSession(projectSession.sessionID)
        #expect(store.adjacentActiveSessionID(step: 1) == projectSession.sessionID)
        #expect(store.adjacentActiveSessionID(step: -1) == regularScratch.sessionID)
    }

    private func makeScratchSession(
        id: UUID,
        title: String,
        date: Date,
        url: URL,
        projectID: UUID
    ) -> AgentSessionManifest {
        AgentSessionManifest(
            sessionID: id,
            title: title,
            createdAt: date,
            updatedAt: date,
            authority: WorkspaceAuthority(
                sessionID: id,
                mode: .scratch(sessionID: id),
                rootDirectoryURL: url
            ),
            projectID: projectID
        )
    }
}
