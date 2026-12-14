// ABOUTME: AppComposition/LiveOrchestrationAndInspectorPorts.swift
// ROLE: Композиционная фабрика боевых портов OrchestrationActionPort, SourceControlActionPort, DiagnosticsActionPort и BrowserSessionActionPort.
// BOUNDARIES: Запрещены публичные объявления (public), UI-компоненты SwiftUI и прямые обращения к дисковым файлам на @MainActor.
// CONTEXT: Собирает единые мосты взаимодействия PresentationState с исполняющими подсистемами ядра.

import Domain
import EngineRuntime
import EngineSandbox
import Foundation
import PresentationState
import SystemHarness

/// Фабрики боевых адаптеров оркестрации агентов, контроля версий Git и диагностического инспектора.
enum LiveOrchestrationAndInspectorPorts {
    static func makeOrchestrationPort(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> OrchestrationActionPort {
        let pipeline = PipelineActionPort(
            assignModelToSlot: makeAssignSlotModelHandler(services: services, add: true),
            removeModelFromSlot: makeAssignSlotModelHandler(services: services, add: false),
            setSubagentOverride: makeSubagentOverrideHandler(services: services, coordinator: coordinator),
            setSlotModelChain: makeSetSlotModelChainHandler(services: services),
            resetSlotToCatalogDefault: makeResetSlotHandler(services: services),
            saveSubagentGridSnapshot: makeSaveGridSnapshotHandler(services: services),
            stopMainAgentCascade: makeStopMainAgentHandler(services: services, coordinator: coordinator),
            dismissAgent: { sessionID, agentID in
                await dismissAgentOffMainActor(
                    sessionID: sessionID,
                    agentID: agentID,
                    turnOrchestrator: services.turnOrchestrator
                )
            }
        )
        let harness = makeHarnessPort(services: services, coordinator: coordinator)
        let contextGraph = ContextGraphActionPort(
            refreshContextGraph: makeRefreshContextGraphHandler(services: services, coordinator: coordinator),
            openContextNodeInObsidian: { services.workspaceSystem.openInObsidianOrFinder(canonicalFilePath: $0) }
        )
        let telemetry = TelemetryActionPort(
            loadOrchestration: makeLoadOrchestrationHandler(services: services, coordinator: coordinator),
            resetModelDailyQuota: makeResetModelDailyQuotaHandler(services: services)
        )
        return OrchestrationActionPort(
            pipeline: pipeline,
            harness: harness,
            contextGraph: contextGraph,
            telemetry: telemetry
        )
    }

    private static func makeHarnessPort(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> HarnessActionPort {
        let connectOrCheckMCP = makeMCPConnectHandler(services: services, coordinator: coordinator)
        let lessonHandlers = makeProjectLessonHandlers(services: services, coordinator: coordinator)
        return HarnessActionPort(
            setHarnessEntityEnabled: makeSetHarnessEnabledHandler(services: services),
            saveAgentHarnessRoleDefaults: makeSaveHarnessDefaultsHandler(services: services),
            resetAgentHarnessToRoleDefaults: makeResetHarnessDefaultsHandler(services: services),
            saveMCPRibbonSnapshot: makeSaveMCPRibbonHandler(services: services),
            saveHarnessRibbonSnapshot: makeSaveHarnessRibbonHandler(services: services),
            openHarnessFile: { services.workspaceSystem.openHarnessFile(canonicalFilePath: $0) },
            syncMCPServers: makeSyncMCPServersHandler(services: services, coordinator: coordinator),
            saveMCPServer: makeSaveMCPServerHandler(services: services, coordinator: coordinator),
            deleteMCPServer: makeDeleteMCPServerHandler(services: services, coordinator: coordinator),
            saveMCPSecret: makeSaveMCPSecretHandler(services: services),
            checkMCPServerHealth: connectOrCheckMCP,
            authenticateMCPServerOAuth: connectOrCheckMCP,
            deleteMCPSecret: makeDeleteMCPSecretHandler(services: services),
            loadProjectLessons: lessonHandlers.load,
            proposeProjectLesson: lessonHandlers.propose,
            updateProjectLessonStatus: lessonHandlers.updateStatus,
            deleteProjectLesson: lessonHandlers.delete,
            loadGlobalMCPSettings: makeLoadGlobalMCPSettingsHandler(services: services),
            saveGlobalMCPServer: makeSaveGlobalMCPServerHandler(services: services, coordinator: coordinator),
            deleteGlobalMCPServer: makeDeleteGlobalMCPServerHandler(services: services, coordinator: coordinator),
            loadProjectMCPSettings: makeLoadProjectMCPSettingsHandler(services: services, coordinator: coordinator),
            saveProjectMCPServer: makeSaveProjectMCPServerHandler(services: services, coordinator: coordinator),
            deleteProjectMCPServer: makeDeleteProjectMCPServerHandler(services: services, coordinator: coordinator),
            checkProjectMCPServerHealth: makeCheckProjectMCPServerHealthHandler(
                services: services,
                coordinator: coordinator
            )
        )
    }

    private static func makeLoadOrchestrationHandler(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> @MainActor (UUID?) async -> OrchestrationSnapshot {
        { await loadOrchestrationSnapshot(services: services, coordinator: coordinator, sessionID: $0) }
    }

    private static func makeResetModelDailyQuotaHandler(
        services: RuntimeServiceGraph
    ) -> @MainActor (String) async -> Void {
        { modelKey in
            await resetModelDailyQuotaOffMainActor(
                modelKey: modelKey,
                modelCatalogStore: services.modelCatalogStore,
                rateLimitCoordinator: services.kernel.rateLimitCoordinator,
                rateLimitMode: services.profileStore.apiRateLimitMode,
                eventBus: services.eventBus
            )
        }
    }

    private static func makeAssignSlotModelHandler(
        services: RuntimeServiceGraph,
        add: Bool
    ) -> OrchestrationActionPort.AssignSlotHandler {
        { sessionID, actorTag, slot, modelID in
            let updatedWorkspace = try await HarnessPersistenceCoordinator.mutateSlotModel(
                SlotModelMutationRequest(
                    sessionID: sessionID,
                    actorTag: actorTag,
                    slot: slot,
                    modelID: modelID,
                    add: add,
                    sessionEventStore: services.sessionEventStore
                )
            )
            if let sessionID {
                await services.kernel.syncSessionWorkspaceSnapshot(updatedWorkspace, sessionID: sessionID)
            }
        }
    }

    private static func makeSaveMCPSecretHandler(
        services: RuntimeServiceGraph
    ) -> @MainActor (String, String, String) async throws -> Void {
        let store = services.mcpKeychainStore
        return { try await saveMCPSecretOffMainActor(serverID: $0, envKey: $1, secretValue: $2, keychainStore: store) }
    }

    private static func makeDeleteMCPSecretHandler(
        services: RuntimeServiceGraph
    ) -> @MainActor (String, String) async throws -> Void {
        let store = services.mcpKeychainStore
        return { try await deleteMCPSecretOffMainActor(serverID: $0, envKey: $1, keychainStore: store) }
    }

    private static func makeSaveGridSnapshotHandler(
        services: RuntimeServiceGraph
    ) -> @MainActor (UUID?, SessionTileListSnapshot) async throws -> Void {
        let store = services.sessionEventStore
        return {
            try await HarnessPersistenceCoordinator.saveSubagentGridSnapshot(
                sessionID: $0,
                snapshot: $1,
                sessionEventStore: store
            )
        }
    }

    private static func makeSaveHarnessDefaultsHandler(
        services: RuntimeServiceGraph
    ) -> OrchestrationActionPort.SaveAgentHarnessDefaultsHandler {
        let store = services.agentCatalogStore
        return {
            try await HarnessPersistenceCoordinator.saveAgentHarnessRoleDefaults(
                actorTag: $0,
                disabledIDs: $1,
                agentCatalogStore: store
            )
        }
    }

    private static func makeResetHarnessDefaultsHandler(
        services: RuntimeServiceGraph
    ) -> @MainActor (UUID?, AgentActorTag) async throws -> Void {
        let store = services.sessionEventStore
        return {
            try await HarnessPersistenceCoordinator.resetAgentHarnessToRoleDefaults(
                sessionID: $0,
                actorTag: $1,
                sessionEventStore: store
            )
        }
    }

    private static func makeSaveMCPRibbonHandler(
        services: RuntimeServiceGraph
    ) -> @MainActor (UUID?, SessionTileListSnapshot) async throws -> Void {
        let store = services.sessionEventStore
        return {
            try await HarnessPersistenceCoordinator.saveMCPRibbonSnapshot(
                sessionID: $0,
                snapshot: $1,
                sessionEventStore: store
            )
        }
    }

    private static func makeSaveHarnessRibbonHandler(
        services: RuntimeServiceGraph
    ) -> @MainActor (UUID?, HarnessEntityKind, SessionTileListSnapshot) async throws -> Void {
        let store = services.sessionEventStore
        return {
            try await HarnessPersistenceCoordinator.saveHarnessRibbonSnapshot(
                sessionID: $0,
                kind: $1,
                snapshot: $2,
                sessionEventStore: store
            )
        }
    }

    private static func makeSaveMCPServerHandler(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> @MainActor (UUID?, MCPServerConfigurationDraft) async throws -> MCPServerSessionSnapshot {
        { try await saveMCPServerConfiguration(services: services, coordinator: coordinator, sessionID: $0, draft: $1) }
    }

    private static func makeDeleteMCPServerHandler(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> @MainActor (UUID?, String) async throws -> Void {
        { try await handleDeleteMCPServer(services: services, coordinator: coordinator, sessionID: $0, serverID: $1) }
    }

    private static func makeSubagentOverrideHandler(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> @MainActor (UUID?, AgentActorTag, SubagentLifecycleState) async throws -> Void {
        { try await applySubagentOverride(
            services: services,
            coordinator: coordinator,
            sessionID: $0,
            actorTag: $1,
            targetState: $2
        ) }
    }

    private static func makeStopMainAgentHandler(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> @MainActor (UUID?) async -> Void {
        { sessionID in
            if let sessionID {
                coordinator.workbench?.modalRouter.cancelEscalations(for: sessionID)
                await services.turnOrchestrator.stopAgent(sessionID: sessionID, actorTag: .defaultRoot)
            }
        }
    }

    private static func makeSetHarnessEnabledHandler(
        services: RuntimeServiceGraph
    ) -> @MainActor (UUID?, AgentActorTag, String, Bool) async throws -> Void {
        { sessionID, actorTag, entityID, isEnabled in
            try await HarnessPersistenceCoordinator.setHarnessEntityEnabled(
                HarnessEntityToggleRequest(
                    sessionID: sessionID,
                    actorTag: actorTag,
                    entityID: entityID,
                    isEnabled: isEnabled,
                    agentCatalogStore: services.agentCatalogStore,
                    sessionEventStore: services.sessionEventStore
                )
            )
        }
    }

    private static func makeRefreshContextGraphHandler(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> @MainActor (UUID?) async -> ContextGraphSnapshot {
        { sessionID in
            let authority = await coordinator.resolveAuthority(using: services, sessionID: sessionID)
            return await scanContextGraphOffMainActor(scanner: services.contextGraphScanner, authority: authority)
        }
    }

    private static func makeSyncMCPServersHandler(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> @MainActor (UUID?) async -> [String: MCPServerSessionSnapshot] {
        { sessionID in
            let authority = await coordinator.resolveAuthority(using: services, sessionID: sessionID)
            return await services.mcpManagementService.synchronizeServersAndRoots(workspaceAuthority: authority)
                .snapshotsByServerID
        }
    }

    private static func makeSetSlotModelChainHandler(
        services: RuntimeServiceGraph
    ) -> @MainActor (UUID?, AgentActorTag, AgentModelModuleKind, [UUID]) async throws -> Void {
        { sessionID, actorTag, slot, modelIDs in
            let updatedWorkspace = try await HarnessPersistenceCoordinator.saveSlotModelChain(
                SlotModelChainSaveRequest(
                    sessionID: sessionID,
                    actorTag: actorTag,
                    slot: slot,
                    modelIDs: modelIDs,
                    sessionEventStore: services.sessionEventStore
                )
            )
            if let sessionID {
                await services.kernel.syncSessionWorkspaceSnapshot(updatedWorkspace, sessionID: sessionID)
            }
        }
    }

    private static func makeResetSlotHandler(
        services: RuntimeServiceGraph
    ) -> @MainActor (UUID?, AgentActorTag, AgentModelModuleKind) async throws -> Void {
        { sessionID, actorTag, slot in
            let updatedWorkspace = try await HarnessPersistenceCoordinator.resetSlotToCatalogDefault(
                sessionID: sessionID,
                actorTag: actorTag,
                slot: slot,
                sessionEventStore: services.sessionEventStore
            )
            if let sessionID {
                await services.kernel.syncSessionWorkspaceSnapshot(updatedWorkspace, sessionID: sessionID)
            }
        }
    }

    private static func handleDeleteMCPServer(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        sessionID: UUID?,
        serverID: String
    ) async throws {
        let authority = await coordinator.resolveAuthority(using: services, sessionID: sessionID)
        try await deleteMCPServerOffMainActor(
            serverID: serverID,
            authority: authority,
            homeDirectoryURL: services.homeDirectoryURL,
            cachedCatalog: coordinator.workbench?.orchestration.harnessCatalog,
            harnessScanner: services.harnessScanner,
            mcpManagementService: services.mcpManagementService
        )
    }

    private static func makeMCPConnectHandler(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> @MainActor (UUID?, String) async throws -> MCPServerSessionSnapshot {
        { sessionID, serverID in
            let authority = await coordinator.resolveAuthority(using: services, sessionID: sessionID)
            return try await connectOrCheckMCPServerOffMainActor(
                serverID: serverID,
                authority: authority,
                homeDirectoryURL: services.homeDirectoryURL,
                cachedCatalog: coordinator.workbench?.orchestration.harnessCatalog,
                harnessScanner: services.harnessScanner,
                mcpManagementService: services.mcpManagementService
            )
        }
    }

    private static func loadOrchestrationSnapshot(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        sessionID: UUID?
    ) async -> OrchestrationSnapshot {
        let authority = await coordinator.resolveAuthority(using: services, sessionID: sessionID)
        let selectedAgent = coordinator.workbench?.orchestration.selectedAgentTag ?? .defaultRoot
        let workspaceRootPath = RuntimeEventStreamBinder.canonicalWorkspaceRootPath(for: authority)
        let cachedContextGraph = coordinator.workbench?.orchestration.cachedWorkspaceContextGraph(
            for: workspaceRootPath
        )
        async let payloadTask = loadOrchestrationPayloadOffMainActor(
            OrchestrationOffloadInput(
                sessionID: sessionID,
                authority: authority,
                selectedAgent: selectedAgent,
                homeDirectoryURL: services.homeDirectoryURL,
                agentCatalogStore: services.agentCatalogStore,
                modelCatalogStore: services.modelCatalogStore,
                sessionEventStore: services.sessionEventStore,
                harnessScanner: services.harnessScanner,
                contextGraphScanner: services.contextGraphScanner,
                turnOrchestrator: services.turnOrchestrator,
                mcpSessionPool: services.mcpSessionPool,
                mcpKeychainStore: services.mcpKeychainStore,
                kernel: services.kernel,
                rateLimitCoordinator: services.kernel.rateLimitCoordinator,
                rateLimitMode: services.profileStore.apiRateLimitMode,
                workspaceRootPath: workspaceRootPath,
                cachedContextGraph: cachedContextGraph
            )
        )
        async let squadTask = loadSquadAndHandoffsOffMainActor(
            sessionID: sessionID,
            turnOrchestrator: services.turnOrchestrator,
            kernel: services.kernel
        )
        let (payload, squadPayload) = await (payloadTask, squadTask)
        return buildOrchestrationSnapshot(
            payload: payload,
            squadPayload: squadPayload,
            selectedAgent: selectedAgent
        )
    }

    private static func buildOrchestrationSnapshot(
        payload: OrchestrationOffloadedPayload,
        squadPayload: SquadAndHandoffsHydrationPayload,
        selectedAgent: AgentActorTag
    ) -> OrchestrationSnapshot {
        OrchestrationSnapshot(
            activeAgentManifest: payload.activeManifest,
            agentCatalog: payload.agentCatalog,
            modelChainsByAgent: payload.modelChains,
            subagentLifecycleStates: payload.lifecycleStates,
            subagentWorkingContexts: payload.workingContexts,
            harnessCatalog: payload.harnessCatalog,
            disabledHarnessIDs: payload.disabledHarnessIDs,
            disabledHarnessIDsByAgent: payload.disabledHarnessIDsByAgent,
            roleDefaultDisabledHarnessIDsByAgent: payload.roleDefaultDisabledHarnessIDsByAgent,
            contextGraph: payload.contextGraph,
            mcpSnapshotsByServerID: payload.mcpSnapshots,
            harnessRibbonSnapshotsByKind: payload.harnessRibbonSnapshotsByKind,
            mcpRibbonSnapshot: payload.mcpRibbonSnapshot,
            mcpConnectorPresets: payload.mcpConnectorPresets,
            configuredMCPSecretKeysByServerID: payload.configuredMCPSecretKeysByServerID,
            sessionTelemetry: payload.telemetryByAgent[selectedAgent],
            telemetryByAgent: payload.telemetryByAgent,
            rateLimitsByModelKey: payload.rateLimitsByModelKey,
            subagentGridSnapshot: payload.subagentGridSnapshot,
            sessionOverriddenSlots: payload.sessionOverriddenSlots,
            roleSpecsByTag: payload.roleSpecsByTag,
            hiredAgents: squadPayload.hiredAgents,
            handoffChips: squadPayload.handoffChips,
            squadPlanRoster: squadPayload.squadPlanRoster
        )
    }

    @concurrent
    private static func saveMCPServerConfiguration(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        sessionID: UUID?,
        draft: MCPServerConfigurationDraft
    ) async throws -> MCPServerSessionSnapshot {
        let authority = await coordinator.resolveAuthority(using: services, sessionID: sessionID)
        let outcome = try await services.mcpManagementService.saveServerConfiguration(
            draft,
            workspaceAuthority: authority
        )
        if let reconnected = outcome.reconnectedSnapshot
            ?? outcome.snapshotsByServerID[draft.serverKey]
            ?? outcome.snapshotsByServerID.values.first(where: { $0.serverTitle == draft.serverKey }) {
            return reconnected
        }
        throw LiveCompositionError.mcpServerSnapshotMissing(draft.serverKey)
    }

    private static func applySubagentOverride(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        sessionID: UUID?,
        actorTag: AgentActorTag,
        targetState: SubagentLifecycleState
    ) async throws {
        guard let sessionID else { return }
        if let manifest = await coordinator.resolveManifest(using: services, sessionID: sessionID) {
            await services.ensureSessionBootstrapped(manifest)
        }
        switch targetState {
        case .stopped:
            await services.turnOrchestrator.stopAgent(sessionID: sessionID, actorTag: actorTag)
        case .sleeping:
            _ = await services.turnOrchestrator.putSubagentToSleep(sessionID: sessionID, actorTag: actorTag)
        case .working, .standby:
            _ = try await services.kernel.recordSubagentLifecycleTransition(
                sessionID: sessionID,
                actorTag: actorTag,
                state: targetState
            )
        }
    }
}
