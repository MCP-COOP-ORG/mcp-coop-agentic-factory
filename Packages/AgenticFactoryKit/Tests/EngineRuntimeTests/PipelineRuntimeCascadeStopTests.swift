// ABOUTME: EngineRuntimeTests/PipelineRuntimeCascadeStopTests.swift
// ROLE: Модульные тесты каскадной и точечной остановки агентов и персистентности слепка Pipeline в manifest.json.
// BOUNDARIES: Без сетевых запросов и без GUI; тестирует только nonisolated оркестратор и JSONLSessionEventStore.
// CONTEXT: Верифицирует инварианты остановки [MA]/[SA-N] и обратной совместимости SessionWorkspaceSnapshot.

import Domain
import EngineRuntime
import EngineSandbox
import Foundation
import SystemHarness
import Testing

@Suite("Pipeline Runtime Cascade Stop & Snapshot Persistence")
struct PipelineRuntimeCascadeStopTests {
    @Test("stopAgent(.mainAgent) каскадно останавливает [MA] и все .working субагенты")
    func mainAgentStopCascadesToWorkingSubagents() async throws {
        let env = try SubagentTestEnvironment.make()
        defer { env.cleanup() }

        let authority = try await env.kernel.bootstrapSession()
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

        let request = SubagentDelegationRequest(
            targetAgent: .subAgent(index: 1),
            roleSlug: "explorer",
            objective: "Analyze repository"
        )
        env.tracker.recordDelegationStarted(sessionID: authority.sessionID, request: request)
        #expect(env.tracker.lifecycleState(sessionID: authority.sessionID, actorTag: .subAgent(index: 1)) == .working)

        await orchestrator.stopAgent(sessionID: authority.sessionID, actorTag: .mainAgent)

        #expect(env.tracker.lifecycleState(sessionID: authority.sessionID, actorTag: .subAgent(index: 1)) == .stopped)
        #expect(env.cancellationRegistry.activeAgents(in: authority.sessionID).isEmpty)
    }

    @Test("stopAgent(SA-1) останавливает только SA-1, не затрагивая другие работающие субагенты")
    func subagentStopIsIsolated() async throws {
        let env = try SubagentTestEnvironment.make()
        defer { env.cleanup() }

        let authority = try await env.kernel.bootstrapSession()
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

        env.tracker.recordDelegationStarted(
            sessionID: authority.sessionID,
            request: SubagentDelegationRequest(targetAgent: .subAgent(index: 1), roleSlug: "explorer", objective: "Task 1")
        )
        env.tracker.recordDelegationStarted(
            sessionID: authority.sessionID,
            request: SubagentDelegationRequest(targetAgent: .subAgent(index: 2), roleSlug: "reviewer", objective: "Task 2")
        )

        await orchestrator.stopAgent(sessionID: authority.sessionID, actorTag: .subAgent(index: 1))

        #expect(env.tracker.lifecycleState(sessionID: authority.sessionID, actorTag: .subAgent(index: 1)) == .stopped)
        #expect(env.tracker.lifecycleState(sessionID: authority.sessionID, actorTag: .subAgent(index: 2)) == .working)
    }

    @Test("SessionWorkspaceSnapshot сохраняет порядок субагентов, Pin, порядок фолбэков и явный пустой массив []")
    func workspaceSnapshotPersistsGridAndExplicitEmptyChains() async throws {
        let env = try SubagentTestEnvironment.make()
        defer { env.cleanup() }

        let authority = try await env.kernel.bootstrapSession()
        let firstModelID = UUID()
        let secondModelID = UUID()

        var manifest = try #require(try await env.kernel.catalogService.sessionStore.loadManifest(sessionID: authority.sessionID))
        manifest.workspaceSnapshot = SessionWorkspaceSnapshot(
            selectedAgentCode: AgentActorTag.mainAgent.code,
            agentListSnapshot: SessionTileListSnapshot(
                orderedTileIDs: ["SA-3", "SA-1", "SA-2", "SA-4"],
                pinnedTileIDs: ["SA-3", "SA-1"]
            ),
            moduleChainsByAgent: [
                AgentActorTag.mainAgent.code: [
                    AgentModelModuleKind.thinking.rawValue: [secondModelID, firstModelID],
                    AgentModelModuleKind.decision.rawValue: []
                ]
            ]
        )
        try await env.kernel.catalogService.sessionStore.saveManifest(manifest)

        let reloaded = try #require(try await env.kernel.catalogService.sessionStore.loadManifest(sessionID: authority.sessionID))
        let snapshot = try #require(reloaded.workspaceSnapshot)

        #expect(snapshot.agentListSnapshot?.orderedTileIDs == ["SA-3", "SA-1", "SA-2", "SA-4"])
        #expect(snapshot.agentListSnapshot?.pinnedTileIDs == ["SA-3", "SA-1"])
        #expect(snapshot.moduleChainsByAgent?[AgentActorTag.mainAgent.code]?[AgentModelModuleKind.thinking.rawValue] == [secondModelID, firstModelID])
        #expect(snapshot.moduleChainsByAgent?[AgentActorTag.mainAgent.code]?[AgentModelModuleKind.decision.rawValue] == [])
    }

    @Test("SystemHarness промпты [MA] содержат явную директиву делегирования [SA-4] browser в Loop и Graph")
    func systemHarnessPromptsIncludeBrowserSubagentDelegation() {
        let provider = DefaultSystemHarnessProvider.shared
        let loopWorkflow = provider.workflowInstructions(for: .loop, module: .thinking, actorTag: .mainAgent)
        let graphWorkflow = provider.workflowInstructions(for: .graph, module: .thinking, actorTag: .mainAgent)
        let loopGuidelines = provider.toolUseGuidelines(for: .loop, module: .thinking)
        let graphGuidelines = provider.toolUseGuidelines(for: .graph, module: .thinking)

        #expect(loopWorkflow.contains("agent: \"browser\""))
        #expect(graphWorkflow.contains("agent: \"browser\""))
        #expect(loopGuidelines.contains("\"browser\""))
        #expect(graphGuidelines.contains("\"browser\""))
        #expect(provider.resolveSubagent(by: "browser")?.actorTag == AgentActorTag.subAgent(index: 4))
    }
}
