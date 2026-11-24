// ABOUTME: AppComposition/LiveProjectsAndSettingsPorts+ZeroTrust.swift
// ROLE: Фоновые @concurrent-адаптеры SettingsActionPort для OCI Micro-VM, квот ресурсов, Zero-Secret и политик браузера.
// BOUNDARIES: Запрещены публичные объявления (public), UI-компоненты SwiftUI и блокирующий I/O на @MainActor.
// CONTEXT: Выделенное расширение LiveProjectsAndSettingsPorts в модуле AppComposition.

import Domain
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
            guard let sessionID = coordinator.workbench?.projects.selectedSessionID,
                  let manifest = await coordinator.resolveManifest(using: services, sessionID: sessionID),
                  let projectID = manifest.projectID else {
                var policy = services.profileStore.projectSecurityPolicy
                policy.allowedEgressDomains.removeAll { $0 == normalized }
                services.profileStore.projectSecurityPolicy = policy
                return
            }
            let store = services.projectConfigStore
            try await revokeEgressDomainConcurrently(domain: normalized, projectID: projectID, store: store)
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
}
