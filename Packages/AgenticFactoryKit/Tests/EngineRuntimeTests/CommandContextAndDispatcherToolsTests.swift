// ABOUTME: EngineRuntimeTests/CommandContextAndDispatcherToolsTests.swift
// ROLE: Модульные тесты run_command, query_context, delegate_subagent и базовой инфраструктуры инструментов.
// BOUNDARIES: Без реальных WKWebView, внешних процессов или UI-диалогов; все системные контуры замокированы.
// CONTEXT: Тестовый сьют EngineRuntimeTests пакета AgenticFactoryKit.

import CommonFoundation
import Domain
@testable import EngineRuntime
import EngineSandbox
import Foundation
import Testing

private enum CommandToolTestMetrics {
    static let sandboxDurationMilliseconds = 12
}

private struct MockSandboxExecutor: SandboxExecuting {
    let exitCode: Int32
    let stdoutText: String
    let stderrText: String
    let counter: AtomicCounter

    func execute(
        command: SandboxCommandSpec,
        authority: WorkspaceAuthority
        // swiftlint:disable:next async_without_await
    ) async throws(SandboxExecutionError) -> SandboxExecutionResult {
        _ = counter.increment()
        return SandboxExecutionResult(
            exitCode: exitCode,
            stdout: Data(stdoutText.utf8),
            stderr: Data(stderrText.utf8),
            durationMilliseconds: CommandToolTestMetrics.sandboxDurationMilliseconds,
            wasTimedOut: false
        )
    }

    func execute(
        command: SandboxCommandSpec,
        authority: WorkspaceAuthority,
        egressProxyEndpoint: SandboxEgressProxyEndpoint?
    ) async throws(SandboxExecutionError) -> SandboxExecutionResult {
        try await execute(command: command, authority: authority)
    }
}

private struct MockSubagentOrchestrator: SubagentOrchestrating {
    // swiftlint:disable:next async_without_await
    func executeDelegation(_ command: SubagentDelegationCommand) async -> AgentToolResult {
        let nodes = command.targetContextNodeIDs.joined(separator: "+")
        let paths = command.allowedRelativePaths.joined(separator: "+")
        let summary = "delegated:\(command.rawAgentIdentifier)|nodes=\(nodes)|paths=\(paths)|reset=\(command.resetContext)"
        return AgentToolResult(
            toolCallID: command.callID,
            toolName: AgentToolTokens.delegateSubagentToolName,
            content: summary
        )
    }
}

struct MockHookDispatcher: AgentHookDispatching {
    let blockPreToolReason: String?
    let recordedEvents: MutexBox<[AgentHookEventKind]>

    func dispatch(
        payload: AgentHookPayload,
        authority: WorkspaceAuthority,
        customHooks: [AgentHookDescriptor]
        // swiftlint:disable:next async_without_await
    ) async throws(SandboxExecutionError) -> [AgentHookDecision] {
        recordedEvents.mutate { $0.append(payload.eventKind) }
        if payload.eventKind == .preToolUse, let blockPreToolReason {
            return [.block(hookID: "guard-hook", eventKind: .preToolUse, reason: blockPreToolReason)]
        }
        return [
            .allow(
                hookID: "audit-hook",
                eventKind: payload.eventKind,
                emittedLogs: [AgentRuntimeLogRecord(
                    level: .info,
                    actorTag: payload.actorTag,
                    message: "hook:\(payload.eventKind.rawValue)"
                )]
            )
        ]
    }
}

@Suite("Command, Context, Subagent, Browser & Dispatcher Tools")
struct CommandContextAndDispatcherToolsTests {
    func makeContext(
        rootURL: URL,
        actorTag: AgentInstanceID = .defaultRoot,
        graph: ContextGraphSnapshot = .empty,
        graphMode: AgentContextGraphMode = .enabled
    ) -> AgentToolExecutionContext {
        let sessionID = UUID()
        let authority = WorkspaceAuthority(
            sessionID: sessionID,
            mode: .projectFolder(bookmarkData: nil, displayPath: rootURL.path),
            rootDirectoryURL: rootURL
        )
        return AgentToolExecutionContext(
            sessionID: sessionID,
            actorTag: actorTag,
            workspaceAuthority: authority,
            contextGraphSnapshot: graph,
            contextGraphMode: graphMode
        )
    }

    @Test
    func `RunCommandToolExecutor enforces CommandPermissionExecutionGate sticky read-only block`() async throws {
        let tempRoot = FileManager.default.temporaryDirectory.appendingPathComponent("af-cmd-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let launchCounter = AtomicCounter(0)
        let sandbox = MockSandboxExecutor(exitCode: 0, stdoutText: "clean tree", stderrText: "", counter: launchCounter)
        let gate = CommandPermissionExecutionGate(
            stickyReadOnlyChecker: { _ in true },
            escalationHandler: { _ in .deny }
        )
        let executor = RunCommandToolExecutor(
            dependencies: RunCommandToolDependencies(sandboxExecutor: sandbox, permissionGate: gate)
        )
        let stickyContext = makeContext(rootURL: tempRoot).withLocalPermissions(
            mode: .turbo,
            blocksMutatingTools: true,
            userGoalSummary: "Inspect repository status"
        )

        let blockedMutating = await executor.execute(
            callID: "cmd-1",
            argumentsJSON: #"{"command":"rm -rf build"}"#,
            context: stickyContext
        )
        #expect(blockedMutating.isError)
        #expect(launchCounter.value == 0)

        let openGate = CommandPermissionExecutionGate(permissionModeProvider: { .turbo })
        let allowedExecutor = RunCommandToolExecutor(
            dependencies: RunCommandToolDependencies(sandboxExecutor: sandbox, permissionGate: openGate)
        )
        let normalContext = makeContext(rootURL: tempRoot)
        let succeeded = await allowedExecutor.execute(
            callID: "cmd-2",
            argumentsJSON: #"{"command":"echo ok"}"#,
            context: normalContext
        )
        #expect(!succeeded.isError)
        #expect(launchCounter.value == 1)
        #expect(succeeded.content.contains("exit_code: 0"))
        #expect(succeeded.content.contains("clean tree"))
    }

    @Test
    func `QueryContextToolExecutor formats v3.0 AST slice and enforces Parent-Hub Guard & subagent boundaries`() async {
        let tempRoot = FileManager.default.temporaryDirectory
        let snapshot = makeQueryContextGraphSnapshot()
        let executor = QueryContextToolExecutor()
        let baseContext = makeContext(rootURL: tempRoot, graph: snapshot)

        let indexRes = await executor.execute(callID: "q-idx", argumentsJSON: "{}", context: baseContext)
        #expect(!indexRes.isError)
        #expect(indexRes.content.contains("Swift 6"))
        #expect(indexRes.content.contains("module:runtime"))

        let sliceRes = await executor.execute(
            callID: "q-node",
            argumentsJSON: #"{"node_id":"mod-core-runtime","depth":2,"include_ast":true}"#,
            context: baseContext
        )
        #expect(!sliceRes.isError)
        #expect(sliceRes.content.contains("AgentToolDispatcher"))
        #expect(sliceRes.content.contains("<module_boundary unit=\"EngineRuntime\""))
        #expect(sliceRes.content.contains("<target_test_files>"))
        #expect(sliceRes.content.contains("neighbor_node id=\"module:domain\""))
        #expect(!sliceRes.content.contains("sys:engine"))
        #expect(!sliceRes.content.contains("module:sibling"))

        let scopedContext = baseContext.withSubagentContextScope(nodeIDs: ["mod-core-runtime"], maxDepth: 2)
        let outOfScope = await executor.execute(
            callID: "q-blocked",
            argumentsJSON: #"{"node_id":"con-isolated"}"#,
            context: scopedContext
        )
        #expect(outOfScope.isError)

        let siblingBlockedByParentHubGuard = await executor.execute(
            callID: "q-sibling-blocked",
            argumentsJSON: #"{"node_id":"mod-sibling"}"#,
            context: scopedContext
        )
        #expect(siblingBlockedByParentHubGuard.isError)
    }

    private func makeQueryContextGraphSnapshot() -> ContextGraphSnapshot {
        let systemHub = makeQueryTestNode(QueryTestNodeSpec(
            id: "sys:engine", stem: "sys-engine", kind: .system, layer: .infrastructure,
            title: "Engine System", depth: 1,
            relations: [
                ContextRelationEdge(
                    kind: .contains, rawTarget: "[[mod-core-runtime]]",
                    resolvedNodeID: "module:runtime", isBroken: false, hasWikilinkBrackets: true
                ),
                ContextRelationEdge(
                    kind: .contains, rawTarget: "[[mod-sibling]]",
                    resolvedNodeID: "module:sibling", isBroken: false, hasWikilinkBrackets: true
                )
            ]
        ))
        let runtimeNode = makeQueryRuntimeTestNode()
        let siblingNode = makeQueryTestNode(QueryTestNodeSpec(
            id: "module:sibling", stem: "mod-sibling", kind: .module, layer: .infrastructure,
            title: "Unrelated Sibling", depth: 2, parentID: "sys:engine"
        ))
        let domainNode = makeQueryTestNode(QueryTestNodeSpec(
            id: "module:domain", stem: "mod-domain", kind: .module, layer: .domain,
            title: "Domain Layer", depth: 2
        ))
        let secretNode = makeQueryTestNode(QueryTestNodeSpec(
            id: "contract:isolated", stem: "con-isolated", kind: .contract, layer: .features,
            title: "Isolated Contract", depth: 3
        ))
        let allNodes = [systemHub, runtimeNode, siblingNode, domainNode, secretNode]
        return ContextGraphSnapshot(
            nodesByID: Dictionary(uniqueKeysWithValues: allNodes.map { ($0.id, $0) }),
            orderedNodes: allNodes,
            techStack: [TechStackItemDescriptor(
                id: "swift", name: "Swift 6", category: .language, evidenceSummary: "Package.swift"
            )]
        )
    }

    private func makeQueryRuntimeTestNode() -> ContextGraphNodeDescriptor {
        let symbol = SwiftASTSymbolDescriptor(
            kind: .structDecl,
            name: "AgentToolDispatcher",
            inheritanceTypes: ["AgentToolDispatching", "Sendable"],
            relativeFilePath: "Sources/Tools/AgentToolDispatcher.swift",
            lineNumber: 12
        )
        return makeQueryTestNode(QueryTestNodeSpec(
            id: "module:runtime", stem: "mod-core-runtime", kind: .module, layer: .infrastructure,
            title: "Core Runtime", depth: 2, parentID: "sys:engine",
            sources: ["Sources/Tools/AgentToolDispatcher.swift"],
            tests: ["Tests/Tools/AgentToolDispatcherTests.swift"],
            boundary: ContextModuleBoundaryPassport(
                unit: "EngineRuntime",
                execution: "nonisolated",
                visibility: "package"
            ),
            relations: [ContextRelationEdge(
                kind: .uses, rawTarget: "mod-domain", resolvedNodeID: "module:domain", isBroken: false
            )],
            symbols: [symbol]
        ))
    }

    private func makeQueryTestNode(_ spec: QueryTestNodeSpec) -> ContextGraphNodeDescriptor {
        ContextGraphNodeDescriptor(
            id: spec.id, fileStem: spec.stem, kind: spec.kind, layer: spec.layer, title: spec.title,
            summaryText: spec.title, markdownBody: "## \(spec.title)", updatedAt: "2026-11-17",
            tags: [], sourceFiles: spec.sources, missingSourceFiles: [], testFiles: spec.tests,
            boundary: spec.boundary, treeDepth: spec.depth, parentNodeID: spec.parentID,
            relations: spec.relations, astSymbols: spec.symbols, validationIssues: [],
            canonicalFilePath: "/tmp/.context/\(spec.stem).md", relativeDisplayPath: ".context/\(spec.stem).md"
        )
    }

    @Test
    func `DelegateSubagentToolExecutor blocks recursive subagent calls and parses delimited arguments`() async {
        let tempRoot = FileManager.default.temporaryDirectory
        let executor = DelegateSubagentToolExecutor(orchestrator: MockSubagentOrchestrator())

        let subagentContext = makeContext(
            rootURL: tempRoot,
            actorTag: AgentInstanceID(roleSlug: "explorer", ordinal: 1)
        )
        let recursiveResult = await executor.execute(
            callID: "del-rec",
            argumentsJSON: #"{"agent":"explorer","objective":"Inspect files"}"#,
            context: subagentContext
        )
        #expect(recursiveResult.isError)

        let mainContext = makeContext(rootURL: tempRoot, actorTag: .defaultRoot)
        let delegated = await executor.execute(
            callID: "del-ok",
            argumentsJSON: #"{"agent":"implementer","objective":"Fix bug","target_context_nodes":"mod-a, mod-b;mod-a\nmod-c","allowed_paths":"Sources/A.swift, Sources/B.swift","reset_context":true}"#,
            context: mainContext
        )
        #expect(!delegated.isError)
        #expect(delegated
            .content ==
            "delegated:implementer|nodes=mod-a+mod-b+mod-c|paths=Sources/A.swift+Sources/B.swift|reset=true")
    }
}

private struct QueryTestNodeSpec {
    let id: String
    let stem: String
    let kind: ContextEntityKind
    let layer: ContextArchitectureLayer
    let title: String
    let depth: Int
    var parentID: String?
    var sources: [String] = []
    var tests: [String] = []
    var boundary: ContextModuleBoundaryPassport?
    var relations: [ContextRelationEdge] = []
    var symbols: [SwiftASTSymbolDescriptor] = []
}
