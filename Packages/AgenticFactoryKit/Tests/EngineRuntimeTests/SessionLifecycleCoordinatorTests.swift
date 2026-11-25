// ABOUTME: EngineRuntimeTests/SessionLifecycleCoordinatorTests.swift
// ROLE: Юнит-тесты координатора SessionLifecycleCoordinator: каскадное удаление сессии и удаление проекта с сессиями.
// BOUNDARIES: Тестирует SessionLifecycleCoordinator во временной файловой системе без UI и сетевых вызовов.
// CONTEXT: Верифицирует очистку политик, ядра, каталога и вызов Sendable-хуков при удалении сессии и проекта.

import CommonFoundation
@testable import Domain
@testable import EngineRuntime
@testable import EngineSandbox
import Foundation
import Testing

@Suite("SessionLifecycleCoordinator")
struct SessionLifecycleCoordinatorTests {
    @Test
    func `deleteSessionCompletely cleans up sandbox rules, invokes UI hooks, and deletes session from kernel`(
    ) async throws {
        let env = try SubagentTestEnvironment.make()
        defer { env.cleanup() }

        let harness = try makeLifecycleHarness(env: env)
        let authority = try await env.kernel.bootstrapSession()
        let sessionID = authority.sessionID

        harness.sandboxPolicyService.upsertPermissionRule(
            LocalPermissionRule(
                scope: .session,
                sessionID: sessionID,
                subject: .networkDomain("example.com"),
                resolution: .approveOnce
            )
        )

        try await harness.coordinator.deleteSessionCompletely(sessionID: sessionID)

        let hookCalls = harness.hookLog.read { $0 }
        #expect(hookCalls.cancelledEscalations == [sessionID])
        #expect(hookCalls.clearedShadowDeltas == [sessionID])
        #expect(hookCalls.evictedUI == [sessionID])
        #expect(hookCalls.clearedLastActive == [sessionID])
        #expect(
            harness.sandboxPolicyService.matchingPermissionResolution(
                for: .networkDomain("example.com"),
                projectID: nil,
                sessionID: sessionID
            ) == nil
        )
        let remainingManifests = try await harness.sessionEventStore.loadAllManifests()
        #expect(!remainingManifests.contains { $0.sessionID == sessionID })
    }

    @Test
    func `removeProjectWithSessions deletes owned sessions and removes project configuration`() async throws {
        let env = try SubagentTestEnvironment.make()
        defer { env.cleanup() }

        let harness = try makeLifecycleHarness(env: env)
        let projectRoot = env.rootURL.appendingPathComponent("demo-project", isDirectory: true)
        try FileManager.default.createDirectory(at: projectRoot, withIntermediateDirectories: true)

        let project = try harness.catalogService.registerOrUpdateProject(at: projectRoot)
        let manifest = try await harness.catalogService.createProjectSession(for: project)
        _ = try await env.kernel.bootstrapSession(sessionID: manifest.sessionID)

        try await harness.coordinator.removeProjectWithSessions(projectID: project.id)

        let projects = try harness.catalogService.loadAllProjects()
        #expect(!projects.contains { $0.id == project.id })

        let manifests = try await harness.sessionEventStore.loadAllManifests()
        #expect(!manifests.contains { $0.sessionID == manifest.sessionID })
        #expect(harness.hookLog.read { $0.evictedUI } == [manifest.sessionID])
    }

    private func makeLifecycleHarness(env: SubagentTestEnvironment) throws -> LifecycleTestHarness {
        let sessionEventStore = JSONLSessionEventStore(
            sessionsRootURL: env.rootURL.appendingPathComponent("sessions", isDirectory: true)
        )
        let projectConfigStore = ProjectConfigStore(
            projectsRootURL: env.rootURL.appendingPathComponent("projects", isDirectory: true)
        )
        let catalogService = SessionCatalogService(
            projectConfigStore: projectConfigStore,
            sessionStore: sessionEventStore,
            scratchProvider: ScratchWorkspaceProvider(
                baseSupportDirectoryURL: env.rootURL.appendingPathComponent("scratch", isDirectory: true)
            )
        )
        let sandboxPolicyService = RuntimeSandboxPolicyService()
        let deps = makeLifecycleDependencies(
            env: env,
            catalogService: catalogService,
            projectConfigStore: projectConfigStore,
            sessionEventStore: sessionEventStore,
            sandboxPolicyService: sandboxPolicyService
        )
        let hookLog = MutexBox(HookInvocationLog())
        let hooks = SessionLifecycleHooks(
            cancelEscalations: { id in hookLog.withLock { $0.cancelledEscalations.append(id) } },
            clearStagedShadowDeltas: { id in hookLog.withLock { $0.clearedShadowDeltas.append(id) } },
            evictUIAndTerminalSession: { id in hookLog.withLock { $0.evictedUI.append(id) } },
            clearLastActiveSessionIfMatching: { id in hookLog.withLock { $0.clearedLastActive.append(id) } }
        )
        return LifecycleTestHarness(
            coordinator: SessionLifecycleCoordinator(dependencies: deps, hooks: hooks),
            catalogService: catalogService,
            sessionEventStore: sessionEventStore,
            sandboxPolicyService: sandboxPolicyService,
            hookLog: hookLog
        )
    }

    private func makeLifecycleDependencies(
        env: SubagentTestEnvironment,
        catalogService: SessionCatalogService,
        projectConfigStore: ProjectConfigStore,
        sessionEventStore: JSONLSessionEventStore,
        sandboxPolicyService: RuntimeSandboxPolicyService
    ) -> SessionLifecycleDependencies {
        let auditLogger = SecurityAuditLedgerStore(fileURL: env.rootURL.appendingPathComponent("audit.jsonl"))
        let ociImageManager = OCIImageManager()
        let orchestrator = RuntimeTurnOrchestrator(
            kernel: env.kernel,
            keychainStore: env.keychain,
            llmClient: env.llmClient,
            decisionsClient: env.llmClient,
            mcpSessionPool: StubMCPSessionPool(),
            cancellationRegistry: env.cancellationRegistry,
            subagentContextTracker: env.tracker,
            homeDirectoryURL: env.rootURL
        )
        return SessionLifecycleDependencies(
            kernel: env.kernel,
            catalogService: catalogService,
            projectConfigStore: projectConfigStore,
            sessionEventStore: sessionEventStore,
            turnOrchestrator: orchestrator,
            sandboxPolicyService: sandboxPolicyService,
            egressProxyService: SandboxEgressProxyService(),
            zeroSecretGateway: ZeroSecretGatewayService(
                bindings: [],
                secretProvider: { _ in nil },
                auditLogger: auditLogger
            ),
            appleContainerRuntime: AppleContainerSandboxRuntime(
                imageManager: ociImageManager,
                auditLogger: auditLogger
            )
        )
    }
}

private struct HookInvocationLog: Sendable {
    var cancelledEscalations: [UUID] = []
    var clearedShadowDeltas: [UUID] = []
    var evictedUI: [UUID] = []
    var clearedLastActive: [UUID] = []
}

private struct LifecycleTestHarness {
    let coordinator: SessionLifecycleCoordinator
    let catalogService: SessionCatalogService
    let sessionEventStore: JSONLSessionEventStore
    let sandboxPolicyService: RuntimeSandboxPolicyService
    let hookLog: MutexBox<HookInvocationLog>
}
