// ABOUTME: AppComposition/LiveProjectsAndSettingsPorts+ZeroTrust.swift
// ROLE: Фоновые @concurrent-адаптеры SettingsActionPort для OCI Micro-VM, квот ресурсов, Zero-Secret и политик браузера.
// BOUNDARIES: Запрещены публичные объявления (public), UI-компоненты SwiftUI и блокирующий I/O на @MainActor.
// CONTEXT: Адаптирует политики Zero-Trust и конфигурацию изолированных микро-ВМ к действиям настроек.

import Domain
import EngineRuntime
import EngineSandbox
import Foundation
import PresentationState

extension LiveProjectsAndSettingsPorts {
    static func attachZeroTrustSettingsHandlers(
        to port: inout SettingsActionPort,
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) {
        port.loadOCIImageStatus = {
            await loadOCIImageStatusConcurrently(manager: services.ociImageManager)
        }
        port.pullOCIImage = makePullOCIImageHandler(services: services)
        port.removeOCIImage = makeRemoveOCIImageHandler(services: services)
        port.saveSandboxResourceQuota = { services.profileStore.sandboxResourceQuota = $0 }
        port.saveProjectSecurityPolicy = makeSaveProjectSecurityPolicyHandler(
            services: services,
            coordinator: coordinator
        )
        port.revokeEgressDomain = makeRevokeEgressDomainHandler(services: services, coordinator: coordinator)
        port.loadZeroSecretBindings = {
            await loadZeroSecretBindingsConcurrently(gateway: services.zeroSecretGateway)
        }
    }

    static func makePullOCIImageHandler(
        services: RuntimeServiceGraph
    ) -> @MainActor (@escaping @MainActor @Sendable (Double) -> Void) async throws -> OCIImageStatusSnapshot {
        { onProgress in
            let manager = services.ociImageManager
            return try await pullOCIImageConcurrently(manager: manager) { progress in
                Task { @MainActor in
                    onProgress(progress)
                }
            }
        }
    }

    static func makeRemoveOCIImageHandler(
        services: RuntimeServiceGraph
    ) -> @MainActor () async throws -> OCIImageStatusSnapshot {
        {
            let manager = services.ociImageManager
            return try await removeOCIImageConcurrently(manager: manager)
        }
    }

    static func makeRevokeEgressDomainHandler(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> @MainActor (String) async throws -> Void {
        { rawDomain in
            let normalized = LocalPermissionTokens.normalizeDomain(rawDomain)
            guard !normalized.isEmpty else { return }
            var policy = services.profileStore.projectSecurityPolicy
            policy.allowedEgressDomains.removeAll { $0 == normalized }
            services.profileStore.projectSecurityPolicy = policy
            guard let sessionID = coordinator.workbench?.projects.selectedSessionID,
                  let manifest = await coordinator.resolveManifest(using: services, sessionID: sessionID),
                  let projectID = manifest.projectID else {
                return
            }
            let store = services.projectConfigStore
            try await revokeEgressDomainConcurrently(domain: normalized, projectID: projectID, store: store)
            await coordinator.workbench?.projects.loadCatalog()
        }
    }

    static func makeSaveProjectSecurityPolicyHandler(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> @MainActor (ProjectSecurityPolicy) async throws -> Void {
        { policy in
            services.profileStore.projectSecurityPolicy = policy
            guard let sessionID = coordinator.workbench?.projects.selectedSessionID,
                  let manifest = await coordinator.resolveManifest(using: services, sessionID: sessionID),
                  let projectID = manifest.projectID else {
                return
            }
            let store = services.projectConfigStore
            try await saveProjectSecurityPolicyConcurrently(policy: policy, projectID: projectID, store: store)
        }
    }

    @concurrent
    nonisolated static func loadOCIImageStatusConcurrently(manager: OCIImageManager) async -> OCIImageStatusSnapshot {
        await manager.inspectStatus()
    }

    @concurrent
    private nonisolated static func pullOCIImageConcurrently(
        manager: OCIImageManager,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> OCIImageStatusSnapshot {
        try await manager.pullImage(onProgress: onProgress)
    }

    @concurrent
    private nonisolated static func removeOCIImageConcurrently(
        manager: OCIImageManager
    ) async throws -> OCIImageStatusSnapshot {
        try await manager.removeImage()
    }

    @concurrent
    private nonisolated static func loadZeroSecretBindingsConcurrently(
        gateway: ZeroSecretGatewayService
    ) async -> [ZeroSecretServiceBinding] {
        await gateway.currentBindings()
    }

    @concurrent
    private nonisolated static func revokeEgressDomainConcurrently(
        domain: String,
        projectID: UUID,
        store: ProjectConfigStore
    ) async throws {
        guard var config = try store.loadProjectConfig(id: projectID) else { return }
        config.projectSecurityPolicy.allowedEgressDomains.removeAll { $0 == domain }
        config.updatedAt = Date()
        try store.saveProjectConfig(config)
    }

    @concurrent
    private nonisolated static func saveProjectSecurityPolicyConcurrently(
        policy: ProjectSecurityPolicy,
        projectID: UUID,
        store: ProjectConfigStore
    ) async throws {
        _ = try store.updateProjectSecurityPolicy(policy, for: projectID)
    }

    @concurrent
    nonisolated static func saveModelCatalogOffMainActor(
        store: ModelCatalogStore,
        catalog: LLMModelCatalogConfiguration,
        rateLimitCoordinator: LLMRateLimitThrottleCoordinator,
        rateLimitMode: AgentAPIRateLimitMode,
        eventBus: AgentEventBus
    ) async throws {
        try store.saveCatalogConfiguration(catalog)
        for model in catalog.models {
            let snapshot = rateLimitCoordinator.makeLocalQuotaSnapshot(for: model, mode: rateLimitMode)
                ?? LLMProviderRateLimitSnapshot(
                    modelKey: rateLimitCoordinator.modelKey(for: model),
                    isDailyQuotaExhausted: false,
                    source: .localThrottleWindow
                )
            eventBus.publishModelRateLimit(snapshot)
        }
    }

    @concurrent
    nonisolated static func registerOrUpdateProjectOffMainActor(
        catalogService: SessionCatalogService,
        url: URL
    ) async throws -> ProjectResourceConfig {
        try catalogService.registerOrUpdateProject(at: url)
    }

    @concurrent
    nonisolated static func setProjectTrustOffMainActor(
        catalogService: SessionCatalogService,
        projectID: UUID,
        isTrusted: Bool
    ) async throws -> ProjectResourceConfig? {
        try catalogService.setProjectTrust(projectID: projectID, isTrusted: isTrusted)
    }

    @concurrent
    nonisolated static func setProjectMaxDelegationDepthOffMainActor(
        store: ProjectConfigStore,
        projectID: UUID,
        maxDelegationDepth: Int
    ) async throws -> ProjectResourceConfig? {
        guard var existing = try store.loadProjectConfig(id: projectID) else {
            return nil
        }
        existing.maxDelegationDepth = maxDelegationDepth
        existing.updatedAt = Date()
        try store.saveProjectConfig(existing)
        return existing
    }

    static func updateProjectAmbientRoutinePolicy(
        services: RuntimeServiceGraph,
        projectID: UUID,
        policy: AmbientRoutinePolicy
    ) async throws -> ProjectResourceConfig {
        guard let updated = try await setProjectAmbientRoutinePolicyOffMainActor(
            store: services.projectConfigStore,
            projectID: projectID,
            policy: policy
        ) else {
            throw LiveCompositionError.projectNotFound(projectID)
        }
        let projectRootURL = URL(fileURLWithPath: updated.rootDirectoryPath, isDirectory: true)
        await services.ambientRoutineScheduler.scheduleCheck(
            projectID: updated.id,
            projectRootURL: projectRootURL,
            policy: updated.ambientRoutinePolicy
        )
        return updated
    }

    @concurrent
    nonisolated static func setProjectAmbientRoutinePolicyOffMainActor(
        store: ProjectConfigStore,
        projectID: UUID,
        policy: AmbientRoutinePolicy
    ) async throws -> ProjectResourceConfig? {
        guard var existing = try store.loadProjectConfig(id: projectID) else {
            return nil
        }
        existing.ambientRoutinePolicy = policy
        existing.updatedAt = Date()
        try store.saveProjectConfig(existing)
        return existing
    }

    @concurrent
    nonisolated static func loadProjectConfigOffMainActor(
        store: ProjectConfigStore,
        projectID: UUID
    ) async throws -> ProjectResourceConfig? {
        try store.loadProjectConfig(id: projectID)
    }

    @concurrent
    nonisolated static func loadSettingsPayloadOffMainActor(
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
            if let key = try? await llmKeychainStore.loadAPIKeyNonBlocking(forModelID: model.id),
               !key.isEmpty {
                configuredIDs.insert(model.id)
            }
        }
        return (modelCatalog, configuredIDs)
    }

    @concurrent
    nonisolated static func saveAPIKeyOffMainActor(
        store: any LLMKeychainStoring,
        modelID: UUID,
        apiKey: String
    ) async throws {
        try await store.saveAPIKeyNonBlocking(apiKey, forModelID: modelID)
    }

    @concurrent
    nonisolated static func deleteAPIKeyOffMainActor(
        store: any LLMKeychainStoring,
        modelID: UUID
    ) async throws {
        try await store.deleteAPIKeyNonBlocking(forModelID: modelID)
    }

    @concurrent
    nonisolated static func hasAPIKeyOffMainActor(
        store: any LLMKeychainStoring,
        modelID: UUID
    ) async -> Bool {
        guard let stored = try? await store.loadAPIKeyNonBlocking(forModelID: modelID) else {
            return false
        }
        return !stored.isEmpty
    }

    @concurrent
    nonisolated static func loadProjectsCatalogOffMainActor(
        catalogService: SessionCatalogService
    ) async throws -> (projects: [ProjectResourceConfig], sessions: [AgentSessionManifest]) {
        let projects = try catalogService.loadAllProjects()
        let sessions = try await catalogService.loadAllSessionManifests()
        return (projects, sessions)
    }

    @concurrent
    nonisolated static func addAllowedDomainOffMainActor(
        catalogService: SessionCatalogService,
        projectID: UUID,
        domain: String
    ) async throws -> ProjectResourceConfig? {
        try catalogService.addAllowedNetworkDomain(domain, projectID: projectID)
    }

    @concurrent
    nonisolated static func removeAllowedDomainOffMainActor(
        catalogService: SessionCatalogService,
        projectID: UUID,
        domain: String
    ) async throws -> ProjectResourceConfig? {
        try catalogService.removeAllowedNetworkDomain(domain, projectID: projectID)
    }
}
