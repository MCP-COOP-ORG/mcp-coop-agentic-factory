// ABOUTME: EngineRuntimeTests/MCPSchemaAndSessionPoolTests.swift
// ROLE: Модульные тесты каталога пресетов, трансляции схем, Progressive Disclosure, Keychain OAuth, пула сессий и вложений MCP.
// BOUNDARIES: Изолированные in-memory моки и временные папки без сетевых подключений и без импорта SDK MCP.
// CONTEXT: Тестовый сьют EngineRuntimeTests пакета AgenticFactoryKit.

import CommonFoundation
import Domain
@testable import EngineRuntime
import EngineSandbox
import Foundation
import Testing

private final class MockMCPKeychainStore: MCPKeychainStoring, Sendable {
    private let storage = MutexBox<[String: String]>([:])

    private func compositeKey(serverID: String, keyName: String) -> String {
        "\(serverID)::\(keyName)"
    }

    func saveServerSecret(_ secretValue: String, serverID: String, keyName: String) throws {
        storage.mutate { $0[compositeKey(serverID: serverID, keyName: keyName)] = secretValue }
    }

    func loadServerSecret(serverID: String, keyName: String) throws -> String? {
        storage.read { $0[compositeKey(serverID: serverID, keyName: keyName)] }
    }

    func deleteServerSecret(serverID: String, keyName: String) throws {
        storage.mutate { _ = $0.removeValue(forKey: compositeKey(serverID: serverID, keyName: keyName)) }
    }
}

private actor MockMCPSessionPool: MCPSessionPooling {
    var snapshotsByID: [String: MCPServerSessionSnapshot]
    var toolOutputsByKey: [String: AgentToolExecutionOutput]
    var resourcesByURI: [String: MCPResourceReadPayload]
    private(set) var recordedCalls: [(serverID: String, toolName: String, argumentsJSON: String)] = []

    init(
        snapshots: [MCPServerSessionSnapshot] = [],
        toolOutputsByKey: [String: AgentToolExecutionOutput] = [:],
        resourcesByURI: [String: MCPResourceReadPayload] = [:]
    ) {
        var map: [String: MCPServerSessionSnapshot] = [:]
        for snap in snapshots {
            map[snap.serverID] = snap
        }
        self.snapshotsByID = map
        self.toolOutputsByKey = toolOutputsByKey
        self.resourcesByURI = resourcesByURI
    }

    func synchronizeCatalog(
        servers: [HarnessEntityDescriptor],
        workspaceAuthority: WorkspaceAuthority?
        // swiftlint:disable:next async_without_await
    ) async -> [String: MCPServerSessionSnapshot] {
        snapshotsByID
    }

    func connectOrCheckServer(
        server: HarnessEntityDescriptor,
        workspaceAuthority: WorkspaceAuthority?
        // swiftlint:disable:next async_without_await
    ) async -> MCPServerSessionSnapshot {
        snapshotsByID[server.id] ?? MCPServerSessionSnapshot(
            serverID: server.id,
            serverTitle: server.title,
            scope: server.scope,
            transport: .stdio(command: "", args: []),
            status: .disconnected
        )
    }

    // swiftlint:disable:next async_without_await
    func disconnectServer(serverID: String) async {
        snapshotsByID.removeValue(forKey: serverID)
    }

    // swiftlint:disable:next async_without_await
    func currentSnapshots() async -> [String: MCPServerSessionSnapshot] {
        snapshotsByID
    }

    func callTool(
        serverID: String,
        toolName: String,
        argumentsJSON: String,
        workspaceRootPath _: String?
        // swiftlint:disable:next async_without_await
    ) async throws -> AgentToolExecutionOutput {
        recordedCalls.append((serverID, toolName, argumentsJSON))
        let key = "\(serverID)::\(toolName)"
        if let configured = toolOutputsByKey[key] {
            return configured
        }
        return AgentToolExecutionOutput(content: "ok:\(key)", isError: false)
    }

    func readResource(
        serverID: String,
        uri: String,
        workspaceRootPath _: String?
        // swiftlint:disable:next async_without_await
    ) async throws -> MCPResourceReadPayload {
        guard let payload = resourcesByURI[uri] else {
            throw MCPSessionPoolError.emptyResourceResponse(uri: uri)
        }
        return payload
    }

    // swiftlint:disable:next async_without_await
    func updateActiveRoots(_ roots: [URL]) async {}
}

@Suite("MCP Schema, Progressive Disclosure & Session Pool")
struct MCPSchemaAndSessionPoolTests {
    @Test
    func `Preset catalog resolves case-insensitively and substitutes working directory`() throws {
        #expect(MCPConnectorPresetCatalog.allPresets.count == 11)
        let fsPreset = try #require(MCPConnectorPresetCatalog.preset(id: "FILESYSTEM"))
        let localDesc = MCPConnectorPresetCatalog.makeDescriptor(
            from: fsPreset,
            scope: .local,
            workingDirectoryPath: "/tmp/custom-workspace"
        )
        #expect(localDesc.kind == .mcpServer)
        #expect(localDesc.scope == .local)
        #expect(localDesc.sourceDisplayPath == SandboxTokens.dotMCPConfigFileName)

        if case let .mcpServer(transport, envKeys) = localDesc.payload,
           case let .stdio(cmd, args) = transport {
            #expect(cmd == MCPConnectorPresetTokens.npxExecutable)
            #expect(args.contains("/tmp/custom-workspace"))
            #expect(!args.contains("."))
            #expect(envKeys.isEmpty)
        } else {
            Issue.record("Expected stdio MCP server payload")
        }

        let globalDesc = MCPConnectorPresetCatalog.makeDescriptor(from: fsPreset, scope: .global)
        #expect(globalDesc.scope == .global)
        #expect(globalDesc.id != localDesc.id)
    }

    @Test
    func `Schema adapter namespaces tool names, classifies AAIF hints, and parses JSON schema`() {
        let adapter = MCPToolSchemaAdapter()
        let namespaced = MCPToolSchemaAdapter.namespacedToolName(serverID: "github", toolName: "get__issue")
        let parsed = MCPToolSchemaAdapter.parseNamespacedToolName(namespaced)
        #expect(parsed?.serverID == "github")
        #expect(parsed?.toolName == "get__issue")
        #expect(MCPToolSchemaAdapter.parseNamespacedToolName("read_file") == nil)

        #expect(MCPToolSchemaAdapter.classifySafetyProfile(readOnlyHint: true, destructiveHint: false) == .readOnlySafe)
        #expect(MCPToolSchemaAdapter.classifySafetyProfile(readOnlyHint: true, destructiveHint: true) == .destructive)
        #expect(MCPToolSchemaAdapter
            .classifySafetyProfile(readOnlyHint: false, destructiveHint: false) == .writeMutating)

        let schemaJSON = """
        {"type":"object","properties":{"repo":{"type":"string","description":"Repository slug"},"state":{"type":"string","enum":["open","closed"]}},"required":["repo"]}
        """
        let descriptor = MCPDiscoveredToolDescriptor(
            serverID: "gh",
            serverTitle: "GitHub",
            toolName: "list_issues",
            description: "Lists repository issues",
            inputSchemaJSON: schemaJSON,
            annotations: .readOnlySafe
        )
        let converted = adapter.convert(descriptor: descriptor)
        #expect(converted.name == descriptor.namespacedToolName)
        #expect(converted.description.hasPrefix(MCPDomainTokens.readOnlyBadge))
        #expect(converted.properties.count == 2)
        #expect(converted.requiredParameters == ["repo"])
        #expect(converted.properties.first(where: { $0.name == "state" })?.enumValues == ["open", "closed"])
    }

    @Test
    func `Progressive disclosure enforces cognitive node gates and Eager vs Lazy threshold`() {
        let compiler = MCPProgressiveDisclosureCompiler(eagerToolsLimit: 2)
        let snapshot = makeProgressiveDisclosureSnapshot()

        let decisionResult = compiler.compileTools(
            from: [snapshot],
            boundServerNames: ["srv"],
            moduleKind: .decision,
            isExecutionModuleActive: true
        )
        #expect(decisionResult == .empty)

        let thinkingFiltered = compiler.compileTools(
            from: [snapshot],
            boundServerNames: ["srv"],
            moduleKind: .thinking,
            isExecutionModuleActive: true
        )
        #expect(!thinkingFiltered.isLazyMode)
        #expect(thinkingFiltered.tools.count == 2)
        #expect(thinkingFiltered.tools.allSatisfy { !$0.name.contains("mutate_data") })

        let executionLazy = compiler.compileTools(
            from: [snapshot],
            boundServerNames: ["Server"],
            moduleKind: .execution,
            isExecutionModuleActive: true
        )
        #expect(executionLazy.isLazyMode)
        #expect(executionLazy.tools.map(\.name) == [
            MCPDomainTokens.lazyBridgeToolName,
            MCPDomainTokens.searchToolsName
        ])
        #expect(executionLazy.availableToolsXML?.contains("&lt;safe&gt; &amp; fast") == true)

        let searchJSON = compiler.executeSearchMCPToolsJSON(query: "search", serverID: "srv", in: [snapshot])
        #expect(searchJSON.contains("search_items"))
        #expect(!searchJSON.contains("mutate_data"))
    }

    private func makeProgressiveDisclosureSnapshot() -> MCPServerSessionSnapshot {
        let readTool = MCPDiscoveredToolDescriptor(
            serverID: "srv",
            serverTitle: "Server",
            toolName: "read_data",
            description: "Read <safe> & fast",
            inputSchemaJSON: "{}",
            annotations: .readOnlySafe
        )
        let writeTool = MCPDiscoveredToolDescriptor(
            serverID: "srv",
            serverTitle: "Server",
            toolName: "mutate_data",
            description: "Mutate state",
            inputSchemaJSON: "{}",
            annotations: MCPToolAnnotationHints(readOnlyHint: false, destructiveHint: true)
        )
        let extraReadTool = MCPDiscoveredToolDescriptor(
            serverID: "srv",
            serverTitle: "Server",
            toolName: "search_items",
            description: "Search items",
            inputSchemaJSON: "{}",
            annotations: .readOnlySafe
        )
        return MCPServerSessionSnapshot(
            serverID: "srv",
            serverTitle: "Server",
            scope: .local,
            transport: .stdio(command: "echo", args: []),
            status: .connected(toolsCount: 3, resourcesCount: 0, promptsCount: 0),
            discoveredTools: [readTool, writeTool, extraReadTool]
        )
    }

    @Test
    func `Keychain OAuth token storage saves, loads, and clears token records`() {
        let keychain = MockMCPKeychainStore()
        let storage = MCPKeychainTokenStorage(serverID: "linear", keychain: keychain)
        #expect(!storage.hasStoredToken)

        let record = StoredOAuthTokenRecord(
            accessToken: "tok_secret_123",
            expiresIn: 3600,
            scope: "read write",
            refreshToken: "ref_456"
        )
        storage.saveTokenRecord(record)
        #expect(storage.hasStoredToken)
        #expect(storage.loadTokenRecord() == record)

        storage.clear()
        #expect(!storage.hasStoredToken)
        #expect(storage.loadTokenRecord() == nil)
    }

    @Test
    func `Session pool validates server preconditions and ResourceAttachmentService quarantines payloads`(
    ) async throws {
        let keychain = MockMCPKeychainStore()
        let pool = MCPSessionPool(
            keychain: keychain,
            handshakeTimeoutMilliseconds: 200,
            toolCallTimeoutMilliseconds: 200
        )

        let missingSecretServer = HarnessEntityDescriptor(
            id: "gh-1",
            kind: .mcpServer,
            scope: .local,
            title: "github",
            sourceDisplayPath: ".mcp.json",
            canonicalFilePath: "/tmp/.mcp.json",
            payload: .mcpServer(transport: .stdio(command: "/usr/bin/true", args: []), envKeys: ["GH_TOKEN"])
        )
        let authSnap = await pool.connectOrCheckServer(server: missingSecretServer, workspaceAuthority: nil)
        #expect(authSnap.status.requiresAuthentication)

        try keychain.saveServerSecret("secret", serverID: "gh-1", keyName: "GH_TOKEN")
        let noAuthoritySnap = await pool.connectOrCheckServer(server: missingSecretServer, workspaceAuthority: nil)
        #expect(noAuthoritySnap.status.isFailed)

        await #expect(throws: MCPSessionPoolError.serverNotConnected(serverID: "gh-1")) {
            _ = try await pool.callTool(
                serverID: "gh-1",
                toolName: "ping",
                argumentsJSON: "{}"
            )
        }

        #expect(MCPResourceAttachmentService.parseMCPURI("mcp://github/repos/readme.md")?.serverID == "github")
        #expect(MCPResourceAttachmentService.parseMCPURI("mcp://github/repos/readme.md")?
            .resourceURI == "repos/readme.md")
        #expect(MCPResourceAttachmentService.parseMCPURI("https://example.com/a") == nil)

        let tempRoot = FileManager.default.temporaryDirectory.appendingPathComponent("mcp-art-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let payload = MCPResourceReadPayload(
            uri: "file:///specs/plan.md",
            suggestedFileName: "../../implementation_plan.md",
            mimeType: "text/markdown",
            data: Data("# Plan".utf8)
        )
        let mockPool = MockMCPSessionPool(resourcesByURI: ["file:///specs/plan.md": payload])
        let artifactStore = SessionArtifactStore(sessionsRootURL: tempRoot)
        let attachmentService = MCPResourceAttachmentService(sessionPool: mockPool, artifactStore: artifactStore)

        let sessionID = UUID()
        let saved = try await attachmentService.attachResource(
            serverID: "docs",
            uri: "file:///specs/plan.md",
            sessionID: sessionID
        )
        #expect(saved.fileName == "implementation_plan.md")
        #expect(saved.kind == .plan)
        #expect(saved.byteCount == 6)
    }

    @Test
    func `MCPToolCallExecutor enforces SubagentMCPAccessPolicy and [THK] cognitive gate`() async {
        let readTool = MCPDiscoveredToolDescriptor(
            serverID: "db",
            serverTitle: "Postgres",
            toolName: "query",
            description: "Read query",
            inputSchemaJSON: "{}",
            annotations: .readOnlySafe
        )
        let dropTool = MCPDiscoveredToolDescriptor(
            serverID: "db",
            serverTitle: "Postgres",
            toolName: "drop_table",
            description: "Drop table",
            inputSchemaJSON: "{}",
            annotations: MCPToolAnnotationHints(readOnlyHint: false, destructiveHint: true)
        )
        let snap = MCPServerSessionSnapshot(
            serverID: "db",
            serverTitle: "Postgres",
            scope: .local,
            transport: .stdio(command: "pg", args: []),
            status: .connected(toolsCount: 2, resourcesCount: 0, promptsCount: 0),
            discoveredTools: [readTool, dropTool]
        )
        let mockPool = MockMCPSessionPool(snapshots: [snap])

        let readOnlyExecutor = MCPToolCallExecutor(sessionPool: mockPool, mcpAccessPolicy: .readOnly)
        let blockedMutating = await readOnlyExecutor.execute(
            toolName: "mcp__db__drop_table",
            argumentsJSON: "{}",
            moduleKind: .execution,
            isExecutionModuleActive: true
        )
        #expect(blockedMutating.isError)

        let allowedRead = await readOnlyExecutor.execute(
            toolName: MCPDomainTokens.lazyBridgeToolName,
            argumentsJSON: #"{"server_id":"db","tool_name":"query","arguments_json":"{\"sql\":\"SELECT 1\"}"}"#,
            moduleKind: .thinking,
            isExecutionModuleActive: true
        )
        #expect(!allowedRead.isError)
        #expect(allowedRead.content == "ok:db::query")
    }

    @Test
    func `MCPSessionPool isolates workspace roots and preserves sessions across active chat switches`() async throws {
        let keychain = MockMCPKeychainStore()
        let pool = MCPSessionPool(
            keychain: keychain,
            handshakeTimeoutMilliseconds: 200,
            toolCallTimeoutMilliseconds: 200
        )
        let rootA = FileManager.default.temporaryDirectory
            .appendingPathComponent("mcp-root-a-\(UUID().uuidString)", isDirectory: true)
        let rootB = FileManager.default.temporaryDirectory
            .appendingPathComponent("mcp-root-b-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: rootA, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: rootB, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.removeItem(at: rootA)
            try? FileManager.default.removeItem(at: rootB)
        }

        let authA = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: rootA.path),
            rootDirectoryURL: rootA
        )
        let authB = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: rootB.path),
            rootDirectoryURL: rootB
        )
        let serverA = makePoolServerDescriptor(id: "srv-a", title: "serverA", rootURL: rootA, tokenKey: "TOKEN_A")
        let serverB = makePoolServerDescriptor(id: "srv-b", title: "serverB", rootURL: rootB, tokenKey: "TOKEN_B")

        await pool.updateActiveRoots([rootA])
        let snapsA = await pool.synchronizeCatalog(servers: [serverA], workspaceAuthority: authA)
        #expect(snapsA["srv-a"]?.status.requiresAuthentication == true)

        await pool.updateActiveRoots([rootB])
        let snapsB = await pool.synchronizeCatalog(servers: [serverB], workspaceAuthority: authB)
        #expect(snapsB["srv-b"]?.status.requiresAuthentication == true)
        #expect(snapsB["srv-a"] == nil)

        let roots = await pool.currentRoots()
        #expect(roots.contains(rootA.resolvingSymlinksInPath().standardizedFileURL))
        #expect(roots.contains(rootB.resolvingSymlinksInPath().standardizedFileURL))

        let allSnapshots = await pool.currentSnapshots()
        #expect(allSnapshots["srv-a"] != nil)
        #expect(allSnapshots["srv-b"] != nil)
    }

    private func makePoolServerDescriptor(
        id: String,
        title: String,
        rootURL: URL,
        tokenKey: String
    ) -> HarnessEntityDescriptor {
        HarnessEntityDescriptor(
            id: id,
            kind: .mcpServer,
            scope: .local,
            title: title,
            sourceDisplayPath: ".mcp.json",
            canonicalFilePath: rootURL.appendingPathComponent(".mcp.json").path,
            payload: .mcpServer(transport: .stdio(command: "/usr/bin/true", args: []), envKeys: [tokenKey])
        )
    }
}
