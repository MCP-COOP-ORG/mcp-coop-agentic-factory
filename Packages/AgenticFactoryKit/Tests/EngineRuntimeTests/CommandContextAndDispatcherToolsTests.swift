// ABOUTME: EngineRuntimeTests/CommandContextAndDispatcherToolsTests.swift
// ROLE: Модульные тесты run_command, query_context, delegate_subagent, браузерных исполнителей и AgentToolDispatcher.
// BOUNDARIES: Без реальных WKWebView, внешних процессов или UI-диалогов; все системные контуры замокированы.
// CONTEXT: .context/entities/modules/mod-core-runtime.md, spec/phase-2-headless-engine-sdd.md (§4 Slice 2.6a).

import CommonFoundation
import Domain
@testable import EngineRuntime
import EngineSandbox
import Foundation
import Testing

private struct MockSandboxExecutor: SandboxExecuting {
    let exitCode: Int32
    let stdoutText: String
    let stderrText: String
    let counter: AtomicCounter

    func execute(
        command: SandboxCommandSpec,
        authority: WorkspaceAuthority
    ) async throws(SandboxExecutionError) -> SandboxExecutionResult {
        _ = counter.increment()
        return SandboxExecutionResult(
            exitCode: exitCode,
            stdout: Data(stdoutText.utf8),
            stderr: Data(stderrText.utf8),
            durationMilliseconds: 12,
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
    func executeDelegation(
        callID: String,
        rawAgentIdentifier: String,
        objective: String,
        targetContextNodeIDs: [String],
        allowedRelativePaths: [String],
        resetContext: Bool,
        parentContext: AgentToolExecutionContext
    ) async -> AgentToolResult {
        let summary = "delegated:\(rawAgentIdentifier)|nodes=\(targetContextNodeIDs.joined(separator: "+"))|paths=\(allowedRelativePaths.joined(separator: "+"))|reset=\(resetContext)"
        return AgentToolResult(toolCallID: callID, toolName: AgentToolTokens.delegateSubagentToolName, content: summary)
    }
}

private struct MockHookDispatcher: AgentHookDispatching {
    let blockPreToolReason: String?
    let recordedEvents: MutexBox<[AgentHookEventKind]>

    func dispatch(
        payload: AgentHookPayload,
        authority: WorkspaceAuthority,
        customHooks: [AgentHookDescriptor]
    ) async throws(SandboxExecutionError) -> [AgentHookDecision] {
        recordedEvents.mutate { $0.append(payload.eventKind) }
        if payload.eventKind == .preToolUse, let blockPreToolReason {
            return [.block(hookID: "guard-hook", eventKind: .preToolUse, reason: blockPreToolReason)]
        }
        return [
            .allow(
                hookID: "audit-hook",
                eventKind: payload.eventKind,
                emittedLogs: [AgentRuntimeLogRecord(level: .info, actorTag: payload.actorTag, message: "hook:\(payload.eventKind.rawValue)")]
            )
        ]
    }
}

@MainActor
private final class MockWebViewSession: HardenedWebViewSessionControlling {
    var hostFacts: BrowserHostFactsSnapshot
    var isInteractiveTakeoverEnabled: Bool = false
    var nextHandoffOnAction: BrowserHumanHandoffState?

    init(initialHorizonMode: BrowserNetworkHorizonMode) {
        self.hostFacts = BrowserHostFactsSnapshot(
            horizonMode: initialHorizonMode,
            currentURL: "https://docs.swift.org",
            currentOrigin: "https://docs.swift.org",
            visitedOrigins: ["https://docs.swift.org"]
        )
    }

    func navigate(to url: URL, horizonMode: BrowserNetworkHorizonMode?) async throws -> BrowserDOMSnapshot {
        let mode = horizonMode ?? hostFacts.horizonMode
        hostFacts = BrowserHostFactsSnapshot(
            horizonMode: mode,
            currentURL: url.absoluteString,
            currentOrigin: url.host.map { "https://\($0)" },
            visitedOrigins: [url.absoluteString]
        )
        return BrowserDOMSnapshot(
            url: url.absoluteString,
            title: "Swift Docs",
            horizonMode: mode,
            interactiveElements: [BrowserDOMElementRef(refIndex: 1, role: "button", label: "Search", tagName: "button")],
            visibleTextExcerpt: "Welcome to Swift 6"
        )
    }

    func loadHTMLString(_ html: String, baseURL: URL?) async throws -> BrowserDOMSnapshot {
        try await captureDOMSnapshot()
    }

    func captureDOMSnapshot() async throws -> BrowserDOMSnapshot {
        BrowserDOMSnapshot(
            url: hostFacts.currentURL ?? "about:blank",
            title: "Swift Docs",
            horizonMode: hostFacts.horizonMode,
            interactiveElements: [BrowserDOMElementRef(refIndex: 1, role: "button", label: "Search", tagName: "button")],
            visibleTextExcerpt: "Snapshot body"
        )
    }

    func performAction(_ request: BrowserActionRequest) async throws -> BrowserActionExecutionResult {
        if let handoff = nextHandoffOnAction {
            hostFacts = BrowserHostFactsSnapshot(
                horizonMode: hostFacts.horizonMode,
                currentURL: hostFacts.currentURL,
                currentOrigin: hostFacts.currentOrigin,
                pendingHandoff: handoff
            )
        }
        return BrowserActionExecutionResult(
            action: request.kind,
            refIndex: request.refIndex,
            appliedSummary: "Clicked Search button",
            resultingURL: hostFacts.currentURL,
            resultingTitle: "Swift Docs"
        )
    }

    func captureScreenshotToArtifacts(sessionID: UUID) async throws -> AgentArtifactItem {
        AgentArtifactItem(
            fileName: "browser-shot.png",
            kind: .image,
            artifactFilePath: "/tmp/\(sessionID.uuidString)/browser-shot.png",
            byteCount: 2048
        )
    }

    func stageUploadFiles(_ fileURLs: [URL]) throws -> [URL] { fileURLs }
    func setHorizonMode(_ mode: BrowserNetworkHorizonMode) async throws {
        hostFacts = BrowserHostFactsSnapshot(horizonMode: mode, currentURL: hostFacts.currentURL)
    }
    func setInteractiveTakeoverEnabled(_ isEnabled: Bool) { isInteractiveTakeoverEnabled = isEnabled }
    func clearPendingHandoff() {}
}

@Suite("Command, Context, Subagent, Browser & Dispatcher Tools")
struct CommandContextAndDispatcherToolsTests {
    private func makeContext(
        rootURL: URL,
        actorTag: AgentActorTag = .mainAgent,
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

    @Test("RunCommandToolExecutor enforces CommandPermissionExecutionGate sticky read-only block")
    func runCommandPermissionGateAndStickyReadOnly() async throws {
        let tempRoot = FileManager.default.temporaryDirectory.appendingPathComponent("af-cmd-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let launchCounter = AtomicCounter(0)
        let sandbox = MockSandboxExecutor(exitCode: 0, stdoutText: "clean tree", stderrText: "", counter: launchCounter)
        let gate = CommandPermissionExecutionGate(
            stickyReadOnlyChecker: { _ in true },
            escalationHandler: { _ in .deny }
        )
        let executor = RunCommandToolExecutor(sandboxExecutor: sandbox, permissionGate: gate)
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
        let allowedExecutor = RunCommandToolExecutor(sandboxExecutor: sandbox, permissionGate: openGate)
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

    @Test("QueryContextToolExecutor formats AST slice and enforces subagent scoped node boundaries")
    func queryContextSliceAndScopedSubagentBoundary() async {
        let tempRoot = FileManager.default.temporaryDirectory
        let symbol = SwiftASTSymbolDescriptor(
            kind: .structDecl,
            name: "AgentToolDispatcher",
            inheritanceTypes: ["AgentToolDispatching", "Sendable"],
            relativeFilePath: "Sources/Tools/AgentToolDispatcher.swift",
            lineNumber: 12
        )
        let runtimeNode = ContextGraphNodeDescriptor(
            id: "module:runtime",
            fileStem: "mod-core-runtime",
            kind: .module,
            layer: .core,
            title: "Core Runtime",
            summaryText: "Runtime dispatcher and executors",
            markdownBody: "## Runtime Architecture",
            updatedAt: "2026-11-14",
            tags: ["runtime"],
            sourceFiles: ["Sources/Tools/AgentToolDispatcher.swift"],
            missingSourceFiles: [],
            relations: [ContextRelationEdge(kind: .dependsOn, rawTarget: "mod-domain", resolvedNodeID: "module:domain", isBroken: false)],
            astSymbols: [symbol],
            validationIssues: [],
            canonicalFilePath: "/tmp/.context/mod-core-runtime.md",
            relativeDisplayPath: ".context/mod-core-runtime.md"
        )
        let domainNode = ContextGraphNodeDescriptor(
            id: "module:domain",
            fileStem: "mod-domain",
            kind: .module,
            layer: .domain,
            title: "Domain Layer",
            summaryText: "Pure entities",
            markdownBody: "## Domain",
            updatedAt: "2026-11-14",
            tags: ["domain"],
            sourceFiles: [],
            missingSourceFiles: [],
            relations: [],
            astSymbols: [],
            validationIssues: [],
            canonicalFilePath: "/tmp/.context/mod-domain.md",
            relativeDisplayPath: ".context/mod-domain.md"
        )
        let secretNode = ContextGraphNodeDescriptor(
            id: "contract:isolated",
            fileStem: "con-isolated",
            kind: .contract,
            layer: .features,
            title: "Unrelated Feature",
            summaryText: "Out of subagent scope",
            markdownBody: "## Feature",
            updatedAt: "2026-11-14",
            tags: [],
            sourceFiles: [],
            missingSourceFiles: [],
            relations: [],
            astSymbols: [],
            validationIssues: [],
            canonicalFilePath: "/tmp/.context/con-isolated.md",
            relativeDisplayPath: ".context/con-isolated.md"
        )
        let snapshot = ContextGraphSnapshot(
            nodesByID: [
                runtimeNode.id: runtimeNode,
                domainNode.id: domainNode,
                secretNode.id: secretNode
            ],
            orderedNodes: [runtimeNode, domainNode, secretNode],
            techStack: [TechStackItemDescriptor(id: "swift", name: "Swift 6", category: .language, evidenceSummary: "Package.swift")]
        )

        let executor = QueryContextToolExecutor()
        let baseContext = makeContext(rootURL: tempRoot, graph: snapshot)

        let indexRes = await executor.execute(callID: "q-idx", argumentsJSON: "{}", context: baseContext)
        #expect(!indexRes.isError)
        #expect(indexRes.content.contains("Swift 6"))
        #expect(indexRes.content.contains("module:runtime"))

        let sliceRes = await executor.execute(
            callID: "q-node",
            argumentsJSON: #"{"node_id":"mod-core-runtime","depth":1,"include_ast":true}"#,
            context: baseContext
        )
        #expect(!sliceRes.isError)
        #expect(sliceRes.content.contains("AgentToolDispatcher"))
        #expect(sliceRes.content.contains("neighbor_node id=\"module:domain\""))

        let scopedContext = baseContext.withSubagentContextScope(nodeIDs: ["mod-core-runtime"], maxDepth: 1)
        let outOfScope = await executor.execute(
            callID: "q-blocked",
            argumentsJSON: #"{"node_id":"con-isolated"}"#,
            context: scopedContext
        )
        #expect(outOfScope.isError)
    }

    @Test("DelegateSubagentToolExecutor blocks recursive subagent calls and parses delimited arguments")
    func delegateSubagentRecursionGuardAndParsing() async {
        let tempRoot = FileManager.default.temporaryDirectory
        let executor = DelegateSubagentToolExecutor(orchestrator: MockSubagentOrchestrator())

        let subagentContext = makeContext(rootURL: tempRoot, actorTag: .subAgent(index: 1))
        let recursiveResult = await executor.execute(
            callID: "del-rec",
            argumentsJSON: #"{"agent":"explorer","objective":"Inspect files"}"#,
            context: subagentContext
        )
        #expect(recursiveResult.isError)

        let mainContext = makeContext(rootURL: tempRoot, actorTag: .mainAgent)
        let delegated = await executor.execute(
            callID: "del-ok",
            argumentsJSON: #"{"agent":"implementer","objective":"Fix bug","target_context_nodes":"mod-a, mod-b;mod-a\nmod-c","allowed_paths":"Sources/A.swift, Sources/B.swift","reset_context":true}"#,
            context: mainContext
        )
        #expect(!delegated.isError)
        #expect(delegated.content == "delegated:implementer|nodes=mod-a+mod-b+mod-c|paths=Sources/A.swift+Sources/B.swift|reset=true")
    }

    @Test("BrowserToolExecutors append <browser_host_facts> and surface Human Handoff")
    @MainActor
    func browserToolExecutorsEnvelopeAndHandoff() async {
        var createdSession: MockWebViewSession?
        let registry = BrowserSessionRegistry(
            sessionFactory: { _, _, mode, _, _ in
                let session = MockWebViewSession(initialHorizonMode: mode)
                createdSession = session
                return session
            }
        )
        let context = makeContext(rootURL: FileManager.default.temporaryDirectory, actorTag: .subAgent(index: 4))

        let navExecutor = BrowserNavigateToolExecutor(registry: registry)
        let navResult = await navExecutor.execute(
            callID: "b-nav",
            argumentsJSON: #"{"url":"https://swift.org/documentation","horizon_mode":"external_web"}"#,
            context: context
        )
        #expect(!navResult.isError)
        #expect(navResult.content.contains(BrowserEnvelopeSyntaxTokens.untrustedOpenTag))
        #expect(navResult.content.contains(BrowserEnvelopeSyntaxTokens.hostFactsOpenTag))

        createdSession?.nextHandoffOnAction = BrowserHumanHandoffState(
            reason: .botDetectionOrCaptcha,
            origin: "https://swift.org",
            detectedSignal: "cf-turnstile"
        )

        let actExecutor = BrowserActToolExecutor(registry: registry)
        let handoffResult = await actExecutor.execute(
            callID: "b-act",
            argumentsJSON: #"{"action":"click","ref":1}"#,
            context: context
        )
        #expect(!handoffResult.isError)
        #expect(handoffResult.content.contains(AgentToolTokens.browserHumanHandoffRequiredPrefix))
        #expect(handoffResult.content.contains(BrowserEnvelopeSyntaxTokens.hostFactsOpenTag))

        let shotExecutor = BrowserScreenshotToolExecutor(registry: registry)
        let shotResult = await shotExecutor.execute(callID: "b-shot", argumentsJSON: "{}", context: context)
        #expect(!shotResult.isError)
        #expect(shotResult.content.contains("browser-shot.png"))
        #expect(shotResult.content.contains(BrowserEnvelopeSyntaxTokens.hostFactsOpenTag))
    }

    @Test("AgentToolDispatcher gates PreToolUse/PostToolUse hooks, disabled graph mode, and unknown tools")
    func dispatcherHooksAndUnknownToolHandling() async throws {
        let tempRoot = FileManager.default.temporaryDirectory.appendingPathComponent("af-disp-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let recordedEvents = MutexBox<[AgentHookEventKind]>([])
        let allowingHooks = MockHookDispatcher(blockPreToolReason: nil, recordedEvents: recordedEvents)
        let dispatcher = AgentToolDispatcher(hookDispatcher: allowingHooks)
        let context = makeContext(rootURL: tempRoot)

        let unknownOutcome = await dispatcher.dispatch(
            call: AgentToolCall(id: "c-unknown", toolName: "nonexistent_tool", argumentsJSON: "{}"),
            context: context
        )
        #expect(unknownOutcome.result.isError)
        #expect(unknownOutcome.emittedLogs.contains(where: { $0.level == .error }))

        let disabledGraphOutcome = await dispatcher.dispatch(
            call: AgentToolCall(id: "c-ctx", toolName: AgentToolTokens.queryContextToolName, argumentsJSON: "{}"),
            context: makeContext(rootURL: tempRoot, graphMode: .disabled)
        )
        #expect(disabledGraphOutcome.result.isError)

        let writeOutcome = await dispatcher.dispatch(
            call: AgentToolCall(
                id: "c-write",
                toolName: AgentToolTokens.writeFileToolName,
                argumentsJSON: #"{"path":"hello.txt","content":"world"}"#
            ),
            context: context
        )
        #expect(!writeOutcome.result.isError)
        #expect(writeOutcome.argumentSummary == "hello.txt")
        #expect(recordedEvents.value == [.preToolUse, .postToolUse])

        let blockingEvents = MutexBox<[AgentHookEventKind]>([])
        let blockingDispatcher = AgentToolDispatcher(
            hookDispatcher: MockHookDispatcher(blockPreToolReason: "Security policy block", recordedEvents: blockingEvents)
        )
        let blockedOutcome = await blockingDispatcher.dispatch(
            call: AgentToolCall(
                id: "c-blocked",
                toolName: AgentToolTokens.writeFileToolName,
                argumentsJSON: #"{"path":"blocked.txt","content":"nope"}"#
            ),
            context: context
        )
        #expect(blockedOutcome.result.isError)
        #expect(blockedOutcome.result.content.contains("Security policy block"))
        #expect(blockingEvents.value == [.preToolUse])
        #expect(!FileManager.default.fileExists(atPath: tempRoot.appendingPathComponent("blocked.txt").path))
    }
}
