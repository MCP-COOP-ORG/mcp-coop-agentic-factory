// ABOUTME: AppComposition/LiveProjectsAndSettingsPorts.swift
// ROLE: Боевые адаптеры SettingsActionPort и ProjectsActionPort поверх AppProfileStore, Keychain и SessionCatalogService.
// BOUNDARIES: Запрещены публичные объявления (public), UI-компоненты SwiftUI и прямое хранение состояния вне сервисов.
// CONTEXT: Модуль AppComposition пакета AgenticFactoryKit.

package import Foundation
package import PresentationState
import DesignSystem
import Domain
import EngineRuntime
import EngineSandbox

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
                await buildSettingsSnapshot(services: services)
            },
            saveThemeMode: { mode in
                services.profileStore.themeMode = mode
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
            detectInstalledIDEs: {
                services.workspaceSystem.detectInstalledIDEs()
            },
            pickCustomIDE: {
                services.workspaceSystem.pickExternalIDEApplication()
            },
            saveModelCatalog: { catalog in
                try services.modelCatalogStore.saveCatalogConfiguration(catalog)
                if let activeSessionID = coordinator.workbench?.orchestration.activeSessionID {
                    await coordinator.workbench?.orchestration.loadOrchestration(for: activeSessionID)
                }
            },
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
        attachZeroTrustSettingsHandlers(to: &port, services: services, coordinator: coordinator)
        return port
    }

    private static func buildSettingsSnapshot(services: RuntimeServiceGraph) async -> SettingsSnapshot {
        let profile = services.profileStore
        services.languageManager.currentLanguage = profile.languageCode

        let installedIDEs = services.workspaceSystem.detectInstalledIDEs()
        let payload = await loadSettingsPayloadOffMainActor(
            modelCatalogStore: services.modelCatalogStore,
            llmKeychainStore: services.llmKeychainStore
        )
        let ociStatus = await loadOCIImageStatusConcurrently(manager: services.ociImageManager)

        return SettingsSnapshot(
            themeMode: profile.themeMode,
            languageCode: profile.languageCode,
            engineeringMode: profile.engineeringMode,
            contextGraphMode: profile.contextGraphMode,
            apiRateLimitMode: profile.apiRateLimitMode,
            sandboxRoutingPolicy: profile.sandboxRoutingPolicy,
            ociImageStatus: ociStatus,
            sandboxResourceQuota: profile.sandboxResourceQuota,
            projectSecurityPolicy: profile.projectSecurityPolicy,
            autoCleanEmptyScratchSessions: profile.autoCleanEmptyScratchSessions,
            externalIDE: profile.externalIDE,
            installedIDEs: installedIDEs,
            modelCatalog: payload.modelCatalog,
            configuredAPIKeyModelIDs: payload.configuredIDs
        )
    }

    package static func makeProjectsPort(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> ProjectsActionPort {
        ProjectsActionPort(
            loadCatalog: makeLoadCatalogHandler(services: services),
            pickAndAddProject: {
                guard let selectedURL = services.workspaceSystem.pickProjectDirectory() else { return nil }
                return try services.catalogService.registerOrUpdateProject(at: selectedURL)
            },
            addProjectAtURL: { try services.catalogService.registerOrUpdateProject(at: $0) },
            removeProject: {
                try await removeProjectWithSessions(services: services, coordinator: coordinator, projectID: $0)
            },
            setProjectTrusted: {
                try await updateProjectTrust(services: services, coordinator: coordinator, projectID: $0, isTrusted: $1)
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
            deleteSession: {
                try await deleteSessionCompletely(services: services, coordinator: coordinator, sessionID: $0)
            },
            isSessionEmpty: { await services.kernel.isSessionUnusedAndEmpty(sessionID: $0) },
            promoteScratchToProject: { try await promoteSessionToProject(
                services: services,
                sessionID: $0,
                projectID: $1
            ) },
            revealProjectInFinder: { services.workspaceSystem.revealInFinder(url: URL(
                fileURLWithPath: $0,
                isDirectory: true
            )) },
            copyToPasteboard: { services.workspaceSystem.copyToPasteboard($0) },
            addProjectAllowedDomain: { try await updateAllowedDomain(
                services: services,
                projectID: $0,
                domain: $1,
                add: true
            ) },
            removeProjectAllowedDomain: { try await updateAllowedDomain(
                services: services,
                projectID: $0,
                domain: $1,
                add: false
            ) }
        )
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

    private static func removeProjectWithSessions(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        projectID: UUID
    ) async throws {
        let ownedSessionIDs = await collectOwnedProjectSessionIDsOffMainActor(
            projectConfigStore: services.projectConfigStore,
            sessionEventStore: services.sessionEventStore,
            projectID: projectID
        )
        for sessionID in ownedSessionIDs {
            try await deleteSessionCompletely(services: services, coordinator: coordinator, sessionID: sessionID)
        }
        try await deleteProjectConfigOffMainActor(
            catalogService: services.catalogService,
            projectID: projectID
        )
    }

    private static func updateProjectTrust(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        projectID: UUID,
        isTrusted: Bool
    ) async throws -> ProjectResourceConfig {
        guard let updated = try services.catalogService.setProjectTrust(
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

    private static func createAndActivateProjectSession(
        services: RuntimeServiceGraph,
        projectID: UUID
    ) async throws -> AgentSessionManifest {
        guard let project = try services.projectConfigStore.loadProjectConfig(id: projectID) else {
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
        guard let project = try services.projectConfigStore.loadProjectConfig(id: projectID) else {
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

    @concurrent
    private static func collectOwnedProjectSessionIDsOffMainActor(
        projectConfigStore: ProjectConfigStore,
        sessionEventStore: JSONLSessionEventStore,
        projectID: UUID
    ) async -> [UUID] {
        let project = try? projectConfigStore.loadProjectConfig(id: projectID)
        let allManifests = await (try? sessionEventStore.loadAllManifests()) ?? []
        return allManifests
            .filter { $0.belongsToProject(id: projectID, rootDirectoryPath: project?.rootDirectoryPath) }
            .map(\.sessionID)
    }

    @concurrent
    private static func deleteProjectConfigOffMainActor(
        catalogService: SessionCatalogService,
        projectID: UUID
    ) async throws {
        try catalogService.deleteProjectConfig(id: projectID)
    }

    private static func deleteSessionCompletely(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        sessionID: UUID
    ) async throws {
        let manifest = await coordinator.resolveManifest(using: services, sessionID: sessionID)
        services.turnOrchestrator.cancellationRegistry.cancelSession(sessionID)
        await services.kernel.cancelActiveTurnExecutions(sessionID: sessionID)
        coordinator.workbench?.modalRouter.cancelEscalations(for: sessionID)
        services.sandboxPolicyService.clearSessionPermissionRules(for: sessionID)
        await services.egressProxyService.clearSessionAllowedDomains(for: sessionID)
        await services.zeroSecretGateway.evictSession(sessionID)
        await services.appleContainerRuntime.evictSession(chatSessionID: sessionID)
        if let isolatedPath = manifest?.authority.checkoutContext?.isolatedDirectoryPath, !isolatedPath.isEmpty {
            await services.mcpSessionPool.disconnectWorkspace(rootPath: isolatedPath)
        } else if let manifest, manifest.authority.mode.isScratch {
            await services.mcpSessionPool.disconnectWorkspace(rootPath: manifest.authority.rootDirectoryURL.path)
        }
        let staleDeltaIDs = services.stagedShadowDeltasByID
            .filter { $0.value.sessionID == sessionID }
            .map(\.key)
        for deltaID in staleDeltaIDs {
            services.stagedShadowDeltasByID.removeValue(forKey: deltaID)
        }
        coordinator.onEvictTerminalSession?(sessionID)
        coordinator.workbench?.chatSession.evictSession(sessionID)
        coordinator.workbench?.promptComposer.evictSession(sessionID)
        coordinator.workbench?.orchestration.evictSession(sessionID)
        try await services.kernel.deleteSession(sessionID: sessionID)
        if services.profileStore.lastActiveSessionID == sessionID {
            services.profileStore.lastActiveSessionID = nil
        }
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

    @concurrent
    private static func loadSettingsPayloadOffMainActor(
        modelCatalogStore: ModelCatalogStore,
        llmKeychainStore: any LLMKeychainStoring
    ) async -> (
        modelCatalog: LLMModelCatalogConfiguration,
        configuredIDs: Set<UUID>
    ) {
        let modelCatalog = (try? modelCatalogStore.loadCatalogConfiguration())
            ?? LLMModelCatalogConfiguration()

        var configuredIDs: Set<UUID> = []
        for model in modelCatalog.models {
            if let key = try? llmKeychainStore.loadAPIKey(forModelID: model.id),
               !key.isEmpty {
                configuredIDs.insert(model.id)
            }
        }
        return (modelCatalog, configuredIDs)
    }

    @concurrent
    private static func saveAPIKeyOffMainActor(
        store: any LLMKeychainStoring,
        modelID: UUID,
        apiKey: String
    ) async throws {
        try store.saveAPIKey(apiKey, forModelID: modelID)
    }

    @concurrent
    private static func deleteAPIKeyOffMainActor(
        store: any LLMKeychainStoring,
        modelID: UUID
    ) async throws {
        try store.deleteAPIKey(forModelID: modelID)
    }

    @concurrent
    private static func hasAPIKeyOffMainActor(
        store: any LLMKeychainStoring,
        modelID: UUID
    ) async -> Bool {
        guard let stored = try? store.loadAPIKey(forModelID: modelID) else {
            return false
        }
        return !stored.isEmpty
    }

    @concurrent
    private static func loadProjectsCatalogOffMainActor(
        catalogService: SessionCatalogService
    ) async throws -> (projects: [ProjectResourceConfig], sessions: [AgentSessionManifest]) {
        let projects = try catalogService.loadAllProjects()
        let sessions = try await catalogService.loadAllSessionManifests()
        return (projects, sessions)
    }

    @concurrent
    private static func addAllowedDomainOffMainActor(
        catalogService: SessionCatalogService,
        projectID: UUID,
        domain: String
    ) async throws -> ProjectResourceConfig? {
        try catalogService.addAllowedNetworkDomain(domain, projectID: projectID)
    }

    @concurrent
    private static func removeAllowedDomainOffMainActor(
        catalogService: SessionCatalogService,
        projectID: UUID,
        domain: String
    ) async throws -> ProjectResourceConfig? {
        try catalogService.removeAllowedNetworkDomain(domain, projectID: projectID)
    }
}
