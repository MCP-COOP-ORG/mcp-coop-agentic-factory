// ABOUTME: EngineRuntimeTests/ContextSteeringEnforcementTests.swift
// ROLE: Тесты детерминированного исполнения ContextSteeringScope в тулах, саб-агентах и tail-контексте хода.
// BOUNDARIES: Изолированные временные директории и in-memory моки без сети, реального LLM и UI.
// CONTEXT: Проверяет ReadFileToolExecutor, WriteFileToolExecutor, EditFileToolExecutor, QueryContextToolExecutor и SubagentTurnEnvironmentBuilder.

import CommonFoundation
import Domain
@testable import EngineRuntime
import Foundation
import SystemHarness
import Testing

@Suite("ContextSteeringScope Enforcement in EngineRuntime")
struct ContextSteeringEnforcementTests {
    private static func makeModuleNode(
        id: String,
        title: String,
        layer: ContextArchitectureLayer = .domain,
        body: String,
        sourceFiles: [String],
        relations: [ContextRelationEdge] = []
    ) -> ContextGraphNodeDescriptor {
        ContextGraphNodeDescriptor(
            id: id,
            fileStem: id,
            kind: .module,
            layer: layer,
            title: title,
            summaryText: "",
            markdownBody: body,
            updatedAt: "2026-12-11",
            tags: [],
            sourceFiles: sourceFiles,
            missingSourceFiles: [],
            relations: relations,
            astSymbols: [],
            validationIssues: [],
            canonicalFilePath: "/repo/.context/entities/modules/\(id).md",
            relativeDisplayPath: ".context/entities/modules/\(id).md"
        )
    }

    private static func makeGraphFixture() -> ContextGraphSnapshot {
        let writableNode = makeModuleNode(
            id: "mod-writable",
            title: "Writable Module",
            body: "Writable body",
            sourceFiles: ["Sources/Writable/Editable.swift"],
            relations: [
                ContextRelationEdge(
                    kind: .uses,
                    rawTarget: "mod-readonly",
                    resolvedNodeID: "mod-readonly",
                    isBroken: false
                ),
                ContextRelationEdge(kind: .uses, rawTarget: "mod-frozen", resolvedNodeID: "mod-frozen", isBroken: false)
            ]
        )
        let readOnlyNode = makeModuleNode(
            id: "mod-readonly",
            title: "ReadOnly Module",
            body: "ReadOnly body",
            sourceFiles: ["Sources/ReadOnly/Contract.swift"]
        )
        let frozenNode = makeModuleNode(
            id: "mod-frozen",
            title: "Frozen Module",
            layer: .infrastructure,
            body: "Frozen secret body",
            sourceFiles: ["Sources/Frozen/Secret.swift"]
        )
        let nodes = [writableNode, readOnlyNode, frozenNode]
        return ContextGraphSnapshot(
            nodesByID: Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, $0) }),
            orderedNodes: nodes,
            untrackedSwiftRelativePaths: ["Sources/Frozen/Secret.swift", "Sources/Writable/Editable.swift"],
            unindexedNodeIDs: ["mod-frozen", "mod-writable"]
        )
    }

    private static func makeWorkspaceFixture(
        steeringScope: ContextSteeringScope?,
        scopedContextNodeIDs: Set<String>? = nil
    ) throws -> (rootURL: URL, context: AgentToolExecutionContext) {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("af-steering-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)

        let files: [(String, String)] = [
            ("Sources/Writable/Editable.swift", "let editableFlag = 1\n"),
            ("Sources/ReadOnly/Contract.swift", "let contractVersion = 1\n"),
            ("Sources/Frozen/Secret.swift", "let frozenSecretToken = \"top-secret-value\"\n"),
            ("Sources/Unlisted/Extra.swift", "let extraValue = 1\n")
        ]
        for (relPath, body) in files {
            let fileURL = rootURL.appendingPathComponent(relPath)
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try Data(body.utf8).write(to: fileURL)
        }

        let sessionID = UUID()
        let authority = WorkspaceAuthority(
            sessionID: sessionID,
            mode: .projectFolder(bookmarkData: nil, displayPath: rootURL.path),
            rootDirectoryURL: rootURL
        )
        let context = AgentToolExecutionContext(
            sessionID: sessionID,
            actorTag: .defaultRoot,
            workspaceAuthority: authority,
            contextGraphSnapshot: makeGraphFixture(),
            activeModuleKind: .execution,
            isExecutionModuleActive: true,
            scopedContextNodeIDs: scopedContextNodeIDs,
            steeringScope: steeringScope
        )
        return (rootURL, context)
    }

    private static func makeSubagentBuilder(
        env: SubagentTestEnvironment
    ) -> (builder: SubagentTurnEnvironmentBuilder, recursiveStub: SubagentOrchestrationService) {
        let bridge = SubagentRuntimeUIBridge(
            readSessionSnapshot: { agent in
                SubagentRuntimeSessionSnapshot(
                    manifest: AgentManifestDescriptor.defaultManifest(
                        for: agent,
                        using: DefaultSystemHarnessProvider.shared,
                        updatedAt: Date()
                    ),
                    executionChain: [],
                    projectName: "TestProject"
                )
            }
        )
        let builder = SubagentTurnEnvironmentBuilder(
            kernel: env.kernel,
            hookDispatcher: HookPipelineDispatcher(),
            systemHarnessProvider: DefaultSystemHarnessProvider.shared,
            promptBuilder: HarnessSystemPromptBuilder(systemHarnessProvider: DefaultSystemHarnessProvider.shared),
            mcpSessionPool: StubMCPSessionPool(),
            mcpDisclosureCompiler: MCPProgressiveDisclosureCompiler(),
            workingContextTracker: env.tracker,
            agentTreeRegistry: SessionAgentTreeRegistry(systemHarnessProvider: DefaultSystemHarnessProvider.shared),
            disjointPathGuard: DisjointPathOwnershipGuard(snapshotService: env.kernel.workspaceSnapshotService),
            uiBridge: bridge,
            permissionGate: nil,
            egressProxyEndpointProvider: nil,
            browserSessionRegistry: nil
        )
        let recursiveStub = SubagentOrchestrationService(
            kernel: env.kernel,
            keychainStore: env.keychain,
            llmClient: env.llmClient,
            mcpSessionPool: StubMCPSessionPool(),
            cancellationRegistry: env.cancellationRegistry,
            workingContextTracker: env.tracker,
            uiBridge: bridge
        )
        return (builder, recursiveStub)
    }

    @Test
    func `ReadFileToolExecutor блокирует frozen файлы и разрешает readOnly и writable`() async throws {
        let scope = ContextSteeringScope(nodePolicies: [
            "mod-writable": .writable,
            "mod-readonly": .readOnly,
            "mod-frozen": .frozen
        ])
        let (rootURL, context) = try Self.makeWorkspaceFixture(steeringScope: scope)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let executor = ReadFileToolExecutor()

        let frozenResult = await executor.execute(
            callID: "read-frozen",
            argumentsJSON: #"{"path":"Sources/Frozen/Secret.swift"}"#,
            context: context
        )
        #expect(frozenResult.isError)
        #expect(!frozenResult.content.contains("top-secret-value"))

        let readOnlyResult = await executor.execute(
            callID: "read-readonly",
            argumentsJSON: #"{"path":"Sources/ReadOnly/Contract.swift"}"#,
            context: context
        )
        #expect(!readOnlyResult.isError)
        #expect(readOnlyResult.content.contains("contractVersion"))

        let writableResult = await executor.execute(
            callID: "read-writable",
            argumentsJSON: #"{"path":"Sources/Writable/Editable.swift"}"#,
            context: context
        )
        #expect(!writableResult.isError)
        #expect(writableResult.content.contains("editableFlag"))
    }

    @Test
    func `WriteFileToolExecutor и EditFileToolExecutor блокируют readOnly, frozen и unlisted пути`() async throws {
        let scope = ContextSteeringScope(nodePolicies: [
            "mod-writable": .writable,
            "mod-readonly": .readOnly,
            "mod-frozen": .frozen
        ])
        let (rootURL, context) = try Self.makeWorkspaceFixture(steeringScope: scope)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let writeExecutor = WriteFileToolExecutor()
        let editExecutor = EditFileToolExecutor()

        for blockedPath in [
            "Sources/ReadOnly/Contract.swift",
            "Sources/Frozen/Secret.swift",
            "Sources/Unlisted/Extra.swift"
        ] {
            let writeBlocked = await writeExecutor.execute(
                callID: "write-blocked",
                argumentsJSON: #"{"path":"\#(blockedPath)","content":"mutated","overwrite":true}"#,
                context: context
            )
            #expect(writeBlocked.isError)

            let editBlocked = await editExecutor.execute(
                callID: "edit-blocked",
                argumentsJSON: #"{"path":"\#(blockedPath)","target":"1","replacement":"2"}"#,
                context: context
            )
            #expect(editBlocked.isError)
        }

        let readOnlyDisk = try String(
            contentsOf: rootURL.appendingPathComponent("Sources/ReadOnly/Contract.swift"),
            encoding: .utf8
        )
        let frozenDisk = try String(
            contentsOf: rootURL.appendingPathComponent("Sources/Frozen/Secret.swift"),
            encoding: .utf8
        )
        let unlistedDisk = try String(
            contentsOf: rootURL.appendingPathComponent("Sources/Unlisted/Extra.swift"),
            encoding: .utf8
        )
        #expect(readOnlyDisk.contains("contractVersion = 1"))
        #expect(frozenDisk.contains("top-secret-value"))
        #expect(unlistedDisk.contains("extraValue = 1"))
    }

    @Test
    func `WriteFileToolExecutor и EditFileToolExecutor разрешают мутацию writable файлов`() async throws {
        let scope = ContextSteeringScope(nodePolicies: [
            "mod-writable": .writable,
            "mod-readonly": .readOnly
        ])
        let (rootURL, context) = try Self.makeWorkspaceFixture(steeringScope: scope)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let writeExecutor = WriteFileToolExecutor()
        let editExecutor = EditFileToolExecutor()

        let editAllowed = await editExecutor.execute(
            callID: "edit-allowed",
            argumentsJSON: #"{"path":"Sources/Writable/Editable.swift","target":"editableFlag = 1","replacement":"editableFlag = 2"}"#,
            context: context
        )
        #expect(!editAllowed.isError)

        let writeAllowed = await writeExecutor.execute(
            callID: "write-allowed",
            argumentsJSON: #"{"path":"Sources/Writable/Editable.swift","content":"let editableFlag = 3\n","overwrite":true}"#,
            context: context
        )
        #expect(!writeAllowed.isError)
        let updatedDisk = try String(
            contentsOf: rootURL.appendingPathComponent("Sources/Writable/Editable.swift"),
            encoding: .utf8
        )
        #expect(updatedDisk == "let editableFlag = 3\n")
    }

    @Test
    func `QueryContextToolExecutor исключает frozen узлы и фильтрует соседей и индекс по steeringScope`() async throws {
        let scope = ContextSteeringScope(nodePolicies: [
            "mod-writable": .writable,
            "mod-readonly": .readOnly,
            "mod-frozen": .frozen
        ])
        let (rootURL, context) = try Self.makeWorkspaceFixture(steeringScope: scope)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let executor = QueryContextToolExecutor()

        let indexResult = await executor.execute(callID: "qc-index", argumentsJSON: "{}", context: context)
        #expect(!indexResult.isError)
        #expect(indexResult.content.contains("mod-writable"))
        #expect(indexResult.content.contains("mod-readonly"))
        #expect(!indexResult.content.contains("mod-frozen"))
        #expect(!indexResult.content.contains("Sources/Frozen/Secret.swift"))

        let frozenQuery = await executor.execute(
            callID: "qc-frozen",
            argumentsJSON: #"{"node_id":"mod-frozen"}"#,
            context: context
        )
        #expect(frozenQuery.isError)

        let writableQuery = await executor.execute(
            callID: "qc-writable",
            argumentsJSON: #"{"node_id":"mod-writable","depth":1}"#,
            context: context
        )
        #expect(!writableQuery.isError)
        #expect(writableQuery.content.contains("mod-readonly"))
        #expect(!writableQuery.content.contains("Frozen Module"))

        let (subRootURL, subagentContext) = try Self.makeWorkspaceFixture(
            steeringScope: scope,
            scopedContextNodeIDs: ["mod-writable", "mod-frozen"]
        )
        defer { try? FileManager.default.removeItem(at: subRootURL) }

        let subagentIndex = await executor.execute(
            callID: "qc-sub-index",
            argumentsJSON: "{}",
            context: subagentContext
        )
        #expect(!subagentIndex.isError)
        #expect(subagentIndex.content.contains("mod-writable"))
        #expect(!subagentIndex.content.contains("mod-frozen"))

        let subagentFrozen = await executor.execute(
            callID: "qc-sub-frozen",
            argumentsJSON: #"{"node_id":"mod-frozen"}"#,
            context: subagentContext
        )
        #expect(subagentFrozen.isError)
    }

    @Test
    func `SubagentTurnEnvironmentBuilder наследует steeringScope без расширения и не меняет systemPrompt`(
    ) async throws {
        let env = try SubagentTestEnvironment.make()
        defer { env.cleanup() }

        let scope = ContextSteeringScope(nodePolicies: [
            "mod-writable": .writable,
            "mod-frozen": .frozen
        ])
        let (rootURL, parentContext) = try Self.makeWorkspaceFixture(steeringScope: scope)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let (builder, recursiveStub) = Self.makeSubagentBuilder(env: env)
        let targetAgent = AgentInstanceID(roleSlug: "implementer", ordinal: 1)
        let roleSpec = DefaultSystemHarnessProvider.shared.roleSpec(for: targetAgent)
        let delegation = AgentDelegationSpec(
            targetAgentID: targetAgent,
            roleSlug: "implementer",
            objective: "Update editable module",
            targetContextNodeIDs: ["mod-writable", "mod-readonly", "mod-frozen"]
        )
        let request = SubagentTurnPreparationRequest(
            targetAgent: targetAgent,
            roleSpec: roleSpec,
            delegationRequest: delegation,
            effectiveAuthority: parentContext.workspaceAuthority,
            formattedBrief: "Perform task",
            parentContext: parentContext,
            turnSequence: 1,
            publishedHandoffBox: MutexBox<HandoffEnvelope?>(nil),
            recipientAgentIDOverride: nil
        )

        let prepared = await builder.build(request, recursiveOrchestrator: recursiveStub)
        #expect(prepared.subagentToolContext.steeringScope == scope)
        #expect(prepared.subagentToolContext.scopedContextNodeIDs == ["mod-writable"])
        #expect(!prepared.promptOutput.systemPrompt.contains("<mission_steering_scope>"))
        #expect(prepared.chatMessages.last?.content.contains("<mission_steering_scope>") == true)
    }

    @Test
    func `RuntimeTurnOrchestrator добавляет XML steeringScope только в tail contextSupplement`() throws {
        let scope = ContextSteeringScope(nodePolicies: [
            "mod-writable": .writable,
            "mod-frozen": .frozen
        ])
        let (rootURL, parentContext) = try Self.makeWorkspaceFixture(steeringScope: scope)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let orchestratorInput = RuntimeTurnOrchestrationInput(
            sessionID: parentContext.sessionID,
            prompt: "Edit file",
            contextGraph: parentContext.contextGraphSnapshot,
            agentCatalog: AgentCatalogConfiguration(),
            modelCatalog: LLMModelCatalogConfiguration(),
            contextSupplement: "Existing tail note",
            steeringScope: scope
        )
        let tail = RuntimeTurnOrchestrator.effectiveContextSupplement(for: orchestratorInput)
        #expect(tail.hasPrefix("Existing tail note"))
        #expect(tail.contains("<mission_steering_scope>"))
        #expect(tail.contains(#"<writable_file path="Sources/Writable/Editable.swift" />"#))

        var unsteeredInput = orchestratorInput
        unsteeredInput.steeringScope = nil
        #expect(RuntimeTurnOrchestrator.effectiveContextSupplement(for: unsteeredInput) == "Existing tail note")
    }
}
