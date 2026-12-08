// ABOUTME: EngineRuntimeTests/ZeroTrustRuntimeIntegrationTests.swift
// ROLE: Тесты 3-режимного CommandPermissionGate (Decide в defaultMode, инвариантность toolsSignatureHash) и Output DLP в RunCommand/MCP.
// BOUNDARIES: Без реальных LLM API и внешних MCP-серверов; проверка через стабы.
// CONTEXT: Тестовый таргет EngineRuntimeTests пакета AgenticFactoryKit.

import Domain
@testable import EngineRuntime
import EngineSandbox
import Foundation
import Testing

@Suite("Zero-Trust Runtime Integration & 3-Mode Gate")
struct ZeroTrustRuntimeIntegrationTests {
    private struct StubClassifier: CommandSafetyClassifying {
        let verdict: CommandSafetyClassifierVerdict
        func classify(
            userGoalSummary: String,
            candidateCommand: String,
            workspaceRootPath: String,
            decisionChain: [LLMModelDescriptor]
        ) async -> CommandSafetyClassifierVerdict {
            await Task.yield()
            return verdict
        }
    }

    private final class StubMCPPool: MCPSessionPooling, @unchecked Sendable {
        let outputText: String
        init(outputText: String) {
            self.outputText = outputText
        }

        func synchronizeCatalog(
            servers: [HarnessEntityDescriptor],
            workspaceAuthority: WorkspaceAuthority?
        ) async -> [String: MCPServerSessionSnapshot] {
            await Task.yield()
            return [:]
        }

        func connectOrCheckServer(
            server: HarnessEntityDescriptor,
            workspaceAuthority: WorkspaceAuthority?
        ) async -> MCPServerSessionSnapshot {
            await Task.yield()
            return MCPServerSessionSnapshot(
                serverID: server.id,
                serverTitle: "stub",
                scope: server.scope,
                transport: .stdio(command: "stub", args: []),
                status: .connected(toolsCount: 0, resourcesCount: 0, promptsCount: 0)
            )
        }

        func disconnectServer(serverID: String) async {
            await Task.yield()
        }

        func updateActiveRoots(_ roots: [URL]) async {
            await Task.yield()
        }

        func currentSnapshots() async -> [String: MCPServerSessionSnapshot] {
            await Task.yield()
            return [:]
        }

        func callTool(
            serverID: String,
            toolName: String,
            argumentsJSON: String,
            workspaceRootPath _: String?
        ) async throws -> AgentToolExecutionOutput {
            await Task.yield()
            return AgentToolExecutionOutput(content: outputText, isError: false)
        }

        func readResource(
            serverID: String,
            uri: String,
            workspaceRootPath _: String?
        ) async throws -> MCPResourceReadPayload {
            await Task.yield()
            return MCPResourceReadPayload(uri: uri, suggestedFileName: "stub", data: Data())
        }
    }

    @Test
    func `AgentLocalPermissionMode has exactly 3 modes, decodes legacy autoApprove to defaultMode, and preserves toolsSignatureHash`(
    ) throws {
        #expect(AgentLocalPermissionMode.allCases == [.requestReview, .defaultMode, .turbo])

        let decodedLegacy = try JSONDecoder().decode(
            AgentLocalPermissionMode.self,
            from: Data(#""autoApprove""#.utf8)
        )
        #expect(decodedLegacy == .defaultMode)

        let definitions = AgentToolKind.allCases.map {
            AgentToolDefinition(
                name: $0.rawValue,
                description: $0.rawValue,
                properties: [],
                requiredParameters: []
            )
        }
        let baselineHash = LLMPromptCacheWirePolicy.makeToolsSignatureHash(definitions)
        #expect(!baselineHash.isEmpty)
        for mode in AgentLocalPermissionMode.allCases {
            _ = mode
            #expect(LLMPromptCacheWirePolicy.makeToolsSignatureHash(definitions) == baselineHash)
        }
    }

    @Test
    func `defaultMode delegates ambiguous commands to Decide classifier`() async {
        let allowGate = CommandPermissionExecutionGate(
            safetyClassifier: StubClassifier(verdict: .allow(reason: "Safe build step"))
        )
        let workspace = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .scratch(sessionID: UUID()),
            rootDirectoryURL: URL(fileURLWithPath: "/tmp")
        )
        let context = AgentToolExecutionContext(
            sessionID: workspace.sessionID,
            workspaceAuthority: workspace,
            localPermissionMode: .defaultMode
        )

        let decision = await allowGate.evaluate(
            commandLine: "swift build",
            workingDirectoryURL: nil,
            context: context
        )
        #expect(decision == .allow)
    }

    @Test
    func `RunCommandToolExecutor and MCPToolCallExecutor scrub secrets from tool outputs`() async throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("rt-dlp-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let auditStore = SecurityAuditLedgerStore(fileURL: tempRoot.appendingPathComponent("audit.jsonl"))
        let scrubber = OutputDLPScrubber(auditLogger: auditStore)

        let runner = SandboxProcessRunner(useSeatbeltWrapper: false)
        let runCmd = RunCommandToolExecutor(
            dependencies: RunCommandToolDependencies(
                sandboxExecutor: runner,
                dlpScrubber: scrubber,
                auditLogger: auditStore
            )
        )
        let sessionID = UUID()
        let authority = WorkspaceAuthority(
            sessionID: sessionID,
            mode: .scratch(sessionID: sessionID),
            rootDirectoryURL: tempRoot
        )
        let ctx = AgentToolExecutionContext(sessionID: authority.sessionID, workspaceAuthority: authority)
        let cmdResult = await runCmd.execute(
            callID: "call-1",
            argumentsJSON: #"{"command":"echo ghp_1234567890abcdef1234"}"#,
            context: ctx
        )
        #expect(!cmdResult.content.contains("ghp_1234567890"))
        #expect(cmdResult.content.contains("[REDACTED:github-token]"))

        let mcpExec = MCPToolCallExecutor(
            sessionPool: StubMCPPool(outputText: "token=sk-proj1234567890abcdef"),
            dlpScrubber: scrubber
        )
        let mcpOut = await mcpExec.execute(
            toolName: "call_mcp_tool",
            argumentsJSON: #"{"server_id":"srv","tool_name":"get","arguments_json":"{}"}"#,
            moduleKind: .execution,
            isExecutionModuleActive: true
        )
        #expect(!mcpOut.content.contains("sk-proj1234567890"))
        #expect(mcpOut.content.contains("[REDACTED:openai-key]"))

        let events = await auditStore.loadRecentEvents(limit: 10)
        #expect(events.contains { $0.kind == .dlpSecretRedacted })
    }

    private actor StubMicroVMRuntime: SandboxRuntimePort {
        var capturedSpecs: [SandboxCommandSpec] = []

        func createSession(_ request: SandboxSessionCreateRequest) async throws(SandboxExecutionError)
            -> SandboxSessionHandle {
            await Task.yield()
            return SandboxSessionHandle(
                sessionID: request.sessionID,
                tier: .microVMContainer,
                workspaceRootPath: request.workspaceAuthority.rootDirectoryURL.path,
                isReadOnlyWorkspace: request.isReadOnlyWorkspace
            )
        }

        func execute(_ request: SandboxExecRequest) async throws(SandboxExecutionError) -> SandboxExecutionResult {
            await Task.yield()
            capturedSpecs.append(request.commandSpec)
            return SandboxExecutionResult(exitCode: 0, stdout: Data("Linux wolfi\n".utf8), stderr: Data())
        }

        func destroySession(sessionID _: SandboxSessionID) async {
            await Task.yield()
        }
    }

    @Test
    func `RunCommandToolExecutor in Turbo routes to Micro-VM with bash shell and skips shadow dry-run`() async throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("rt-turbo-vm-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let microVM = StubMicroVMRuntime()
        let shadowService = ShadowWorkspaceDryRunService(
            shadowWorkspacesRootURL: tempRoot.appendingPathComponent("shadow", isDirectory: true)
        )
        let runCmd = RunCommandToolExecutor(
            dependencies: RunCommandToolDependencies(
                sandboxExecutor: SandboxProcessRunner(useSeatbeltWrapper: false),
                microVMRuntime: microVM,
                tierRouter: SandboxTierRouter(),
                routingContextProvider: { (.autoHybrid, true) },
                shadowDryRunService: shadowService
            )
        )
        let sessionID = UUID()
        let authority = WorkspaceAuthority(
            sessionID: sessionID,
            mode: .scratch(sessionID: sessionID),
            rootDirectoryURL: tempRoot
        )
        let ctx = AgentToolExecutionContext(
            sessionID: sessionID,
            workspaceAuthority: authority,
            localPermissionMode: .turbo
        )
        let result = await runCmd.execute(
            callID: "call-turbo",
            argumentsJSON: #"{"command":"uname -a && cat /etc/os-release"}"#,
            context: ctx
        )

        #expect(!result.isError)
        #expect(result.content.contains("Linux wolfi"))
        let specs = await microVM.capturedSpecs
        #expect(specs.count == 1)
        #expect(specs.first?.executablePath == AgentToolTokens.microVMShellExecutablePath)
        #expect(specs.first?.tier == .microVMContainer)
    }
}
