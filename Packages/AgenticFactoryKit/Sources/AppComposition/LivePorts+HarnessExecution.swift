// ABOUTME: AppComposition/LivePorts+HarnessExecution.swift
// ROLE: Фоновые @concurrent хелперы для поагентного харнесса, Role Defaults, ленты MCP и Keychain/Health/OAuth.
// BOUNDARIES: Запрещены публичные объявления (public), обращения к @MainActor сторам и вёрстка SwiftUI.
// CONTEXT: Изолирует дисковый I/O (manifest.json, agents.json), Keychain и вызовы MCPSessionPool от @MainActor.

import Domain
import EngineRuntime
import Foundation
import PlatformServices
import PresentationState

extension LiveOrchestrationAndInspectorPorts {
    struct ProjectLessonHandlers {
        let load: HarnessActionPort.LoadProjectLessonsHandler
        let propose: HarnessActionPort.ProposeProjectLessonHandler
        let updateStatus: HarnessActionPort.UpdateProjectLessonStatusHandler
        let delete: HarnessActionPort.DeleteProjectLessonHandler
    }

    static func makeProjectLessonHandlers(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> ProjectLessonHandlers {
        ProjectLessonHandlers(
            load: { sessionID in
                let rootURL = await resolveProjectRootURL(
                    services: services, coordinator: coordinator, sessionID: sessionID
                )
                return await loadProjectLessonsOffMainActor(
                    projectRootURL: rootURL, lessonStore: services.projectLessonStore
                )
            },
            propose: { sessionID, candidate in
                let rootURL = await resolveProjectRootURL(
                    services: services, coordinator: coordinator, sessionID: sessionID
                )
                return try await proposeProjectLessonOffMainActor(
                    candidate: candidate, projectRootURL: rootURL, lessonStore: services.projectLessonStore
                )
            },
            updateStatus: { sessionID, lessonID, status in
                let rootURL = await resolveProjectRootURL(
                    services: services, coordinator: coordinator, sessionID: sessionID
                )
                return try await updateProjectLessonStatusOffMainActor(
                    lessonID: lessonID, status: status, projectRootURL: rootURL,
                    lessonStore: services.projectLessonStore
                )
            },
            delete: { sessionID, lessonID in
                let rootURL = await resolveProjectRootURL(
                    services: services, coordinator: coordinator, sessionID: sessionID
                )
                return try await deleteProjectLessonOffMainActor(
                    lessonID: lessonID, projectRootURL: rootURL, lessonStore: services.projectLessonStore
                )
            }
        )
    }

    private static func resolveProjectRootURL(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        sessionID: UUID?
    ) async -> URL? {
        let fallbackSessions = coordinator.workbench?.projects.sessions ?? []
        let activeProjectID = coordinator.workbench?.projects.activeProjectID
        let fallbackProject = activeProjectID.flatMap { id in
            coordinator.workbench?.projects.projects.first { $0.id == id }
        }
        return await services.resolveProjectRootURL(
            for: sessionID,
            fallbackSessions: fallbackSessions,
            fallbackProject: fallbackProject
        )
    }

    @concurrent
    static func saveMCPSecretOffMainActor(
        serverID: String,
        envKey: String,
        secretValue: String,
        keychainStore: any MCPKeychainStoring
    ) async throws {
        try await keychainStore.saveServerSecretNonBlocking(secretValue, serverID: serverID, keyName: envKey)
    }

    @concurrent
    static func deleteMCPSecretOffMainActor(
        serverID: String,
        envKey: String,
        keychainStore: any MCPKeychainStoring
    ) async throws {
        try await keychainStore.deleteServerSecretNonBlocking(serverID: serverID, keyName: envKey)
    }

    @concurrent
    static func connectOrCheckMCPServerOffMainActor(
        serverID: String,
        authority: WorkspaceAuthority?,
        homeDirectoryURL: URL,
        cachedCatalog: HarnessCatalogSnapshot?,
        harnessScanner: WorkspaceHarnessScanner,
        mcpManagementService: RuntimeMCPManagementService
    ) async throws -> MCPServerSessionSnapshot {
        let catalog = cachedCatalog ?? harnessScanner.scanHarness(
            workspaceAuthority: authority,
            homeDirectoryURL: homeDirectoryURL
        )
        guard let descriptor = catalog.mcpServers.first(where: {
            $0.id == serverID || $0.title == serverID
        }) else {
            throw LiveCompositionError.mcpServerSnapshotMissing(serverID)
        }
        return await mcpManagementService.connectOrTestServer(
            descriptor,
            workspaceAuthority: authority
        )
    }

    @concurrent
    static func deleteMCPServerOffMainActor(
        serverID: String,
        authority: WorkspaceAuthority?,
        homeDirectoryURL: URL,
        cachedCatalog: HarnessCatalogSnapshot?,
        harnessScanner: WorkspaceHarnessScanner,
        mcpManagementService: RuntimeMCPManagementService
    ) async throws {
        let scanned = cachedCatalog ?? harnessScanner.scanHarness(
            workspaceAuthority: authority,
            homeDirectoryURL: homeDirectoryURL
        )
        if let entity = scanned.items.first(where: {
            $0.kind == .mcpServer && ($0.id == serverID || $0.title == serverID)
        }) {
            _ = try await mcpManagementService.deleteServerConfiguration(
                entity,
                workspaceAuthority: authority
            )
        } else {
            _ = await mcpManagementService.disconnectServer(serverID: serverID)
        }
    }

    @concurrent
    static func loadProjectLessonsOffMainActor(
        projectRootURL: URL?,
        lessonStore: ProjectLessonMemoryStore
    ) async -> [ProjectLessonRecord] {
        guard let projectRootURL else { return [] }
        return await lessonStore.loadLessons(projectRootURL: projectRootURL)
    }

    @concurrent
    static func proposeProjectLessonOffMainActor(
        candidate: ProjectLessonRecord,
        projectRootURL: URL?,
        lessonStore: ProjectLessonMemoryStore
    ) async throws -> [ProjectLessonRecord] {
        guard let projectRootURL else { return [] }
        _ = try await lessonStore.proposeLesson(candidate, projectRootURL: projectRootURL)
        return await lessonStore.loadLessons(projectRootURL: projectRootURL)
    }

    @concurrent
    static func updateProjectLessonStatusOffMainActor(
        lessonID: UUID,
        status: LessonAdmissionStatus,
        projectRootURL: URL?,
        lessonStore: ProjectLessonMemoryStore
    ) async throws -> [ProjectLessonRecord] {
        guard let projectRootURL else { return [] }
        return try await lessonStore.updateStatus(
            lessonID: lessonID,
            status: status,
            projectRootURL: projectRootURL
        )
    }

    @concurrent
    static func deleteProjectLessonOffMainActor(
        lessonID: UUID,
        projectRootURL: URL?,
        lessonStore: ProjectLessonMemoryStore
    ) async throws -> [ProjectLessonRecord] {
        guard let projectRootURL else { return [] }
        return try await lessonStore.deleteLesson(lessonID: lessonID, projectRootURL: projectRootURL)
    }
}
