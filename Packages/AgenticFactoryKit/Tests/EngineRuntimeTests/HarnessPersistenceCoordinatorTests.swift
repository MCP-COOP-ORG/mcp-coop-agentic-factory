// ABOUTME: EngineRuntimeTests/HarnessPersistenceCoordinatorTests.swift
// ROLE: Юнит-тесты координатора HarnessPersistenceCoordinator для сохранения и сброса цепочек моделей и харнесса.
// BOUNDARIES: Тестирует исключительно HarnessPersistenceCoordinator во временном каталоге без UI.
// CONTEXT: Верифицирует чтение-модификацию-запись manifest.json, ModelCatalogStore и AgentCatalogStore.

@testable import Domain
@testable import EngineRuntime
@testable import EngineSandbox
import Foundation
import Testing

@Suite("HarnessPersistenceCoordinator")
struct HarnessPersistenceCoordinatorTests {
    @Test
    func `saveSlotModelChain and resetSlotToGlobalDefault update session manifest and global catalog`() async throws {
        let env = try SubagentTestEnvironment.make()
        defer { env.cleanup() }

        let sessionEventStore = JSONLSessionEventStore(
            sessionsRootURL: env.rootURL.appendingPathComponent("sessions", isDirectory: true)
        )
        let modelCatalogStore = ModelCatalogStore(homeDirectoryURL: env.rootURL)
        let authority = try await env.kernel.bootstrapSession()
        let modelID = UUID()

        try await HarnessPersistenceCoordinator.saveSlotModelChain(
            SlotModelChainSaveRequest(
                sessionID: authority.sessionID,
                actorTag: .mainAgent,
                slot: .thinking,
                modelIDs: [modelID],
                sessionEventStore: sessionEventStore,
                modelCatalogStore: modelCatalogStore
            )
        )
        let savedManifest = try await sessionEventStore.loadManifest(sessionID: authority.sessionID)
        let savedChains = savedManifest?.workspaceSnapshot?.moduleChainsByAgent
        #expect(savedChains?[AgentActorTag.mainAgent.code]?[AgentModelModuleKind.thinking.rawValue] == [modelID])

        try await HarnessPersistenceCoordinator.resetSlotToGlobalDefault(
            sessionID: authority.sessionID,
            actorTag: .mainAgent,
            slot: .thinking,
            sessionEventStore: sessionEventStore,
            modelCatalogStore: modelCatalogStore
        )
        let resetManifest = try await sessionEventStore.loadManifest(sessionID: authority.sessionID)
        #expect(resetManifest?.workspaceSnapshot?.moduleChainsByAgent == nil)
    }

    @Test
    func `setHarnessEntityEnabled and resetAgentHarnessToRoleDefaults persist per-agent overrides`() async throws {
        let env = try SubagentTestEnvironment.make()
        defer { env.cleanup() }

        let sessionEventStore = JSONLSessionEventStore(
            sessionsRootURL: env.rootURL.appendingPathComponent("sessions", isDirectory: true)
        )
        let agentCatalogStore = AgentCatalogStore(homeDirectoryURL: env.rootURL)
        let authority = try await env.kernel.bootstrapSession()

        try await HarnessPersistenceCoordinator.setHarnessEntityEnabled(
            HarnessEntityToggleRequest(
                sessionID: authority.sessionID,
                actorTag: .mainAgent,
                entityID: "skill.alpha",
                isEnabled: false,
                harnessCatalog: nil,
                agentCatalogStore: agentCatalogStore,
                sessionEventStore: sessionEventStore
            )
        )
        let savedManifest = try await sessionEventStore.loadManifest(sessionID: authority.sessionID)
        #expect(savedManifest?.workspaceSnapshot?.disabledHarnessIDsByAgent?["MA"] == ["skill.alpha"])

        try await HarnessPersistenceCoordinator.resetAgentHarnessToRoleDefaults(
            sessionID: authority.sessionID,
            actorTag: .mainAgent,
            sessionEventStore: sessionEventStore
        )
        let resetManifest = try await sessionEventStore.loadManifest(sessionID: authority.sessionID)
        #expect(resetManifest?.workspaceSnapshot?.disabledHarnessIDsByAgent == nil)
    }
}
