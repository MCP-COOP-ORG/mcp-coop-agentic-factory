// ABOUTME: AppComposition/LiveProjectsAndSettingsPorts.swift
// ROLE: Боевые адаптеры SettingsActionPort и ProjectsActionPort поверх AppProfileStore, Keychain и SessionCatalogService.
// BOUNDARIES: Запрещены публичные объявления (public), UI-компоненты SwiftUI и прямое хранение состояния вне сервисов.
// CONTEXT: Модуль AppComposition пакета AgenticFactoryKit.

import DesignSystem
import Domain
import EngineRuntime
import EngineSandbox
import Foundation
import PlatformServices
package import PresentationState

/// Слабая ссылка на `WorkbenchStateContainer`, устраняющая циклическую зависимость при сборке портов.
package final class WorkbenchCoordinatorBox {
    package weak var workbench: WorkbenchStateContainer?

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
        SettingsActionPort(
            loadSettings: {
                let profile = services.profileStore
                services.languageManager.currentLanguage = profile.languageCode

                let installedIDEs = services.workspaceSystem.detectInstalledIDEs()
                let modelCatalogStore = services.modelCatalogStore
                let llmKeychainStore = services.llmKeychainStore
                let payload = await loadSettingsPayloadOffMainActor(
                    modelCatalogStore: modelCatalogStore,
                    llmKeychainStore: llmKeychainStore
                )

                return SettingsSnapshot(
                    themeMode: profile.themeMode,
                    languageCode: profile.languageCode,
                    engineeringMode: profile.engineeringMode,
                    contextGraphMode: profile.contextGraphMode,
                    apiRateLimitMode: profile.apiRateLimitMode,
                    sandboxRoutingPolicy: profile.sandboxRoutingPolicy,
                    autoCleanEmptyScratchSessions: profile.autoCleanEmptyScratchSessions,
                    externalIDE: profile.externalIDE,
                    installedIDEs: installedIDEs,
                    modelCatalog: payload.modelCatalog,
                    configuredAPIKeyModelIDs: payload.configuredIDs
                )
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
                let store = services.llmKeychainStore
                try await saveAPIKeyOffMainActor(store: store, modelID: modelID, apiKey: apiKey)
            },
            deleteAPIKey: { modelID in
                let store = services.llmKeychainStore
                try await deleteAPIKeyOffMainActor(store: store, modelID: modelID)
            },
            hasAPIKey: { modelID in
                let store = services.llmKeychainStore
                return await hasAPIKeyOffMainActor(store: store, modelID: modelID)
            }
        )
    }

    package static func makeProjectsPort(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> ProjectsActionPort {
        ProjectsActionPort(
            loadCatalog: {
                let catalogService = services.catalogService
                let loaded = try await loadProjectsCatalogOffMainActor(catalogService: catalogService)
                return ProjectsCatalogSnapshot(projects: loaded.projects, sessions: loaded.sessions)
            },
            pickAndAddProject: {
                guard let selectedURL = services.workspaceSystem.pickProjectDirectory() else {
                    return nil
                }
                return try services.catalogService.registerOrUpdateProject(at: selectedURL)
            },
            addProjectAtURL: { directoryURL in
                try services.catalogService.registerOrUpdateProject(at: directoryURL)
            },
            removeProject: { projectID in
                let ownedSessionIDs = await collectOwnedProjectSessionIDsOffMainActor(
                    projectConfigStore: services.projectConfigStore,
                    sessionEventStore: services.sessionEventStore,
                    projectID: projectID
                )
                for sessionID in ownedSessionIDs {
                    try await deleteSessionCompletely(services: services, sessionID: sessionID)
                }
                try await deleteProjectConfigOffMainActor(
                    catalogService: services.catalogService,
                    projectID: projectID
                )
            },
            setProjectTrusted: { projectID, isTrusted in
                guard let updated = try services.catalogService.setProjectTrust(
                    projectID: projectID,
                    isTrusted: isTrusted
                ) else {
                    throw LiveCompositionError.projectNotFound(projectID)
                }
                if coordinator.workbench?.projects.selectedSession?.projectID == projectID {
                    _ = try? await services.kernel.setActiveWorkspaceTrust(isTrusted)
                }
                return updated
            },
            createProjectSession: { projectID in
                guard let project = try services.projectConfigStore.loadProjectConfig(id: projectID) else {
                    throw LiveCompositionError.projectNotFound(projectID)
                }
                let manifest = try await services.catalogService.createProjectSession(for: project)
                await services.activateSessionInKernel(
                    manifest,
                    autoCleanPreviousEmptyScratch: services.profileStore.autoCleanEmptyScratchSessions
                )
                services.profileStore.lastActiveSessionID = manifest.sessionID
                return manifest
            },
            createScratchSession: {
                let manifest = try await services.catalogService.createScratchSession()
                await services.activateSessionInKernel(
                    manifest,
                    autoCleanPreviousEmptyScratch: services.profileStore.autoCleanEmptyScratchSessions
                )
                services.profileStore.lastActiveSessionID = manifest.sessionID
                return manifest
            },
            renameSession: { sessionID, newTitle in
                try await mutateManifest(services: services, sessionID: sessionID) { manifest in
                    manifest.title = newTitle
                    manifest.isCustomTitle = true
                    manifest.updatedAt = Date()
                }
            },
            setSessionPinned: { sessionID, isPinned in
                try await mutateManifest(services: services, sessionID: sessionID) { manifest in
                    manifest.isPinned = isPinned
                }
            },
            setSessionArchived: { sessionID, isArchived in
                try await mutateManifest(services: services, sessionID: sessionID) { manifest in
                    manifest.isArchived = isArchived
                    manifest.updatedAt = Date()
                }
            },
            markSessionRead: { sessionID, isUnread in
                try await mutateManifest(services: services, sessionID: sessionID) { manifest in
                    manifest.isUnread = isUnread
                }
            },
            deleteSession: { sessionID in
                try await deleteSessionCompletely(services: services, sessionID: sessionID)
            },
            isSessionEmpty: { sessionID in
                await services.kernel.isSessionUnusedAndEmpty(sessionID: sessionID)
            },
            promoteScratchToProject: { sessionID, projectID in
                guard let project = try services.projectConfigStore.loadProjectConfig(id: projectID) else {
                    throw LiveCompositionError.projectNotFound(projectID)
                }
                let promoted: AgentSessionManifest?
                if services.activeKernelSessionID == sessionID {
                    promoted = try await services.kernel.promoteSessionToProject(
                        sessionID: sessionID,
                        targetProject: project
                    )
                } else {
                    promoted = try await services.catalogService.promoteStoredSessionToProject(
                        sessionID: sessionID,
                        targetProject: project
                    )
                }
                guard let promoted else {
                    throw LiveCompositionError.sessionNotFound(sessionID)
                }
                return promoted
            },
            revealProjectInFinder: { rootDirectoryPath in
                services.workspaceSystem.revealInFinder(
                    url: URL(fileURLWithPath: rootDirectoryPath, isDirectory: true)
                )
            },
            copyToPasteboard: { text in
                services.workspaceSystem.copyToPasteboard(text)
            },
            addProjectAllowedDomain: { projectID, domain in
                guard let updated = try await addAllowedDomainOffMainActor(
                    catalogService: services.catalogService,
                    projectID: projectID,
                    domain: domain
                ) else {
                    throw LiveCompositionError.projectNotFound(projectID)
                }
                return updated
            },
            removeProjectAllowedDomain: { projectID, domain in
                guard let updated = try await removeAllowedDomainOffMainActor(
                    catalogService: services.catalogService,
                    projectID: projectID,
                    domain: domain
                ) else {
                    throw LiveCompositionError.projectNotFound(projectID)
                }
                return updated
            }
        )
    }

    @concurrent
    private static func collectOwnedProjectSessionIDsOffMainActor(
        projectConfigStore: ProjectConfigStore,
        sessionEventStore: JSONLSessionEventStore,
        projectID: UUID
    ) async -> [UUID] {
        let project = try? projectConfigStore.loadProjectConfig(id: projectID)
        let allManifests = (try? await sessionEventStore.loadAllManifests()) ?? []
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
        sessionID: UUID
    ) async throws {
        if services.activeKernelSessionID == sessionID {
            try await services.kernel.deleteSession(sessionID: sessionID)
            services.activeKernelSessionID = nil
        } else {
            try await services.catalogService.deleteSessionFromDisk(sessionID: sessionID)
        }
        if services.profileStore.lastActiveSessionID == sessionID {
            services.profileStore.lastActiveSessionID = nil
        }
    }

    private static func mutateManifest(
        services: RuntimeServiceGraph,
        sessionID: UUID,
        mutate: @escaping @Sendable (inout AgentSessionManifest) -> Void
    ) async throws -> AgentSessionManifest {
        let updated: AgentSessionManifest?
        if services.activeKernelSessionID == sessionID {
            updated = try await services.kernel.updateSessionManifest(
                sessionID: sessionID,
                mutate: mutate
            )
        } else {
            updated = try await services.catalogService.updateSessionManifest(
                sessionID: sessionID,
                mutate: mutate
            )
        }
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
