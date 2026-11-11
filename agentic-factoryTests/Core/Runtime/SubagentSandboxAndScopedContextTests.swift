//
//  SubagentSandboxAndScopedContextTests.swift
//  agentic-factoryTests
//  Core/Runtime
//  Модульные и интеграционные SDD-тесты изоляции саб-агентов: Seatbelt Read-Only Workspace Gate и общий родительский откат Undo (AC-8), фильтрация MCP по mcpAccessPolicy (AC-9) и ограничение области видимости QueryContextToolExecutor (AC-10) (Swift 6 Strict Concurrency / Zero Magic)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

/// Фабрика изолированного окружения `WorkspaceRuntimeCoordinator` + `AgentKernel` для SDD-тестов оркестрации саб-агентов.
enum SubagentRuntimeTestHarness {
    static let tempPrefix = "mcpcoop-subagent-runtime-"
    static let apiKey = "sk-ant-subagent-test-key"
    static let thkModel = LLMModelDescriptor(
        title: "Claude 4.6 Opus [THK]",
        provider: "Anthropic",
        modelIdentifier: "claude-opus-4-6",
        recommendedTag: .thinking,
        isDefault: true
    )

    @MainActor
    static func withIsolatedCoordinator(
        engineeringMode: AgentEngineeringMode = .loop,
        body: (WorkspaceRuntimeCoordinator, AgentKernel, MockSubagentRoutingStreamingClient, URL) async throws -> Void
    ) async throws {
        let rootTempURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: tempPrefix)
        defer { try? FileManager.default.removeItem(at: rootTempURL) }

        let scratchURL = rootTempURL.appendingPathComponent("scratch", isDirectory: true)
        let sessionsURL = rootTempURL.appendingPathComponent("sessions", isDirectory: true)
        let projectsURL = rootTempURL.appendingPathComponent("projects", isDirectory: true)
        let telemetryURL = rootTempURL.appendingPathComponent("telemetry", isDirectory: true)
        let homeURL = rootTempURL.appendingPathComponent("home", isDirectory: true)

        try await AppProfileStore.withIsolatedTestStore { _, profileStore in
            profileStore.engineeringMode = engineeringMode
            profileStore.apiRateLimitMode = .unlimited

            let sessionStore = JSONLSessionEventStore(sessionsRootURL: sessionsURL)
            let kernel = AgentKernel(
                scratchProvider: ScratchWorkspaceProvider(baseSupportDirectoryURL: scratchURL),
                sessionStore: sessionStore,
                projectConfigStore: ProjectConfigStore(projectsRootURL: projectsURL),
                artifactStore: SessionArtifactStore(sessionsRootURL: sessionsURL),
                telemetryStore: JSONLTelemetryStore(sessionsRootURL: sessionsURL, telemetryRootURL: telemetryURL)
            )
            let mockLLM = MockSubagentRoutingStreamingClient()
            let coordinator = WorkspaceRuntimeCoordinator(
                kernel: kernel,
                profileStore: profileStore,
                modelCatalogStore: ModelCatalogStore(homeDirectoryURL: homeURL),
                agentCatalogStore: AgentCatalogStore(homeDirectoryURL: homeURL),
                keychainStore: InMemoryKeychainStore(),
                llmClient: mockLLM,
                homeDirectoryURL: homeURL,
                defaultSceneStateFileURL: homeURL.appendingPathComponent(SandboxTokens.defaultSceneStateConfigFileName)
            )
            coordinator.saveModel(thkModel, apiKey: apiKey)
            try await body(coordinator, kernel, mockLLM, rootTempURL)
        }
    }

    static func makeDelegateArgs(
        agent: String,
        objective: String,
        targetNodes: [String] = [],
        allowedPaths: [String] = [],
        resetContext: Bool = false
    ) throws -> String {
        var dict: [String: Any] = [
            AgentToolTokens.agentParam: agent,
            AgentToolTokens.objectiveParam: objective,
            AgentToolTokens.resetContextParam: resetContext
        ]
        if !targetNodes.isEmpty { dict[AgentToolTokens.targetContextNodesParam] = targetNodes.joined(separator: ", ") }
        if !allowedPaths.isEmpty { dict[AgentToolTokens.allowedPathsParam] = allowedPaths.joined(separator: ", ") }
        let data = try JSONSerialization.data(withJSONObject: dict, options: [.sortedKeys])
        return String(decoding: data, as: UTF8.self)
    }
}

@Suite("Subagent Seatbelt Gate, Shared Undo, MCP Policy & Scoped Context Tests (AC-8, AC-9, AC-10)", .serialized)
struct SubagentSandboxAndScopedContextTests {
    private enum Tokens {
        static let impSlug = "implementer"
        static let revSlug = "reviewer"
        static let impCallID = "call_delegate_imp_1"
        static let revCallID = "call_delegate_rev_1"
        static let writeModifyCallID = "call_sub_write_mod_1"
        static let writeCreateCallID = "call_sub_write_new_2"
        static let revWriteCallID = "call_rev_forbidden_write"
        static let ctxCallID = "call_ctx_scope"

        static let engineRelPath = "Sources/Engine.swift"
        static let engineInitialContent = "struct Engine {\n    let version = 1\n}\n"
        static let engineUpdatedContent = "struct Engine {\n    let version = 2\n}\n"
        static let generatedRelPath = "Sources/GeneratedHelper.swift"
        static let generatedContent = "enum GeneratedHelper {}\n"
        static let forbiddenReviewerPath = "Sources/ReviewerTamper.swift"

        static let seatbeltWorkspacePath = "/Users/developer/Projects/ReadOnlyReviewRepo"
        static let seatbeltTempPath = "/tmp/mcp-coop-reviewer-temp"
        static let seatbeltAllowWritePrefix = "(allow file-write*"

        static let rootNodeID = "graph:index"
        static let alphaNodeID = "module:alpha"
        static let betaNodeID = "contract:beta"
        static let gammaNodeID = "module:gamma"
        static let deltaNodeID = "decision:delta"
        static let scopedRootAttr = "root=\"scoped\""
        static let clampedDepthAttr = "depth=\"1\""
        static let outOfScopeFragment = "outside this subagent's scoped .context/ boundary"

        static let mcpServerID = "github"
        static let mcpServerTitle = "GitHub"
        static let mcpReadTool = "get_issue"
        static let mcpMutatingTool = "delete_repo"
        static let mainFinalSummary = "Completed delegation check."
    }

    // MARK: - 1. AC-8: Seatbelt Read-Only Workspace Gate, запрет записи Reviewer и общий Undo для Implementer

    @Test("AC-8: Seatbelt denies workspace writes while permitting sessionTempDirectoryURL for read-only roles, Reviewer blocks write_file, and parent Undo reverts Implementer edits")
    @MainActor
    func seatbeltReadOnlyWorkspaceGateAndSharedParentUndoRollback() async throws {
        let workspaceURL = URL(fileURLWithPath: Tokens.seatbeltWorkspacePath, isDirectory: true)
        let tempURL = URL(fileURLWithPath: Tokens.seatbeltTempPath, isDirectory: true)
        let writableAuthority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: workspaceURL.path),
            rootDirectoryURL: workspaceURL,
            capabilities: WorkspaceCapability.defaultProjectCapabilities
        )
        let readOnlyAuthority = WorkspaceAuthority(
            sessionID: writableAuthority.sessionID,
            mode: writableAuthority.mode,
            rootDirectoryURL: workspaceURL,
            capabilities: WorkspaceCapability.defaultProjectCapabilities.subtracting(.writeWorkspace)
        )

        let builder = SeatbeltProfileBuilder()
        let readOnlyProfile = builder.buildProfile(
            for: readOnlyAuthority,
            sessionTempDirectoryURL: tempURL,
            policy: .standardCommand
        )
        let writableProfile = builder.buildProfile(
            for: writableAuthority,
            sessionTempDirectoryURL: tempURL,
            policy: .standardCommand
        )

        let readOnlyWriteLines = readOnlyProfile.components(separatedBy: .newlines).filter {
            $0.hasPrefix(Tokens.seatbeltAllowWritePrefix)
        }
        #expect(readOnlyWriteLines.count == 1)
        #expect(readOnlyWriteLines[0].contains(Tokens.seatbeltTempPath))
        #expect(!readOnlyWriteLines[0].contains(Tokens.seatbeltWorkspacePath))

        let writableWriteLines = writableProfile.components(separatedBy: .newlines).filter {
            $0.hasPrefix(Tokens.seatbeltAllowWritePrefix)
        }
        #expect(writableWriteLines.count == 1)
        #expect(writableWriteLines[0].contains(Tokens.seatbeltWorkspacePath))
        #expect(writableWriteLines[0].contains(Tokens.seatbeltTempPath))

        // Интеграционная проверка: Reviewer не может писать в проект, а правки Implementer откатываются родительским Undo
        try await SubagentRuntimeTestHarness.withIsolatedCoordinator(engineeringMode: .loop) { coordinator, kernel, mockLLM, rootTempURL in
            let projectDir = rootTempURL.appendingPathComponent("project-repo", isDirectory: true)
            try FileManager.default.createDirectory(at: projectDir, withIntermediateDirectories: true)
            let engineURL = projectDir.appendingPathComponent(Tokens.engineRelPath)
            let generatedURL = projectDir.appendingPathComponent(Tokens.generatedRelPath)
            let tamperURL = projectDir.appendingPathComponent(Tokens.forbiddenReviewerPath)
            try FileManager.default.createDirectory(at: engineURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(Tokens.engineInitialContent.utf8).write(to: engineURL)

            let projectConfig = try await coordinator.registerProjectFolder(at: projectDir)
            let authority = try await coordinator.startNewProjectSession(for: projectConfig)

            // 1A. Reviewer пытается вызвать write_file -> блокировка из-за снятого .writeWorkspace
            let revArgs = try SubagentRuntimeTestHarness.makeDelegateArgs(
                agent: Tokens.revSlug,
                objective: "\(MockSubagentRoutingStreamingClient.reviewerMarker) Attempt forbidden write"
            )
            let revTamperJSON = try JSONSerialization.data(withJSONObject: ["path": Tokens.forbiddenReviewerPath, "content": "tamper"])
            mockLLM.enqueue(.main) { _ in
                [.toolCall(AgentToolCall(id: Tokens.revCallID, toolName: AgentToolTokens.delegateSubagentToolName, argumentsJSON: revArgs))]
            }
            mockLLM.enqueue(.reviewer) { _ in
                [.toolCall(AgentToolCall(id: Tokens.revWriteCallID, toolName: AgentToolKind.writeFile.rawValue, argumentsJSON: String(decoding: revTamperJSON, as: UTF8.self)))]
            }
            mockLLM.enqueue(.reviewer) { _ in [.textDelta("Write blocked as expected.")] }
            mockLLM.enqueue(.main) { _ in [.textDelta(Tokens.mainFinalSummary)] }

            _ = try await coordinator.submitPrompt("Verify Reviewer read-only enforcement")
            #expect(!FileManager.default.fileExists(atPath: tamperURL.path))
            let reviewerSecondReq = try #require(mockLLM.recordedRequests(for: .reviewer).last)
            let blockedWriteMsg = try #require(reviewerSecondReq.messages.first { $0.toolCallID == Tokens.revWriteCallID })
            #expect(blockedWriteMsg.isToolError)

            // 1B. Implementer модифицирует Engine.swift и создаёт GeneratedHelper.swift -> родительский Undo откатывает оба файла
            var recordedParentPromptID: UUID?
            coordinator.onUserPromptRecorded = { actor, eventID in
                if actor == .mainAgent { recordedParentPromptID = eventID }
            }

            let impArgs = try SubagentRuntimeTestHarness.makeDelegateArgs(
                agent: Tokens.impSlug,
                objective: "\(MockSubagentRoutingStreamingClient.implementerMarker) Upgrade Engine to v2"
            )
            let modWriteJSON = try JSONSerialization.data(withJSONObject: ["path": Tokens.engineRelPath, "content": Tokens.engineUpdatedContent])
            let newWriteJSON = try JSONSerialization.data(withJSONObject: ["path": Tokens.generatedRelPath, "content": Tokens.generatedContent])

            mockLLM.enqueue(.main) { _ in
                [.toolCall(AgentToolCall(id: Tokens.impCallID, toolName: AgentToolTokens.delegateSubagentToolName, argumentsJSON: impArgs))]
            }
            mockLLM.enqueue(.implementer) { _ in
                [
                    .toolCall(AgentToolCall(id: Tokens.writeModifyCallID, toolName: AgentToolKind.writeFile.rawValue, argumentsJSON: String(decoding: modWriteJSON, as: UTF8.self))),
                    .toolCall(AgentToolCall(id: Tokens.writeCreateCallID, toolName: AgentToolKind.writeFile.rawValue, argumentsJSON: String(decoding: newWriteJSON, as: UTF8.self)))
                ]
            }
            mockLLM.enqueue(.implementer) { _ in [.textDelta("Updated Engine and added GeneratedHelper.")] }
            mockLLM.enqueue(.main) { _ in [.textDelta(Tokens.mainFinalSummary)] }

            _ = try await coordinator.submitPrompt("Delegate Engine v2 upgrade")
            let parentPromptID = try #require(recordedParentPromptID)

            #expect(try String(contentsOf: engineURL, encoding: .utf8) == Tokens.engineUpdatedContent)
            #expect(FileManager.default.fileExists(atPath: generatedURL.path))

            await coordinator.rollbackConversationToUserPrompt(
                messageID: parentPromptID,
                actorTag: .mainAgent,
                revertFileChanges: true
            )

            #expect(try String(contentsOf: engineURL, encoding: .utf8) == Tokens.engineInitialContent)
            #expect(!FileManager.default.fileExists(atPath: generatedURL.path))
            let implementerEvents = try await kernel.catalogService.sessionStore.loadEvents(
                sessionID: authority.sessionID,
                actorTag: .subAgent(index: 2)
            )
            #expect(implementerEvents.isEmpty)
            #expect(coordinator.subagentLifecycleStates[.subAgent(index: 2)] == .sleeping)
        }
    }

    // MARK: - 2. AC-9: Ролевая фильтрация MCP-инструментов (none / readOnly / inherited)

    @Test("AC-9: MCPToolCallExecutor.filterSnapshots enforces none for Implementer, readOnlyHint == true for Explorer/Reviewer, and inherited for Orchestrator")
    func mcpAccessPolicyFiltersNoneAndReadOnlyTools() {
        let snapshot = MCPServerSessionSnapshot(
            serverID: Tokens.mcpServerID,
            serverTitle: Tokens.mcpServerTitle,
            scope: .local,
            transport: .stdio(command: "echo", args: []),
            status: .connected(toolsCount: 2, resourcesCount: 0, promptsCount: 0),
            discoveredTools: [
                MCPDiscoveredToolDescriptor(
                    serverID: Tokens.mcpServerID,
                    serverTitle: Tokens.mcpServerTitle,
                    toolName: Tokens.mcpReadTool,
                    description: "Read issue",
                    annotations: MCPToolAnnotationHints(readOnlyHint: true, destructiveHint: false)
                ),
                MCPDiscoveredToolDescriptor(
                    serverID: Tokens.mcpServerID,
                    serverTitle: Tokens.mcpServerTitle,
                    toolName: Tokens.mcpMutatingTool,
                    description: "Delete repository",
                    annotations: MCPToolAnnotationHints(readOnlyHint: false, destructiveHint: true)
                )
            ]
        )

        let noneFiltered = MCPToolCallExecutor.filterSnapshots([snapshot], policy: .none)
        #expect(noneFiltered.isEmpty)

        let readOnlyFiltered = MCPToolCallExecutor.filterSnapshots([snapshot], policy: .readOnly)
        #expect(readOnlyFiltered.count == 1)
        #expect(readOnlyFiltered[0].discoveredTools.map(\.toolName) == [Tokens.mcpReadTool])

        let inheritedFiltered = MCPToolCallExecutor.filterSnapshots([snapshot], policy: .inherited)
        #expect(inheritedFiltered.count == 1)
        #expect(inheritedFiltered[0].discoveredTools.count == 2)
    }

    // MARK: - 3. AC-10: Ограничение области видимости графа .context/ в QueryContextToolExecutor

    @Test("AC-10: Scoped QueryContextToolExecutor returns scoped summary on root call, clamps maxScopedContextDepth, and blocks distant out-of-scope nodes")
    func scopedQueryContextEnforcesSeedBoundaryAndMaxDepth() async throws {
        let makeNode: (String, String, ContextEntityKind, [String]) -> ContextGraphNodeDescriptor = { id, stem, kind, targets in
            ContextGraphNodeDescriptor(
                id: id, fileStem: stem, kind: kind, layer: .core, title: stem, summaryText: stem, markdownBody: "# \(stem)",
                updatedAt: "2026-11-11", tags: [], sourceFiles: [], missingSourceFiles: [],
                relations: targets.map { ContextRelationEdge(kind: .dependsOn, rawTarget: $0, resolvedNodeID: $0, isBroken: false) },
                astSymbols: [], validationIssues: [], canonicalFilePath: "/tmp/\(stem).md", relativeDisplayPath: ".context/\(stem).md"
            )
        }
        let rootNode = makeNode(Tokens.rootNodeID, "index", .index, [])
        let alpha = makeNode(Tokens.alphaNodeID, "mod-alpha", .module, [Tokens.betaNodeID])
        let beta = makeNode(Tokens.betaNodeID, "con-beta", .contract, [Tokens.gammaNodeID])
        let gamma = makeNode(Tokens.gammaNodeID, "mod-gamma", .module, [Tokens.deltaNodeID])
        let delta = makeNode(Tokens.deltaNodeID, "dec-delta", .decision, [])
        let snapshot = ContextGraphSnapshot(
            rootIndexNode: rootNode,
            nodesByID: [alpha.id: alpha, beta.id: beta, gamma.id: gamma, delta.id: delta],
            orderedNodes: [alpha, beta, gamma, delta],
            untrackedSwiftRelativePaths: [],
            unindexedNodeIDs: [],
            techStack: [TechStackItemDescriptor(id: "swift6", name: "Swift 6", category: .language, evidenceSummary: "Package")]
        )

        let workspaceRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: SubagentRuntimeTestHarness.tempPrefix)
        defer { try? FileManager.default.removeItem(at: workspaceRoot) }
        let baseContext = SandboxTestSupport.makeProjectToolContext(rootURL: workspaceRoot)
        let scopedContext = AgentToolExecutionContext(
            sessionID: baseContext.sessionID,
            actorTag: .subAgent(index: 1),
            workspaceAuthority: baseContext.workspaceAuthority,
            contextGraphSnapshot: snapshot,
            contextGraphMode: .enabled,
            activeModuleKind: .execution,
            isExecutionModuleActive: true,
            scopedContextNodeIDs: [Tokens.alphaNodeID],
            maxScopedContextDepth: 1
        )
        let executor = QueryContextToolExecutor()

        let rootResult = await executor.execute(callID: Tokens.ctxCallID, argumentsJSON: "{}", context: scopedContext)
        #expect(!rootResult.isError)
        #expect(rootResult.content.contains(Tokens.scopedRootAttr))
        #expect(rootResult.content.contains(Tokens.alphaNodeID))
        #expect(!rootResult.content.contains(Tokens.gammaNodeID))
        #expect(!rootResult.content.contains(Tokens.deltaNodeID))
        #expect(!rootResult.content.contains(TechStackTokens.xmlTechStackOpenTag))

        let seedResult = await executor.execute(
            callID: Tokens.ctxCallID,
            argumentsJSON: #"{"node_id":"\#(Tokens.alphaNodeID)","depth":2}"#,
            context: scopedContext
        )
        #expect(!seedResult.isError)
        #expect(seedResult.content.contains(Tokens.clampedDepthAttr))
        #expect(seedResult.content.contains(Tokens.betaNodeID))
        #expect(!seedResult.content.contains(Tokens.gammaNodeID))

        let hop1Result = await executor.execute(
            callID: Tokens.ctxCallID,
            argumentsJSON: #"{"node_id":"\#(Tokens.betaNodeID)","depth":1}"#,
            context: scopedContext
        )
        #expect(!hop1Result.isError)

        let distantBlocked = await executor.execute(
            callID: Tokens.ctxCallID,
            argumentsJSON: #"{"node_id":"\#(Tokens.deltaNodeID)"}"#,
            context: scopedContext
        )
        #expect(distantBlocked.isError)
        #expect(distantBlocked.content.contains(Tokens.outOfScopeFragment))
        #expect(distantBlocked.content.contains(Tokens.alphaNodeID))
    }
}
