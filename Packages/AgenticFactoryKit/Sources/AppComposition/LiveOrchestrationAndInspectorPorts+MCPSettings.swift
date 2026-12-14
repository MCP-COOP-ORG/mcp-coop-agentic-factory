// ABOUTME: AppComposition/LiveOrchestrationAndInspectorPorts+MCPSettings.swift
// ROLE: Живые @concurrent обработчики раздельных настроек Global и Project-scoped MCP-серверов.
// BOUNDARIES: Расширение LiveOrchestrationAndInspectorPorts; вся дисковая и сетевая работа выполняется в @concurrent вне @MainActor.
// CONTEXT: Связывает HarnessActionPort с RuntimeMCPManagementService для независимого редактирования Global и Project MCP.

import Domain
import EngineRuntime
import Foundation
import PresentationState

extension LiveOrchestrationAndInspectorPorts {
    static func makeLoadGlobalMCPSettingsHandler(
        services: RuntimeServiceGraph
    ) -> HarnessActionPort.LoadGlobalMCPSettingsHandler {
        {
            await services.mcpManagementService.loadGlobalServersAndSnapshots()
        }
    }

    static func makeSaveGlobalMCPServerHandler(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> HarnessActionPort.SaveGlobalMCPServerHandler {
        { draft in
            let sessionID = coordinator.workbench?.orchestration.activeSessionID
            let (globalSnapshots, outcome) = try await saveGlobalMCPServerOffMainActor(
                services: services,
                coordinator: coordinator,
                sessionID: sessionID,
                draft: draft
            )
            coordinator.workbench?.orchestration.applyActiveSessionMCPUpdate(
                catalog: outcome.updatedHarnessCatalog,
                snapshotsByServerID: outcome.snapshotsByServerID
            )
            return globalSnapshots
        }
    }

    static func makeDeleteGlobalMCPServerHandler(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> HarnessActionPort.DeleteGlobalMCPServerHandler {
        { serverID in
            let sessionID = coordinator.workbench?.orchestration.activeSessionID
            let (globalSnapshots, outcome) = try await deleteGlobalMCPServerOffMainActor(
                services: services,
                coordinator: coordinator,
                sessionID: sessionID,
                serverID: serverID
            )
            if let outcome {
                coordinator.workbench?.orchestration.applyActiveSessionMCPUpdate(
                    catalog: outcome.updatedHarnessCatalog,
                    snapshotsByServerID: outcome.snapshotsByServerID
                )
            }
            return globalSnapshots
        }
    }

    static func makeLoadProjectMCPSettingsHandler(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> HarnessActionPort.LoadProjectMCPSettingsHandler {
        { projectID in
            let context = makeProjectMutationContext(projectID: projectID, coordinator: coordinator)
            return await loadProjectMCPSettingsOffMainActor(services: services, context: context)
        }
    }

    static func makeSaveProjectMCPServerHandler(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> HarnessActionPort.SaveProjectMCPServerHandler {
        { projectID, draft in
            let context = makeProjectMutationContext(projectID: projectID, coordinator: coordinator)
            let (settings, activeUpdate) = try await saveProjectMCPServerOffMainActor(
                services: services,
                coordinator: coordinator,
                context: context,
                draft: draft
            )
            applyActiveUpdate(activeUpdate, coordinator: coordinator)
            return settings
        }
    }

    static func makeDeleteProjectMCPServerHandler(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> HarnessActionPort.DeleteProjectMCPServerHandler {
        { projectID, serverKey, serverID in
            let context = makeProjectMutationContext(projectID: projectID, coordinator: coordinator)
            let target = ProjectMCPDeleteTarget(serverKey: serverKey, serverID: serverID)
            let (settings, activeUpdate) = try await deleteProjectMCPServerOffMainActor(
                services: services,
                coordinator: coordinator,
                context: context,
                target: target
            )
            applyActiveUpdate(activeUpdate, coordinator: coordinator)
            return settings
        }
    }

    static func makeCheckProjectMCPServerHealthHandler(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> HarnessActionPort.CheckProjectMCPServerHealthHandler {
        { projectID, serverID in
            let context = makeProjectMutationContext(projectID: projectID, coordinator: coordinator)
            let (snapshot, matchesActiveSession) = await checkProjectMCPServerHealthOffMainActor(
                services: services,
                coordinator: coordinator,
                context: context,
                serverID: serverID
            )
            if let snapshot, matchesActiveSession {
                coordinator.workbench?.orchestration.harnessState.mcpSnapshotsByServerID[snapshot.serverID] = snapshot
            }
            return snapshot
        }
    }

    // MARK: - Вспомогательные контексты и @concurrent I/O

    private struct ProjectMCPMutationContext: Sendable {
        let projectID: UUID
        let cachedProject: ProjectResourceConfig?
        let sessionID: UUID?
    }

    private struct ProjectMCPDeleteTarget: Sendable {
        let serverKey: String
        let serverID: String
    }

    private struct ActiveSessionMCPUpdate: Sendable {
        let catalog: HarnessCatalogSnapshot
        let snapshots: [String: MCPServerSessionSnapshot]
    }

    private static func makeProjectMutationContext(
        projectID: UUID,
        coordinator: WorkbenchCoordinatorBox
    ) -> ProjectMCPMutationContext {
        ProjectMCPMutationContext(
            projectID: projectID,
            cachedProject: coordinator.workbench?.projects.projects.first { $0.id == projectID },
            sessionID: coordinator.workbench?.orchestration.activeSessionID
        )
    }

    private static func applyActiveUpdate(
        _ update: ActiveSessionMCPUpdate?,
        coordinator: WorkbenchCoordinatorBox
    ) {
        guard let update else { return }
        coordinator.workbench?.orchestration.applyActiveSessionMCPUpdate(
            catalog: update.catalog,
            snapshotsByServerID: update.snapshots
        )
    }

    @concurrent
    private static func saveGlobalMCPServerOffMainActor(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        sessionID: UUID?,
        draft: MCPServerConfigurationDraft
    ) async throws -> ([MCPServerSessionSnapshot], RuntimeMCPConfigMutationOutcome) {
        let authority = await coordinator.resolveAuthority(using: services, sessionID: sessionID)
        let outcome = try await services.mcpManagementService.saveServerConfiguration(
            draft.withScope(.global),
            workspaceAuthority: authority
        )
        let globalSnapshots = await services.mcpManagementService.loadGlobalServersAndSnapshots()
        return (globalSnapshots, outcome)
    }

    @concurrent
    private static func deleteGlobalMCPServerOffMainActor(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        sessionID: UUID?,
        serverID: String
    ) async throws -> ([MCPServerSessionSnapshot], RuntimeMCPConfigMutationOutcome?) {
        let authority = await coordinator.resolveAuthority(using: services, sessionID: sessionID)
        let globalServers = services.mcpManagementService.scanGlobalMCPServers()
        guard let descriptor = globalServers.first(where: {
            $0.id == serverID || $0.title == serverID
        }) else {
            let current = await services.mcpManagementService.loadGlobalServersAndSnapshots()
            return (current, nil)
        }
        let outcome = try await services.mcpManagementService.deleteServerConfiguration(
            descriptor,
            workspaceAuthority: authority
        )
        let globalSnapshots = await services.mcpManagementService.loadGlobalServersAndSnapshots()
        return (globalSnapshots, outcome)
    }

    @concurrent
    private static func loadProjectMCPSettingsOffMainActor(
        services: RuntimeServiceGraph,
        context: ProjectMCPMutationContext
    ) async -> ProjectMCPSettingsSnapshot {
        guard let project = resolveProject(services: services, context: context) else {
            return ProjectMCPSettingsSnapshot(projectID: context.projectID)
        }
        return await services.mcpManagementService.loadProjectMCPSettings(project: project)
    }

    @concurrent
    private static func saveProjectMCPServerOffMainActor(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        context: ProjectMCPMutationContext,
        draft: MCPServerConfigurationDraft
    ) async throws -> (ProjectMCPSettingsSnapshot, ActiveSessionMCPUpdate?) {
        guard let project = resolveProject(services: services, context: context) else {
            return (ProjectMCPSettingsSnapshot(projectID: context.projectID), nil)
        }
        let authority = await coordinator.resolveAuthority(using: services, sessionID: context.sessionID)
        let (settings, syncOutcome) = try await services.mcpManagementService.saveProjectServerConfiguration(
            draft,
            project: project,
            activeSessionAuthority: authority
        )
        let activeUpdate = buildActiveUpdateIfSynced(
            services: services,
            authority: authority,
            syncOutcome: syncOutcome
        )
        return (settings, activeUpdate)
    }

    @concurrent
    private static func deleteProjectMCPServerOffMainActor(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        context: ProjectMCPMutationContext,
        target: ProjectMCPDeleteTarget
    ) async throws -> (ProjectMCPSettingsSnapshot, ActiveSessionMCPUpdate?) {
        guard let project = resolveProject(services: services, context: context) else {
            return (ProjectMCPSettingsSnapshot(projectID: context.projectID), nil)
        }
        let authority = await coordinator.resolveAuthority(using: services, sessionID: context.sessionID)
        let (settings, syncOutcome) = try await services.mcpManagementService.deleteProjectServerConfiguration(
            serverKey: target.serverKey,
            serverID: target.serverID,
            project: project,
            activeSessionAuthority: authority
        )
        let activeUpdate = buildActiveUpdateIfSynced(
            services: services,
            authority: authority,
            syncOutcome: syncOutcome
        )
        return (settings, activeUpdate)
    }

    @concurrent
    private static func checkProjectMCPServerHealthOffMainActor(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        context: ProjectMCPMutationContext,
        serverID: String
    ) async -> (MCPServerSessionSnapshot?, Bool) {
        guard let project = resolveProject(services: services, context: context) else {
            return (nil, false)
        }
        let snapshot = await services.mcpManagementService.checkProjectMCPServerHealth(
            serverID: serverID,
            project: project
        )
        guard let snapshot else {
            return (nil, false)
        }
        let authority = await coordinator.resolveAuthority(using: services, sessionID: context.sessionID)
        let projectPath = URL(fileURLWithPath: project.rootDirectoryPath, isDirectory: true)
            .resolvingSymlinksInPath()
            .standardizedFileURL
            .path
        let activePath = authority?.projectRootDirectoryURL
            .resolvingSymlinksInPath()
            .standardizedFileURL
            .path
        let matchesActiveSession = authority?.mode.isScratch == false && activePath == projectPath
        return (snapshot, matchesActiveSession)
    }

    private nonisolated static func resolveProject(
        services: RuntimeServiceGraph,
        context: ProjectMCPMutationContext
    ) -> ProjectResourceConfig? {
        if let cached = context.cachedProject {
            return cached
        }
        return try? services.projectConfigStore.loadProjectConfig(id: context.projectID)
    }

    private nonisolated static func buildActiveUpdateIfSynced(
        services: RuntimeServiceGraph,
        authority: WorkspaceAuthority?,
        syncOutcome: RuntimeMCPSyncOutcome?
    ) -> ActiveSessionMCPUpdate? {
        guard let syncOutcome else {
            return nil
        }
        let catalog = services.mcpManagementService.harnessScanner.scanHarness(
            workspaceAuthority: authority,
            homeDirectoryURL: services.mcpManagementService.homeDirectoryURL
        )
        return ActiveSessionMCPUpdate(
            catalog: catalog,
            snapshots: syncOutcome.snapshotsByServerID
        )
    }
}
