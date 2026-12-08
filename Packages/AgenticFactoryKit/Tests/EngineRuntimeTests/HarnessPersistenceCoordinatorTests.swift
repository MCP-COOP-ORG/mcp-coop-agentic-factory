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
    func `saveSlotModelChain, mutateSlotModel, and resetSlotToCatalogDefault persist only in session manifest`(
    ) async throws {
        let env = try SubagentTestEnvironment.make()
        defer { env.cleanup() }

        let sessionEventStore = JSONLSessionEventStore(
            sessionsRootURL: env.rootURL.appendingPathComponent("sessions", isDirectory: true)
        )
        let modelCatalogStore = ModelCatalogStore(homeDirectoryURL: env.rootURL)
        let authority = try await env.kernel.bootstrapSession()
        let modelID = UUID()

        let updatedWorkspace = try await HarnessPersistenceCoordinator.saveSlotModelChain(
            SlotModelChainSaveRequest(
                sessionID: authority.sessionID,
                actorTag: .defaultRoot,
                slot: .thinking,
                modelIDs: [modelID],
                sessionEventStore: sessionEventStore
            )
        )
        await env.kernel.syncSessionWorkspaceSnapshot(updatedWorkspace, sessionID: authority.sessionID)
        _ = try await env.kernel.setWorkspaceTrust(true, sessionID: authority.sessionID)

        let savedManifest = try await sessionEventStore.loadManifest(sessionID: authority.sessionID)
        let savedChains = savedManifest?.workspaceSnapshot?.moduleChainsByAgent
        #expect(savedChains?[AgentInstanceID.defaultRoot.code]?[AgentModelModuleKind.thinking.rawValue] == [modelID])

        // Глобальный models.json никогда не должен получать цепочки слотов из Pipeline.
        let globalCatalog = (try? modelCatalogStore.loadCatalogConfiguration()) ?? LLMModelCatalogConfiguration()
        #expect(globalCatalog.moduleChainsByAgent.isEmpty)

        // При sessionID == nil запись игнорируется и не попадает в глобальный каталог.
        let nilResult = try await HarnessPersistenceCoordinator.saveSlotModelChain(
            SlotModelChainSaveRequest(
                sessionID: nil,
                actorTag: .defaultRoot,
                slot: .thinking,
                modelIDs: [modelID],
                sessionEventStore: sessionEventStore
            )
        )
        #expect(nilResult == nil)
        let globalAfterNil = (try? modelCatalogStore.loadCatalogConfiguration()) ?? LLMModelCatalogConfiguration()
        #expect(globalAfterNil.moduleChainsByAgent.isEmpty)

        let resetWorkspace = try await HarnessPersistenceCoordinator.resetSlotToCatalogDefault(
            sessionID: authority.sessionID,
            actorTag: .defaultRoot,
            slot: .thinking,
            sessionEventStore: sessionEventStore
        )
        await env.kernel.syncSessionWorkspaceSnapshot(resetWorkspace, sessionID: authority.sessionID)
        let resetManifest = try await sessionEventStore.loadManifest(sessionID: authority.sessionID)
        #expect(resetManifest?.workspaceSnapshot?.moduleChainsByAgent == nil)
    }

    @Test
    func `mutateSlotModel preserves explicit empty chain on last removal and deduplicates additions`() async throws {
        let env = try SubagentTestEnvironment.make()
        defer { env.cleanup() }

        let sessionEventStore = JSONLSessionEventStore(
            sessionsRootURL: env.rootURL.appendingPathComponent("sessions", isDirectory: true)
        )
        let authority = try await env.kernel.bootstrapSession()
        let modelID = UUID()

        _ = try await HarnessPersistenceCoordinator.mutateSlotModel(
            SlotModelMutationRequest(
                sessionID: authority.sessionID,
                actorTag: .defaultRoot,
                slot: .thinking,
                modelID: modelID,
                add: true,
                sessionEventStore: sessionEventStore
            )
        )
        _ = try await HarnessPersistenceCoordinator.mutateSlotModel(
            SlotModelMutationRequest(
                sessionID: authority.sessionID,
                actorTag: .defaultRoot,
                slot: .thinking,
                modelID: modelID,
                add: true,
                sessionEventStore: sessionEventStore
            )
        )
        let addedManifest = try await sessionEventStore.loadManifest(sessionID: authority.sessionID)
        let addedChain = addedManifest?.workspaceSnapshot?
            .moduleChainsByAgent?[AgentInstanceID.defaultRoot.code]?[AgentModelModuleKind.thinking.rawValue]
        #expect(addedChain == [modelID])

        // Удаление последней модели сохраняет явный пустой список [] (отключённый слот).
        _ = try await HarnessPersistenceCoordinator.mutateSlotModel(
            SlotModelMutationRequest(
                sessionID: authority.sessionID,
                actorTag: .defaultRoot,
                slot: .thinking,
                modelID: modelID,
                add: false,
                sessionEventStore: sessionEventStore
            )
        )
        let disconnectedManifest = try await sessionEventStore.loadManifest(sessionID: authority.sessionID)
        let disconnectedChain = disconnectedManifest?.workspaceSnapshot?
            .moduleChainsByAgent?[AgentInstanceID.defaultRoot.code]?[AgentModelModuleKind.thinking.rawValue]
        #expect(disconnectedChain == [])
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
                actorTag: .defaultRoot,
                entityID: "skill.alpha",
                isEnabled: false,
                harnessCatalog: nil,
                agentCatalogStore: agentCatalogStore,
                sessionEventStore: sessionEventStore
            )
        )
        let savedManifest = try await sessionEventStore.loadManifest(sessionID: authority.sessionID)
        #expect(savedManifest?.workspaceSnapshot?
            .disabledHarnessIDsByAgent?[AgentInstanceID.defaultRoot.code] == ["skill.alpha"])

        try await HarnessPersistenceCoordinator.resetAgentHarnessToRoleDefaults(
            sessionID: authority.sessionID,
            actorTag: .defaultRoot,
            sessionEventStore: sessionEventStore
        )
        let resetManifest = try await sessionEventStore.loadManifest(sessionID: authority.sessionID)
        #expect(resetManifest?.workspaceSnapshot?.disabledHarnessIDsByAgent == nil)
    }
}
