// ABOUTME: EngineRuntime/Kernel/SessionLifecycleCoordinator.swift
// ROLE: Координатор полного каскадного удаления сессии и удаления проекта со всеми принадлежащими ему сессиями.
// BOUNDARIES: Запрещены @MainActor-хранение состояния, SwiftUI и AppStrings; UI-очистка передаётся через Sendable-хуки.
// CONTEXT: Переносит бизнес-оркестрацию teardown сессий и проектов из AppComposition в EngineRuntime.

package import Domain
package import EngineSandbox
package import Foundation

/// Зависимости движка для каскадного завершения и удаления сессий/проектов.
package struct SessionLifecycleDependencies: Sendable {
    package let kernel: AgentKernel
    package let catalogService: SessionCatalogService
    package let projectConfigStore: ProjectConfigStore
    package let sessionEventStore: JSONLSessionEventStore
    package let turnOrchestrator: RuntimeTurnOrchestrator
    package let sandboxPolicyService: RuntimeSandboxPolicyService
    package let egressProxyService: SandboxEgressProxyService
    package let zeroSecretGateway: ZeroSecretGatewayService
    package let appleContainerRuntime: AppleContainerSandboxRuntime
    package let disconnectMCPWorkspace: @Sendable (String) async -> Void

    package init(
        kernel: AgentKernel,
        catalogService: SessionCatalogService,
        projectConfigStore: ProjectConfigStore,
        sessionEventStore: JSONLSessionEventStore,
        turnOrchestrator: RuntimeTurnOrchestrator,
        sandboxPolicyService: RuntimeSandboxPolicyService,
        egressProxyService: SandboxEgressProxyService,
        zeroSecretGateway: ZeroSecretGatewayService,
        appleContainerRuntime: AppleContainerSandboxRuntime,
        disconnectMCPWorkspace: @escaping @Sendable (String) async -> Void = { _ in }
    ) {
        self.kernel = kernel
        self.catalogService = catalogService
        self.projectConfigStore = projectConfigStore
        self.sessionEventStore = sessionEventStore
        self.turnOrchestrator = turnOrchestrator
        self.sandboxPolicyService = sandboxPolicyService
        self.egressProxyService = egressProxyService
        self.zeroSecretGateway = zeroSecretGateway
        self.appleContainerRuntime = appleContainerRuntime
        self.disconnectMCPWorkspace = disconnectMCPWorkspace
    }
}

/// Опциональные хуки уровня приложения/UI, вызываемые при каскадном удалении сессии.
package struct SessionLifecycleHooks: Sendable {
    package let resolveManifest: (@Sendable (UUID) async -> AgentSessionManifest?)?
    package let cancelEscalations: @Sendable (UUID) async -> Void
    package let clearStagedShadowDeltas: @Sendable (UUID) async -> Void
    package let cleanupSpeculativeRaces: @Sendable (UUID) async -> Void
    package let evictUIAndTerminalSession: @Sendable (UUID) async -> Void
    package let clearLastActiveSessionIfMatching: @Sendable (UUID) async -> Void

    package init(
        resolveManifest: (@Sendable (UUID) async -> AgentSessionManifest?)? = nil,
        cancelEscalations: @escaping @Sendable (UUID) async -> Void = { _ in },
        clearStagedShadowDeltas: @escaping @Sendable (UUID) async -> Void = { _ in },
        cleanupSpeculativeRaces: @escaping @Sendable (UUID) async -> Void = { _ in },
        evictUIAndTerminalSession: @escaping @Sendable (UUID) async -> Void = { _ in },
        clearLastActiveSessionIfMatching: @escaping @Sendable (UUID) async -> Void = { _ in }
    ) {
        self.resolveManifest = resolveManifest
        self.cancelEscalations = cancelEscalations
        self.clearStagedShadowDeltas = clearStagedShadowDeltas
        self.cleanupSpeculativeRaces = cleanupSpeculativeRaces
        self.evictUIAndTerminalSession = evictUIAndTerminalSession
        self.clearLastActiveSessionIfMatching = clearLastActiveSessionIfMatching
    }
}

/// Чистый неизолированный координатор жизненного цикла удаления сессий и проектов в `EngineRuntime`.
package final class SessionLifecycleCoordinator: Sendable {
    private let dependencies: SessionLifecycleDependencies
    private let hooks: SessionLifecycleHooks

    package init(
        dependencies: SessionLifecycleDependencies,
        hooks: SessionLifecycleHooks = SessionLifecycleHooks()
    ) {
        self.dependencies = dependencies
        self.hooks = hooks
    }

    /// Полностью останавливает активные ходы, очищает песочницу, MCP и UI-состояние, затем удаляет сессию из ядра.
    package func deleteSessionCompletely(sessionID: UUID) async throws {
        let manifest: AgentSessionManifest? = if let resolver = hooks.resolveManifest {
            await resolver(sessionID)
        } else {
            try? await dependencies.sessionEventStore.loadManifest(sessionID: sessionID)
        }

        dependencies.turnOrchestrator.cancellationRegistry.cancelSession(sessionID)
        await dependencies.kernel.cancelActiveTurnExecutions(sessionID: sessionID)
        await hooks.cancelEscalations(sessionID)

        dependencies.sandboxPolicyService.clearSessionPermissionRules(for: sessionID)
        dependencies.turnOrchestrator.subagentContextTracker.evictSession(sessionID)
        dependencies.turnOrchestrator.agentTreeRegistry.evictSession(sessionID)
        await dependencies.turnOrchestrator.disjointPathGuard.releaseAllClaims(
            in: sessionID,
            removeIsolatedSnapshots: true
        )
        await dependencies.egressProxyService.clearSessionAllowedDomains(for: sessionID)
        await dependencies.zeroSecretGateway.evictSession(sessionID)
        await dependencies.appleContainerRuntime.evictSession(chatSessionID: sessionID)
        await dependencies.sandboxPolicyService.cleanupBrowserSession(sessionID)
        await disconnectSessionMCPWorkspaces(manifest: manifest)

        await hooks.clearStagedShadowDeltas(sessionID)
        await hooks.cleanupSpeculativeRaces(sessionID)
        await hooks.evictUIAndTerminalSession(sessionID)

        try await dependencies.kernel.deleteSession(sessionID: sessionID)
        await hooks.clearLastActiveSessionIfMatching(sessionID)
    }

    /// Удаляет все сессии, принадлежащие проекту, и затем удаляет конфигурацию самого проекта.
    package func removeProjectWithSessions(projectID: UUID) async throws {
        let ownedSessionIDs = await Self.collectOwnedProjectSessionIDs(
            projectConfigStore: dependencies.projectConfigStore,
            sessionEventStore: dependencies.sessionEventStore,
            projectID: projectID
        )
        for sessionID in ownedSessionIDs {
            try await deleteSessionCompletely(sessionID: sessionID)
        }
        try await Self.deleteProjectConfig(
            catalogService: dependencies.catalogService,
            projectID: projectID
        )
    }

    private func disconnectSessionMCPWorkspaces(manifest: AgentSessionManifest?) async {
        if let isolatedPath = manifest?.authority.checkoutContext?.isolatedDirectoryPath, !isolatedPath.isEmpty {
            await dependencies.disconnectMCPWorkspace(isolatedPath)
        } else if let manifest, manifest.authority.mode.isScratch {
            await dependencies.disconnectMCPWorkspace(manifest.authority.rootDirectoryURL.path)
        }
    }

    @concurrent
    private static func collectOwnedProjectSessionIDs(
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
    private static func deleteProjectConfig(
        catalogService: SessionCatalogService,
        projectID: UUID
    ) async throws {
        try catalogService.deleteProjectConfig(id: projectID)
    }
}
