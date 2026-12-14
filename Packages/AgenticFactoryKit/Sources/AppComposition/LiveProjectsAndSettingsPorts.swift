// ABOUTME: AppComposition/LiveProjectsAndSettingsPorts.swift
// ROLE: Боевые адаптеры ProjectsActionPort и SettingsActionPort для переключения проектов, профилей и конфигурации рантайма.
// BOUNDARIES: Запрещены публичные объявления (public), UI-компоненты SwiftUI и синхронный дисковый I/O на @MainActor.
// CONTEXT: Реализует экшн-порты проектов, профилей и настроек для связывания UI со службами хранилища и среды.

package import Foundation
package import PresentationState
import DesignSystem
import Domain
import EngineRuntime
import EngineSandbox
import PlatformServices

/// Слабая ссылка на `WorkbenchStateContainer`, устраняющая циклическую зависимость при сборке портов.
package final class WorkbenchCoordinatorBox {
    package weak var workbench: WorkbenchStateContainer?
    package var onEvictTerminalSession: (@MainActor @Sendable (UUID) -> Void)?

    package init() {}

    func resolveManifest(
        using services: RuntimeServiceGraph,
        sessionID: UUID
    ) async -> AgentSessionManifest? {
        await services.resolveManifest(
            for: sessionID,
            fallbackSessions: workbench?.projects.sessions ?? []
        )
    }

    func resolveAuthority(
        using services: RuntimeServiceGraph,
        sessionID: UUID?
    ) async -> WorkspaceAuthority? {
        await services.resolveAuthority(
            for: sessionID,
            fallbackSessions: workbench?.projects.sessions ?? []
        )
    }

    func requireAuthority(
        using services: RuntimeServiceGraph,
        sessionID: UUID
    ) async throws -> WorkspaceAuthority {
        guard let manifest = await resolveManifest(using: services, sessionID: sessionID) else {
            throw LiveCompositionError.sessionNotFound(sessionID)
        }
        return manifest.authority
    }
}

/// Фабрики боевых адаптеров настроек профиля и каталога проектов/сессий.
package enum LiveProjectsAndSettingsPorts {
    package static func makeSettingsPort(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> SettingsActionPort {
        var port = SettingsActionPort(
            loadSettings: {
                await buildSettingsSnapshot(services: services, coordinator: coordinator)
            },
            saveThemeMode: { mode in
                services.profileStore.themeMode = mode
            },
            saveLightThemeVariant: { variant in
                services.profileStore.lightThemeVariant = variant
            },
            saveDarkThemeVariant: { variant in
                services.profileStore.darkThemeVariant = variant
            },
            saveLanguageCode: { code in
                services.profileStore.languageCode = code
                services.languageManager.currentLanguage = code
            },
            saveEngineeringMode: { mode in
                services.profileStore.engineeringMode = mode
            },
            saveContextGraphMode: { mode in
                services.profileStore.contextGraphMode = mode
            },
            saveAPIRateLimitMode: { mode in
                services.profileStore.apiRateLimitMode = mode
            },
            saveSandboxRoutingPolicy: { policy in
                services.profileStore.sandboxRoutingPolicy = policy
            },
            saveAutoCleanScratch: { isEnabled in
                services.profileStore.autoCleanEmptyScratchSessions = isEnabled
            },
            saveExternalIDE: { selection in
                services.profileStore.externalIDE = selection
            },
            detectInstalledIDEs: { services.workspaceSystem.detectInstalledIDEs() },
            pickCustomIDE: { services.workspaceSystem.pickExternalIDEApplication() },
            saveModelCatalog: makeSaveModelCatalogHandler(services: services, coordinator: coordinator),
            saveAPIKey: { modelID, apiKey in
                try await saveAPIKeyOffMainActor(store: services.llmKeychainStore, modelID: modelID, apiKey: apiKey)
            },
            deleteAPIKey: { modelID in
                try await deleteAPIKeyOffMainActor(store: services.llmKeychainStore, modelID: modelID)
            },
            hasAPIKey: { modelID in
                await hasAPIKeyOffMainActor(store: services.llmKeychainStore, modelID: modelID)
            }
        )
        port.saveKeyboardShortcuts = { services.profileStore.keyboardShortcuts = $0 }
        attachZeroTrustSettingsHandlers(to: &port, services: services, coordinator: coordinator)
        attachEvalSettingsHandlers(to: &port, services: services, coordinator: coordinator)
        return port
    }

    private static func makeSetProjectTrustedHandler(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> @MainActor (UUID, Bool) async throws -> ProjectResourceConfig {
        { projectID, isTrusted in
            let updated = try await updateProjectTrust(
                services: services,
                coordinator: coordinator,
                projectID: projectID,
                isTrusted: isTrusted
            )
            let projectPath = RuntimeEventStreamBinder.canonicalWorkspaceRootPath(
                forDirectoryPath: updated.rootDirectoryPath
            )
            coordinator.workbench?.orchestration.invalidateWorkspaceCache(for: projectPath)
            return updated
        }
    }

    private static func makeSaveModelCatalogHandler(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> @MainActor (LLMModelCatalogConfiguration) async throws -> Void {
        { catalog in
            try await saveModelCatalogOffMainActor(
                store: services.modelCatalogStore,
                catalog: catalog,
                rateLimitCoordinator: services.kernel.rateLimitCoordinator,
                rateLimitMode: services.profileStore.apiRateLimitMode,
                eventBus: services.eventBus
            )
            if let activeSessionID = coordinator.workbench?.orchestration.activeSessionID {
                await coordinator.workbench?.orchestration.loadOrchestration(for: activeSessionID)
            }
        }
    }

    private static func buildSettingsSnapshot(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) async -> SettingsSnapshot {
        let profile = services.profileStore
        services.languageManager.currentLanguage = profile.languageCode

        async let installedIDEsTask = WorkspaceSystemService.detectInstalledIDEsOffMainActor()
        async let payloadTask = loadSettingsPayloadOffMainActor(
            modelCatalogStore: services.modelCatalogStore,
            llmKeychainStore: services.llmKeychainStore
        )
        async let ociStatusTask = loadOCIImageStatusConcurrently(manager: services.ociImageManager)
        let installedIDEs = await installedIDEsTask
        let payload = await payloadTask
        let ociStatus = await ociStatusTask
        let activeProjectPolicy = coordinator.workbench?.projects.selectedSession
            .flatMap { coordinator.workbench?.projects.matchingProject(for: $0)?.projectSecurityPolicy }
            ?? profile.projectSecurityPolicy

        return SettingsSnapshot(
            themeMode: profile.themeMode,
            lightThemeVariant: profile.lightThemeVariant,
            darkThemeVariant: profile.darkThemeVariant,
            languageCode: profile.languageCode,
            engineeringMode: profile.engineeringMode,
            contextGraphMode: profile.contextGraphMode,
            apiRateLimitMode: profile.apiRateLimitMode,
            sandboxRoutingPolicy: profile.sandboxRoutingPolicy,
            ociImageStatus: ociStatus,
            sandboxResourceQuota: profile.sandboxResourceQuota,
            projectSecurityPolicy: activeProjectPolicy,
            autoCleanEmptyScratchSessions: profile.autoCleanEmptyScratchSessions,
            externalIDE: profile.externalIDE,
            installedIDEs: installedIDEs,
            modelCatalog: payload.modelCatalog,
            configuredAPIKeyModelIDs: payload.configuredIDs,
            keyboardShortcuts: profile.keyboardShortcuts
        )
    }

    package static func makeProjectsPort(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> ProjectsActionPort {
        let lifecycle = makeSessionLifecycleCoordinator(services: services, coordinator: coordinator)
        return ProjectsActionPort(
            loadCatalog: makeLoadCatalogHandler(services: services),
            pickAndAddProject: makePickAndAddProjectHandler(services: services),
            addProjectAtURL: {
                try await registerOrUpdateProjectOffMainActor(catalogService: services.catalogService, url: $0)
            },
            removeProject: { projectID in
                try await lifecycle.removeProjectWithSessions(projectID: projectID)
                await services.ambientRoutineScheduler.cancel(projectID: projectID)
                coordinator.workbench?.orchestration.removeAmbientRoutineStatus(for: projectID)
            },
            setProjectTrusted: makeSetProjectTrustedHandler(services: services, coordinator: coordinator),
            setProjectMaxDelegationDepth: {
                try await updateProjectMaxDelegationDepth(
                    services: services, coordinator: coordinator, projectID: $0, maxDelegationDepth: $1
                )
            },
            setProjectAmbientRoutinePolicy: {
                try await updateProjectAmbientRoutinePolicy(services: services, projectID: $0, policy: $1)
            },
            createProjectSession: { try await createAndActivateProjectSession(services: services, projectID: $0) },
            createScratchSession: { try await createAndActivateScratchSession(services: services) },
            renameSession: makeRenameSessionHandler(services: services),
            setSessionPinned: { id, pinned in
                try await mutateManifest(services: services, sessionID: id) { $0.isPinned = pinned }
            },
            setSessionArchived: makeArchiveSessionHandler(services: services),
            markSessionRead: { id, unread in
                try await mutateManifest(services: services, sessionID: id) { $0.isUnread = unread }
            },
            deleteSession: { try await lifecycle.deleteSessionCompletely(sessionID: $0) },
            isSessionEmpty: { await services.kernel.isSessionUnusedAndEmpty(sessionID: $0) },
            promoteScratchToProject: {
                try await promoteSessionToProject(services: services, sessionID: $0, projectID: $1)
            },
            revealProjectInFinder: {
                services.workspaceSystem.revealInFinder(url: URL(fileURLWithPath: $0, isDirectory: true))
            },
            copyToPasteboard: { services.workspaceSystem.copyToPasteboard($0) },
            addProjectAllowedDomain: {
                try await updateAllowedDomain(services: services, projectID: $0, domain: $1, add: true)
            },
            removeProjectAllowedDomain: {
                try await updateAllowedDomain(services: services, projectID: $0, domain: $1, add: false)
            }
        )
    }

    private static func makePickAndAddProjectHandler(
        services: RuntimeServiceGraph
    ) -> @MainActor () async throws -> ProjectResourceConfig? {
        {
            guard let selectedURL = services.workspaceSystem.pickProjectDirectory() else { return nil }
            return try await registerOrUpdateProjectOffMainActor(
                catalogService: services.catalogService,
                url: selectedURL
            )
        }
    }

    private static func makeLoadCatalogHandler(
        services: RuntimeServiceGraph
    ) -> @MainActor () async throws -> ProjectsCatalogSnapshot {
        {
            let loaded = try await loadProjectsCatalogOffMainActor(catalogService: services.catalogService)
            return ProjectsCatalogSnapshot(projects: loaded.projects, sessions: loaded.sessions)
        }
    }

    private static func makeRenameSessionHandler(
        services: RuntimeServiceGraph
    ) -> @MainActor (UUID, String) async throws -> AgentSessionManifest {
        { sessionID, newTitle in
            try await mutateManifest(services: services, sessionID: sessionID) {
                $0.title = newTitle
                $0.isCustomTitle = true
                $0.updatedAt = Date()
            }
        }
    }

    private static func makeArchiveSessionHandler(
        services: RuntimeServiceGraph
    ) -> @MainActor (UUID, Bool) async throws -> AgentSessionManifest {
        { sessionID, isArchived in
            try await mutateManifest(services: services, sessionID: sessionID) {
                $0.isArchived = isArchived
                $0.updatedAt = Date()
            }
        }
    }

    private static func updateAllowedDomain(
        services: RuntimeServiceGraph,
        projectID: UUID,
        domain: String,
        add: Bool
    ) async throws -> ProjectResourceConfig {
        let updated: ProjectResourceConfig? = if add {
            try await addAllowedDomainOffMainActor(
                catalogService: services.catalogService,
                projectID: projectID,
                domain: domain
            )
        } else {
            try await removeAllowedDomainOffMainActor(
                catalogService: services.catalogService,
                projectID: projectID,
                domain: domain
            )
        }
        guard let updated else {
            throw LiveCompositionError.projectNotFound(projectID)
        }
        return updated
    }

    private static func makeSessionLifecycleCoordinator(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> SessionLifecycleCoordinator {
        let dependencies = SessionLifecycleDependencies(
            kernel: services.kernel,
            catalogService: services.catalogService,
            projectConfigStore: services.projectConfigStore,
            sessionEventStore: services.sessionEventStore,
            turnOrchestrator: services.turnOrchestrator,
            sandboxPolicyService: services.sandboxPolicyService,
            egressProxyService: services.egressProxyService,
            zeroSecretGateway: services.zeroSecretGateway,
            appleContainerRuntime: services.appleContainerRuntime,
            disconnectMCPWorkspace: { rootPath in
                await services.mcpSessionPool.disconnectWorkspace(rootPath: rootPath)
            }
        )
        let hooks = makeSessionLifecycleHooks(services: services, coordinator: coordinator)
        return SessionLifecycleCoordinator(dependencies: dependencies, hooks: hooks)
    }

    private static func makeSessionLifecycleHooks(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> SessionLifecycleHooks {
        let cancelEscalationsOnMain: @MainActor @Sendable (UUID) -> Void = { sessionID in
            coordinator.workbench?.modalRouter.cancelEscalations(for: sessionID)
        }
        let clearStagedDeltasOnMain: @MainActor @Sendable (UUID) -> Void = { sessionID in
            let staleDeltaIDs = services.stagedShadowDeltasByID
                .filter { $0.value.sessionID == sessionID }
                .map(\.key)
            for deltaID in staleDeltaIDs {
                services.stagedShadowDeltasByID.removeValue(forKey: deltaID)
            }
        }
        let evictUIOnMain: @MainActor @Sendable (UUID) -> Void = { sessionID in
            coordinator.onEvictTerminalSession?(sessionID)
            coordinator.workbench?.chatSession.evictSession(sessionID)
            coordinator.workbench?.promptComposer.evictSession(sessionID)
            coordinator.workbench?.orchestration.evictSession(sessionID)
            coordinator.workbench?.diagnostics.evictSession(sessionID)
            coordinator.workbench?.sourceControl.evictSession(sessionID)
        }
        let clearLastActiveOnMain: @MainActor @Sendable (UUID) -> Void = { sessionID in
            if services.profileStore.lastActiveSessionID == sessionID {
                services.profileStore.lastActiveSessionID = nil
            }
        }
        return SessionLifecycleHooks(
            resolveManifest: { await coordinator.resolveManifest(using: services, sessionID: $0) },
            cancelEscalations: { await cancelEscalationsOnMain($0) },
            clearStagedShadowDeltas: { await clearStagedDeltasOnMain($0) },
            cleanupSpeculativeRaces: { await services.speculativeRaceOrchestrator.cleanupRaces(for: $0) },
            evictUIAndTerminalSession: { await evictUIOnMain($0) },
            clearLastActiveSessionIfMatching: { await clearLastActiveOnMain($0) }
        )
    }

    private static func updateProjectTrust(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        projectID: UUID,
        isTrusted: Bool
    ) async throws -> ProjectResourceConfig {
        guard let updated = try await setProjectTrustOffMainActor(
            catalogService: services.catalogService,
            projectID: projectID,
            isTrusted: isTrusted
        ) else {
            throw LiveCompositionError.projectNotFound(projectID)
        }
        if let selectedSessionID = coordinator.workbench?.projects.selectedSessionID,
           coordinator.workbench?.projects.selectedSession?.projectID == projectID {
            _ = try? await services.kernel.setWorkspaceTrust(isTrusted, sessionID: selectedSessionID)
        }
        return updated
    }

    private static func updateProjectMaxDelegationDepth(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        projectID: UUID,
        maxDelegationDepth: Int
    ) async throws -> ProjectResourceConfig {
        guard let updated = try await setProjectMaxDelegationDepthOffMainActor(
            store: services.projectConfigStore,
            projectID: projectID,
            maxDelegationDepth: maxDelegationDepth
        ) else {
            throw LiveCompositionError.projectNotFound(projectID)
        }
        if let selectedSessionID = coordinator.workbench?.projects.selectedSessionID,
           coordinator.workbench?.projects.selectedSession?.projectID == projectID {
            services.turnOrchestrator.agentTreeRegistry.updateMaxDelegationDepth(
                sessionID: selectedSessionID,
                maxDelegationDepth: updated.maxDelegationDepth
            )
        }
        return updated
    }

    private static func createAndActivateProjectSession(
        services: RuntimeServiceGraph,
        projectID: UUID
    ) async throws -> AgentSessionManifest {
        guard let project = try await loadProjectConfigOffMainActor(
            store: services.projectConfigStore,
            projectID: projectID
        ) else {
            throw LiveCompositionError.projectNotFound(projectID)
        }
        let manifest = try await services.catalogService.createProjectSession(for: project)
        await services.ensureSessionBootstrapped(
            manifest,
            autoCleanPreviousEmptyScratch: services.profileStore.autoCleanEmptyScratchSessions
        )
        services.profileStore.lastActiveSessionID = manifest.sessionID
        return manifest
    }

    private static func createAndActivateScratchSession(
        services: RuntimeServiceGraph
    ) async throws -> AgentSessionManifest {
        let manifest = try await services.catalogService.createScratchSession()
        await services.ensureSessionBootstrapped(
            manifest,
            autoCleanPreviousEmptyScratch: services.profileStore.autoCleanEmptyScratchSessions
        )
        services.profileStore.lastActiveSessionID = manifest.sessionID
        return manifest
    }

    private static func promoteSessionToProject(
        services: RuntimeServiceGraph,
        sessionID: UUID,
        projectID: UUID
    ) async throws -> AgentSessionManifest {
        guard let project = try await loadProjectConfigOffMainActor(
            store: services.projectConfigStore,
            projectID: projectID
        ) else {
            throw LiveCompositionError.projectNotFound(projectID)
        }
        let promoted = try await services.kernel.promoteSessionToProject(
            sessionID: sessionID,
            targetProject: project
        )
        guard let promoted else {
            throw LiveCompositionError.sessionNotFound(sessionID)
        }
        return promoted
    }

    private static func mutateManifest(
        services: RuntimeServiceGraph,
        sessionID: UUID,
        mutate: @escaping @Sendable (inout AgentSessionManifest) -> Void
    ) async throws -> AgentSessionManifest {
        let updated = try await services.kernel.updateSessionManifest(
            sessionID: sessionID,
            mutate: mutate
        )
        guard let updated else {
            throw LiveCompositionError.sessionNotFound(sessionID)
        }
        return updated
    }
}
