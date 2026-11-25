// ABOUTME: PresentationStateTests/ProjectsStoreSearchAndArchiveTests.swift
// ROLE: Модульные тесты аккордеона проектов, поиска, пинов, архивации и удаления проектов в ProjectsStore.
// BOUNDARIES: Запрещены обращения к файловой системе и таргетам Engine*.
// CONTEXT: Тестовый сьют PresentationStateTests пакета AgenticFactoryKit.

import Domain
import Foundation
@testable import PresentationState
import Testing

@MainActor
@Suite("ProjectsStore Search & Archive")
struct ProjectsStoreSearchAndArchiveTests {
    @Test
    func `Single-project accordion, 3-char search threshold, pinning inside project, and archive auto-switch`() async {
        let fixture = makeAccordionAndArchiveFixture()
        let store = ProjectsStore(
            initialSnapshot: fixture.snapshot,
            selectedSessionID: fixture.sessionA2ID,
            port: fixture.port
        )

        assertAccordionExpansionBehavior(
            store: store,
            projectAID: fixture.projectAID,
            projectBID: fixture.projectBID
        )

        // 2. Порог поиска < 3 не фильтрует и не раскрывает проекты.
        store.setSearchQuery("Al")
        #expect(!store.isSearchActive)
        #expect(store.filteredProjects.count == 2)
        #expect(!store.isProjectExpanded(fixture.projectBID))

        // 3. Поиск >= 3 фильтрует и автоматически раскрывает все совпавшие проекты и архивы.
        store.setSearchQuery("Hidden")
        #expect(store.isSearchActive)
        #expect(store.filteredProjects.map(\.id) == [fixture.projectBID])
        #expect(store.isProjectExpanded(fixture.projectBID))
        #expect(store.isProjectArchivedExpanded(fixture.projectBID))
        store.setSearchQuery("")

        // 4. Пины внутри проекта идут первыми, а проектные пины не попадают во вкладку Conversations.
        #expect(
            store.activeSessions(forProjectID: fixture.projectAID).map(\.sessionID)
                == [fixture.sessionA1ID, fixture.sessionA2ID]
        )
        #expect(store.pinnedSessions.map(\.sessionID) == [fixture.scratchPinnedID])

        // 5. Fallback-матчинг по пути для не-Scratch сессий.
        #expect(store.activeSessions(forProjectID: fixture.projectBID).map(\.sessionID) == [fixture.sessionB1ID])

        // 6. Сортировка Name vs Recent.
        #expect(store.filteredProjects.map(\.id) == [fixture.projectAID, fixture.projectBID])
        store.setSortOrder(.name)
        #expect(store.filteredProjects.map(\.id) == [fixture.projectBID, fixture.projectAID])

        // 7. Архивация активной сессии автоматически переключает выбор на оставшуюся сессию в том же проекте.
        await store.setSessionArchived(id: fixture.sessionA2ID, isArchived: true)
        #expect(store.selectedSessionID == fixture.sessionA1ID)

        // 8. Добавление домена проекта обновляет модель.
        await store.addAllowedNetworkDomain("api.openai.com", projectID: fixture.projectAID)
        #expect(
            store.projects.first(where: { $0.id == fixture.projectAID })?.allowedNetworkDomains
                == ["api.openai.com"]
        )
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
        let sessionA1 = makeProjectSession(id: sessionA1ID, title: "Alpha Session", projectID: projectAID, url: urlA)
        let sessionB1 = makeProjectSession(id: sessionB1ID, title: "Beta Session", projectID: projectBID, url: urlB)

        var createCount = 0
        let port = makeEmptyChatDedupPort(
            projectAID: projectAID,
            urlA: urlA,
            urlB: urlB,
            onCreate: { createCount += 1 }
        )

        let store = ProjectsStore(
            initialSnapshot: ProjectsCatalogSnapshot(
                projects: [projectA, projectB],
                sessions: [sessionA1, sessionB1]
            ),
            selectedSessionID: sessionA1ID,
            port: port
        )

        await store.removeProject(id: projectAID)
        #expect(store.projects.map(\.id) == [projectBID])
        #expect(store.sessions.map(\.sessionID) == [sessionB1ID])
        #expect(store.standaloneActiveSessions.isEmpty)
        #expect(store.selectedSessionID == sessionB1ID)

        let createdProjectChat = await store.createProjectSession(projectID: projectBID)
        let duplicateProjectChat = await store.createProjectSession(projectID: projectBID)
        #expect(createdProjectChat != nil)
        #expect(duplicateProjectChat?.sessionID == createdProjectChat?.sessionID)
        #expect(createCount == 1)

        let createdScratch = await store.createScratchSession()
        let duplicateScratch = await store.createScratchSession()
        #expect(createdScratch != nil)
        #expect(duplicateScratch?.sessionID == createdScratch?.sessionID)
        #expect(createCount == 2)
        #expect(!store.sessions.contains(where: { $0.sessionID == createdProjectChat?.sessionID }))
    }

    private struct AccordionFixture {
        let projectAID: UUID
        let projectBID: UUID
        let sessionA1ID: UUID
        let sessionA2ID: UUID
        let sessionB1ID: UUID
        let scratchPinnedID: UUID
        let snapshot: ProjectsCatalogSnapshot
        let port: ProjectsActionPort
    }

    private func makeAccordionAndArchiveFixture() -> AccordionFixture {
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

        let sessions = [
            makeProjectSession(
                id: sessionA1ID, title: "Pinned Older", projectID: projectAID, url: urlA, date: t1, isPinned: true
            ),
            makeProjectSession(id: sessionA2ID, title: "Latest Unpinned", projectID: projectAID, url: urlA, date: t3),
            makeProjectSession(id: sessionB1ID, title: "Fallback Matched", projectID: nil, url: urlB, date: t2),
            makeProjectSession(
                id: archivedB2ID, title: "Hidden Archive Match", projectID: projectBID, url: urlB, date: t1,
                isArchived: true
            ),
            makeScratchPinnedSession(id: scratchPinnedID, url: urlA, date: t2)
        ]

        let port = makeAccordionPort(
            projectA: projectA,
            projectAID: projectAID,
            urlA: urlA,
            sessionA1: sessions[0],
            sessionA2: sessions[1],
            sessionA2ID: sessionA2ID,
            t3: t3
        )

        return AccordionFixture(
            projectAID: projectAID,
            projectBID: projectBID,
            sessionA1ID: sessionA1ID,
            sessionA2ID: sessionA2ID,
            sessionB1ID: sessionB1ID,
            scratchPinnedID: scratchPinnedID,
            snapshot: ProjectsCatalogSnapshot(projects: [projectA, projectB], sessions: sessions),
            port: port
        )
    }

    private func makeScratchPinnedSession(id: UUID, url: URL, date: Date) -> AgentSessionManifest {
        AgentSessionManifest(
            sessionID: id,
            title: "Scratch Pinned",
            createdAt: date,
            updatedAt: date,
            authority: WorkspaceAuthority(
                sessionID: id,
                mode: .scratch(sessionID: id),
                rootDirectoryURL: url
            ),
            projectID: nil,
            isPinned: true
        )
    }

    // swiftlint:disable:next function_parameter_count
    private func makeAccordionPort(
        projectA: ProjectResourceConfig,
        projectAID: UUID,
        urlA: URL,
        sessionA1: AgentSessionManifest,
        sessionA2: AgentSessionManifest,
        sessionA2ID: UUID,
        t3: Date
    ) -> ProjectsActionPort {
        var port = ProjectsActionPort.noop
        port.setSessionArchived = { id, isArchived in
            guard id == sessionA2ID else { return sessionA1 }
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
        port.addProjectAllowedDomain = { id, domain in
            ProjectResourceConfig(
                id: id, name: projectA.name, rootDirectoryURL: urlA, allowedNetworkDomains: [domain]
            )
        }
        return port
    }

    private func assertAccordionExpansionBehavior(store: ProjectsStore, projectAID: UUID, projectBID: UUID) {
        // 1. Первичная загрузка: активный проект раскрыт по умолчанию.
        #expect(store.activeProjectID == projectAID)
        #expect(store.isActiveProjectExpanded)
        #expect(store.isProjectExpanded(projectAID))
        #expect(!store.isProjectExpanded(projectBID))

        // 2. Раскрытие неактивного проекта не сворачивает активный проект.
        store.toggleProjectExpansion(projectBID)
        #expect(store.expandedProjectID == projectBID)
        #expect(store.isActiveProjectExpanded)
        #expect(store.isProjectExpanded(projectAID))
        #expect(store.isProjectExpanded(projectBID))

        // 3. Явный клик по активному проекту сворачивает и снова раскрывает его без влияния на аккордеон неактивных.
        store.toggleProjectExpansion(projectAID)
        #expect(!store.isActiveProjectExpanded)
        #expect(!store.isProjectExpanded(projectAID))
        #expect(store.expandedProjectID == projectBID)
        #expect(store.isProjectExpanded(projectBID))

        store.toggleProjectExpansion(projectAID)
        #expect(store.isActiveProjectExpanded)
        #expect(store.isProjectExpanded(projectAID))
        #expect(store.expandedProjectID == projectBID)

        // Сворачивание неактивного проекта.
        store.toggleProjectExpansion(projectBID)
        #expect(store.expandedProjectID == nil)
        #expect(store.isProjectExpanded(projectAID))
        #expect(!store.isProjectExpanded(projectBID))
    }

    // swiftlint:disable:next function_parameter_count
    private func makeProjectSession(
        id: UUID,
        title: String,
        projectID: UUID?,
        url: URL,
        date: Date = Date(),
        isPinned: Bool = false,
        isArchived: Bool = false
    ) -> AgentSessionManifest {
        AgentSessionManifest(
            sessionID: id,
            title: title,
            createdAt: date,
            updatedAt: date,
            authority: WorkspaceAuthority(
                sessionID: id,
                mode: .projectFolder(bookmarkData: nil, displayPath: url.path),
                rootDirectoryURL: url
            ),
            projectID: projectID,
            isPinned: isPinned,
            isArchived: isArchived
        )
    }

    private func makeEmptyChatDedupPort(
        projectAID: UUID,
        urlA: URL,
        urlB: URL,
        onCreate: @escaping @MainActor () -> Void
    ) -> ProjectsActionPort {
        var emptySessionIDs: Set<UUID> = []
        return ProjectsActionPort(
            createProjectSession: { projectID in
                onCreate()
                let newID = UUID()
                emptySessionIDs.insert(newID)
                let root = projectID == projectAID ? urlA : urlB
                return self.makeProjectSession(id: newID, title: "New Session", projectID: projectID, url: root)
            },
            createScratchSession: {
                onCreate()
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
    }
}
