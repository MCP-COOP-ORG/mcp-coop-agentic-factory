// ABOUTME: EngineRuntimeTests/PipelineRuntimeCascadeStopTests.swift
// ROLE: Модульные тесты каскадной и точечной остановки агентов и персистентности слепка Pipeline в manifest.json.
// BOUNDARIES: Без сетевых запросов и без GUI; тестирует только nonisolated оркестратор и JSONLSessionEventStore.
// CONTEXT: Верифицирует инварианты остановки корневого агента и субагентов и обратной совместимости SessionWorkspaceSnapshot.

import Domain
import EngineRuntime
import EngineSandbox
import Foundation
import SystemHarness
import Testing

@Suite("Pipeline Runtime Cascade Stop & Snapshot Persistence")
struct PipelineRuntimeCascadeStopTests {
    @Test
    func `stopAgent(.defaultRoot) каскадно останавливает корневого агента и все .working субагенты`() async throws {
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

        let explorerID = AgentInstanceID(roleSlug: "explorer", ordinal: 1)
        let request = AgentDelegationSpec(
            targetAgentID: explorerID,
            roleSlug: "explorer",
            objective: "Analyze repository"
        )
        env.tracker.recordDelegationStarted(sessionID: authority.sessionID, request: request)
        #expect(env.tracker.lifecycleState(sessionID: authority.sessionID, actorTag: explorerID) == .working)

        await orchestrator.stopAgent(sessionID: authority.sessionID, actorTag: .defaultRoot)

        #expect(env.tracker.lifecycleState(sessionID: authority.sessionID, actorTag: explorerID) == .stopped)
        #expect(env.cancellationRegistry.activeAgents(in: authority.sessionID).isEmpty)
    }

    @Test
    func `stopAgent останавливает только целевой экземпляр субагента, не затрагивая другие работающие субагенты`(
    ) async throws {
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

        let explorerID = AgentInstanceID(roleSlug: "explorer", ordinal: 1)
        let reviewerID = AgentInstanceID(roleSlug: "reviewer", ordinal: 1)
        env.tracker.recordDelegationStarted(
            sessionID: authority.sessionID,
            request: AgentDelegationSpec(
                targetAgentID: explorerID,
                roleSlug: "explorer",
                objective: "Task 1"
            )
        )
        env.tracker.recordDelegationStarted(
            sessionID: authority.sessionID,
            request: AgentDelegationSpec(
                targetAgentID: reviewerID,
                roleSlug: "reviewer",
                objective: "Task 2"
            )
        )

        await orchestrator.stopAgent(sessionID: authority.sessionID, actorTag: explorerID)

        #expect(env.tracker.lifecycleState(sessionID: authority.sessionID, actorTag: explorerID) == .stopped)
        #expect(env.tracker.lifecycleState(sessionID: authority.sessionID, actorTag: reviewerID) == .working)
    }

    @Test
    func `SessionWorkspaceSnapshot сохраняет порядок субагентов, Pin, порядок фолбэков и явный пустой массив []`(
    ) async throws {
        let env = try SubagentTestEnvironment.make()
        defer { env.cleanup() }

        let authority = try await env.kernel.bootstrapSession()
        let firstModelID = UUID()
        let secondModelID = UUID()

        var manifest = try #require(try await env.kernel.catalogService.sessionStore
            .loadManifest(sessionID: authority.sessionID))
        manifest.workspaceSnapshot = SessionWorkspaceSnapshot(
            selectedAgentCode: AgentInstanceID.defaultRoot.code,
            agentListSnapshot: SessionTileListSnapshot(
                orderedTileIDs: ["implementer-1", "explorer-1", "architect-1", "browser-1"],
                pinnedTileIDs: ["implementer-1", "explorer-1"]
            ),
            moduleChainsByAgent: [
                AgentInstanceID.defaultRoot.code: [
                    AgentModelModuleKind.thinking.rawValue: [secondModelID, firstModelID],
                    AgentModelModuleKind.decision.rawValue: []
                ]
            ]
        )
        try await env.kernel.catalogService.sessionStore.saveManifest(manifest)

        let reloaded = try #require(try await env.kernel.catalogService.sessionStore
            .loadManifest(sessionID: authority.sessionID))
        let snapshot = try #require(reloaded.workspaceSnapshot)

        #expect(snapshot.agentListSnapshot?.orderedTileIDs == [
            "implementer-1",
            "explorer-1",
            "architect-1",
            "browser-1"
        ])
        #expect(snapshot.agentListSnapshot?.pinnedTileIDs == ["implementer-1", "explorer-1"])
        #expect(snapshot
            .moduleChainsByAgent?[AgentInstanceID.defaultRoot.code]?[AgentModelModuleKind.thinking.rawValue] == [
                secondModelID,
                firstModelID
            ])
        #expect(snapshot
            .moduleChainsByAgent?[AgentInstanceID.defaultRoot.code]?[AgentModelModuleKind.decision.rawValue] == [])
    }

    @Test
    func `SystemHarness промпты Coordinator содержат явную директиву делегирования browser в Loop и Graph`() {
        let provider = DefaultSystemHarnessProvider.shared
        let loopWorkflow = provider.workflowInstructions(for: .loop, module: .thinking, actorTag: .defaultRoot)
        let graphWorkflow = provider.workflowInstructions(for: .graph, module: .thinking, actorTag: .defaultRoot)
        let loopGuidelines = provider.toolUseGuidelines(for: .loop, module: .thinking)
        let graphGuidelines = provider.toolUseGuidelines(for: .graph, module: .thinking)

        #expect(loopWorkflow.contains("agent: \"browser\""))
        #expect(graphWorkflow.contains("agent: \"browser\""))
        #expect(loopGuidelines.contains("\"browser\""))
        #expect(graphGuidelines.contains("\"browser\""))
        #expect(provider.resolveRoleBlueprint(by: "browser")?.roleSlug == "browser")
    }

    @Test
    func `OpenAIToolWireCodec разделяет параллельные Gemini SSE tool_calls без index или с одинаковым index 0`() {
        var decoder = OpenAIToolWireCodec.StreamAccumulator()
        for chunk in makeParallelGeminiSSEChunks() {
            _ = decoder.consume(json: chunk)
        }

        let events = decoder.flushFinishedToolCalls()
        let calls = events.compactMap { event -> AgentToolCall? in
            if case let .toolCall(call) = event {
                return call
            }
            return nil
        }

        #expect(calls.count == 3)
        #expect(calls[0].id == "call_1")
        #expect(calls[0].toolName == "delegate_subagent")
        #expect(calls[1].id == "call_2")
        #expect(calls[1].toolName == "delegate_subagent")
        #expect(calls[2].id == "call_3")
        #expect(calls[2].toolName == "consult_decision")
    }

    private func makeParallelGeminiSSEChunks() -> [[String: Any]] {
        [
            ["choices": [["delta": ["tool_calls": [[
                "id": "call_1",
                "function": [
                    "name": "delegate_subagent",
                    "arguments": #"{"agent":"explorer","objective":"find grid"}"#
                ]
            ]]]]]],
            ["choices": [["delta": ["tool_calls": [[
                "id": "call_2",
                "function": [
                    "name": "delegate_subagent",
                    "arguments": #"{"agent":"browser","objective":"open swift.org"}"#
                ]
            ]]]]]],
            ["choices": [["delta": ["tool_calls": [[
                "index": 0,
                "id": "call_3",
                "function": [
                    "name": "consult_decision",
                    "arguments": #"{"context_summary":"ok"}"#
                ]
            ]]]]]]
        ]
    }

    @Test
    func `URLSessionLLMStreamingClient задаёт явный fail-fast таймаут 30s и поддерживает кастомный таймаут`() throws {
        let model = LLMModelDescriptor(
            title: "Gemini Flash",
            provider: "Google Gemini",
            modelIdentifier: "gemini-3.1-flash-lite"
        )
        let request = LLMChatRequest(
            model: model,
            apiKey: "test-key",
            messages: [LLMChatMessage(role: .user, content: "ping")]
        )
        let resolved = try LLMProviderEndpointResolver.resolve(provider: model.provider)

        let defaultClient = URLSessionLLMStreamingClient()
        let defaultURLRequest = try defaultClient.buildURLRequest(
            request: request,
            apiKey: "test-key",
            resolved: resolved
        )
        #expect(defaultURLRequest.timeoutInterval == URLSessionLLMStreamingClient.defaultRequestTimeoutSeconds)
        #expect(defaultURLRequest.timeoutInterval == 30)

        let customClient = URLSessionLLMStreamingClient(requestTimeoutInterval: 18)
        let customURLRequest = try customClient.buildURLRequest(
            request: request,
            apiKey: "test-key",
            resolved: resolved
        )
        #expect(customURLRequest.timeoutInterval == 18)
    }

    @Test
    func `formatSubagentFailureDiagnostic помечает провайдерские 503/timeout ошибки и не искажает обычные ошибки`(
    ) throws {
        let browserSpec = try #require(DefaultSystemHarnessProvider.shared.declaredSquadSpecs
            .first { $0.roleSlug == "browser" })
        let timeoutMsg = "LLM request failed for model \"Gemma 4\": Error Domain=NSURLErrorDomain Code=-1001"
        let annotated = SubagentOrchestrationService.formatSubagentFailureDiagnostic(
            roleSpec: browserSpec,
            errorMessage: timeoutMsg
        )
        #expect(annotated.contains("[SUBAGENT_PROVIDER_FAILURE]"))
        #expect(annotated.contains(browserSpec.displayName))

        let regularError = "File not found: Foo.swift"
        let unchanged = SubagentOrchestrationService.formatSubagentFailureDiagnostic(
            roleSpec: browserSpec,
            errorMessage: regularError
        )
        #expect(unchanged == regularError)
    }

    @Test
    func `loadUnifiedGroupConversationHistory исключает внутренние делегирующие промпты субагентов из общей ленты`(
    ) async throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("af-group-history-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let (sessionStore, catalog) = makeGroupHistoryCatalog(tempRoot: tempRoot)
        let sessionID = UUID()
        let baseDate = Date()
        let browserID = AgentInstanceID(roleSlug: "browser", ordinal: 1)
        try await sessionStore.appendEvent(AgentSessionEvent(
            sessionID: sessionID,
            actorTag: .defaultRoot,
            timestamp: baseDate,
            payload: .userPromptSubmitted(promptPreview: "User prompt", blobReference: nil)
        ))
        try await sessionStore.appendEvent(AgentSessionEvent(
            sessionID: sessionID,
            actorTag: browserID,
            timestamp: baseDate.addingTimeInterval(1),
            payload: .userPromptSubmitted(promptPreview: "Internal brief for browser-1", blobReference: nil)
        ))
        try await sessionStore.appendEvent(AgentSessionEvent(
            sessionID: sessionID,
            actorTag: browserID,
            timestamp: baseDate.addingTimeInterval(2),
            payload: .agentResponseEmitted(responsePreview: "browser-1 result", blobReference: nil)
        ))

        let groupMessages = try await catalog.loadUnifiedGroupConversationHistory(
            sessionID: sessionID,
            agents: [.defaultRoot, browserID]
        )
        #expect(groupMessages.count == 2)
        #expect(groupMessages.map(\.text) == ["User prompt", "browser-1 result"])

        let perAgentHistory = try await catalog.loadConversationHistory(
            sessionID: sessionID,
            agents: [browserID]
        )
        #expect(perAgentHistory[browserID]?.count == 2)
    }

    private func makeGroupHistoryCatalog(tempRoot: URL) -> (JSONLSessionEventStore, SessionCatalogService) {
        let sessionStore = JSONLSessionEventStore(sessionsRootURL: tempRoot.appendingPathComponent(
            "sessions",
            isDirectory: true
        ))
        let projectStore = ProjectConfigStore(projectsRootURL: tempRoot.appendingPathComponent(
            "projects",
            isDirectory: true
        ))
        let catalog = SessionCatalogService(
            projectConfigStore: projectStore,
            sessionStore: sessionStore,
            scratchProvider: ScratchWorkspaceProvider(baseSupportDirectoryURL: tempRoot.appendingPathComponent(
                "scratch",
                isDirectory: true
            )),
            snapshotService: WorkspaceSnapshotService(worktreesRootURL: tempRoot.appendingPathComponent(
                "worktrees",
                isDirectory: true
            ))
        )
        return (sessionStore, catalog)
    }
}
