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
    @Test("ProjectsStore partitions pinned, standalone, project-scoped, and archived sessions with case-insensitive search")
    func groupingAndCaseInsensitiveFiltering() {
        let store = ProjectsStore.previewMock()

        #expect(store.projects.count == 2)
        #expect(store.pinnedSessions.map(\.sessionID) == [PresentationPreviewSeeds.projectSessionID])
        #expect(store.standaloneActiveSessions.map(\.sessionID) == [PresentationPreviewSeeds.scratchSessionID])
        #expect(store.archivedSessions.map(\.sessionID) == [PresentationPreviewSeeds.archivedSessionID])
        #expect(
            store.activeSessions(forProjectID: PresentationPreviewSeeds.primaryProjectID).map(\.sessionID)
                == [PresentationPreviewSeeds.projectSessionID]
        )
        #expect(store.activeSessions(forProjectID: PresentationPreviewSeeds.secondaryProjectID).isEmpty)

        // Регистронезависимый поиск по имени проекта находит привязанные к нему сессии.
        store.searchQuery = ProjectsTestTokens.caseInsensitiveProjectQuery
        #expect(store.pinnedSessions.count == 1)
        #expect(store.standaloneActiveSessions.isEmpty)
        #expect(store.filteredProjects.map(\.id) == [PresentationPreviewSeeds.primaryProjectID])

        // Регистронезависимый поиск по заголовку автономной Scratch-сессии.
        store.searchQuery = ProjectsTestTokens.caseInsensitiveScratchQuery
        #expect(store.standaloneActiveSessions.map(\.sessionID) == [PresentationPreviewSeeds.scratchSessionID])
        #expect(store.pinnedSessions.isEmpty)

        store.searchQuery = ProjectsTestTokens.unmatchedQuery
        #expect(store.standaloneActiveSessions.isEmpty)
        #expect(store.archivedSessions.isEmpty)
    }

    @Test("ProjectsStore handles scratch creation, rename, Scratch -> Project promotion, deletion, and onSessionSelected")
    func scratchLifecyclePromotionAndSelectionHook() async throws {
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
        store.expandedProjectIDs.remove(targetProject.id)
        await store.promoteScratchToProject(sessionID: scratchID, projectID: targetProject.id)

        #expect(store.expandedProjectIDs.contains(targetProject.id))
        #expect(!store.standaloneActiveSessions.contains(where: { $0.sessionID == scratchID }))
        #expect(store.activeSessions(forProjectID: targetProject.id).map(\.sessionID) == [scratchID])

        // Удаление выбранной сессии автоматически выбирает следующую активную сессию и вызывает onSessionSelected.
        await store.deleteSession(id: scratchID)
        #expect(store.selectedSessionID == PresentationPreviewSeeds.projectSessionID)
        #expect(selectedHistory == [scratchID, PresentationPreviewSeeds.projectSessionID])
    }

    @Test("ProjectsStore sortedProjects, sortedProjectSessions, and sortedSessions order recent-first and filter accurately")
    func sortedProjectionsOrderRecentFirstAndFilter() {
        let olderProjectID = UUID(uuidString: "00000000-0000-0000-0000-000000000101") ?? UUID()
        let newerProjectID = UUID(uuidString: "00000000-0000-0000-0000-000000000102") ?? UUID()
        let t1 = Date(timeIntervalSince1970: 1_000)
        let t2 = Date(timeIntervalSince1970: 2_000)
        let t3 = Date(timeIntervalSince1970: 3_000)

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
            authority: WorkspaceAuthority(sessionID: olderSessionID, mode: .scratch(sessionID: olderSessionID), rootDirectoryURL: alphaURL),
            projectID: olderProjectID
        )
        let newerSession = AgentSessionManifest(
            sessionID: newerSessionID,
            title: "Fresh Beta Run",
            createdAt: t3,
            updatedAt: t3,
            authority: WorkspaceAuthority(sessionID: newerSessionID, mode: .scratch(sessionID: newerSessionID), rootDirectoryURL: betaURL),
            projectID: newerProjectID
        )
        let midSession = AgentSessionManifest(
            sessionID: midSessionID,
            title: "Mid Beta Run",
            createdAt: t2,
            updatedAt: t2,
            authority: WorkspaceAuthority(sessionID: midSessionID, mode: .scratch(sessionID: midSessionID), rootDirectoryURL: betaURL),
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
}
