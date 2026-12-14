// ABOUTME: EngineRuntimeTests/MCPSettingsSeparationAndOverrideTests.swift
// ROLE: Тесты разделения Global/Project MCP настроек, чтения .mcp.json недоверенного проекта и дедупликации инструментов.
// BOUNDARIES: Изолированные Swift Testing тесты во временной директории без сетевых вызовов и системного Keychain.
// CONTEXT: Гарантирует отсутствие дублей инструментов в MCPProgressiveDisclosureCompiler и корректность RuntimeMCPManagementService+Settings.

import Domain
import EngineRuntime
import EngineSandbox
import Foundation
import Testing

@Suite("EngineRuntime — MCP Global/Project Separation & Override")
struct MCPSettingsSeparationAndOverrideTests {
    private actor StubMCPSessionPool: MCPSessionPooling {
        var syncedServersHistory: [[HarnessEntityDescriptor]] = []
        var checkedServerIDs: [String] = []
        var snapshots: [String: MCPServerSessionSnapshot] = [:]

        func updateActiveRoots(_: [URL]) {}

        func synchronizeCatalog(
            servers: [HarnessEntityDescriptor],
            workspaceAuthority _: WorkspaceAuthority?
        ) -> [String: MCPServerSessionSnapshot] {
            syncedServersHistory.append(servers)
            var next: [String: MCPServerSessionSnapshot] = [:]
            for server in servers {
                if case let .mcpServer(transport, envKeys) = server.payload {
                    next[server.id] = MCPServerSessionSnapshot(
                        serverID: server.id,
                        serverTitle: server.title,
                        scope: server.scope,
                        transport: transport,
                        requiredEnvKeys: envKeys,
                        status: .connected(toolsCount: 1, resourcesCount: 0, promptsCount: 0)
                    )
                }
            }
            snapshots = next
            return next
        }

        func connectOrCheckServer(
            server: HarnessEntityDescriptor,
            workspaceAuthority _: WorkspaceAuthority?
        ) -> MCPServerSessionSnapshot {
            checkedServerIDs.append(server.id)
            let transport: HarnessMCPTransportKind = if case let .mcpServer(t, _) = server.payload {
                t
            } else {
                .streamableHTTP(url: "http://127.0.0.1:8787/mcp")
            }
            let snap = MCPServerSessionSnapshot(
                serverID: server.id,
                serverTitle: server.title,
                scope: server.scope,
                transport: transport,
                status: .connected(toolsCount: 1, resourcesCount: 0, promptsCount: 0)
            )
            snapshots[server.id] = snap
            return snap
        }

        func disconnectServer(serverID: String) {
            snapshots.removeValue(forKey: serverID)
        }

        func currentSnapshots() -> [String: MCPServerSessionSnapshot] {
            snapshots
        }

        func callTool(
            serverID _: String,
            toolName _: String,
            argumentsJSON _: String,
            workspaceRootPath _: String?
        ) throws -> AgentToolExecutionOutput {
            AgentToolExecutionOutput(content: "ok", isError: false)
        }

        func readResource(
            serverID _: String,
            uri: String,
            workspaceRootPath _: String?
        ) throws -> MCPResourceReadPayload {
            MCPResourceReadPayload(uri: uri, suggestedFileName: "resource.txt", mimeType: nil, data: Data())
        }
    }

    private struct StubKeychainStore: MCPKeychainStoring {
        func saveServerSecret(_: String, serverID _: String, keyName _: String) throws {}
        func loadServerSecret(serverID _: String, keyName _: String) throws -> String? {
            nil
        }

        func deleteServerSecret(serverID _: String, keyName _: String) throws {}
    }

    @Test
    func `Компилятор инструментов дедуплицирует одинаковый serverTitle в пользу Local`() {
        let localTool = MCPDiscoveredToolDescriptor(
            serverID: "local:harness",
            serverTitle: "harness",
            toolName: "coop_search_memory",
            description: "Local search",
            inputSchemaJSON: "{}"
        )
        let globalTool = MCPDiscoveredToolDescriptor(
            serverID: "global:harness",
            serverTitle: "harness",
            toolName: "coop_search_memory",
            description: "Global search",
            inputSchemaJSON: "{}"
        )
        let localSnap = MCPServerSessionSnapshot(
            serverID: "local:harness",
            serverTitle: "harness",
            scope: .local,
            transport: .streamableHTTP(url: "http://127.0.0.1:9999/mcp"),
            status: .connected(toolsCount: 1, resourcesCount: 0, promptsCount: 0),
            discoveredTools: [localTool]
        )
        let globalSnap = MCPServerSessionSnapshot(
            serverID: "global:harness",
            serverTitle: "harness",
            scope: .global,
            transport: .streamableHTTP(url: "http://127.0.0.1:8787/mcp"),
            status: .connected(toolsCount: 1, resourcesCount: 0, promptsCount: 0),
            discoveredTools: [globalTool]
        )

        let compiler = MCPProgressiveDisclosureCompiler()
        let result = compiler.compileTools(
            from: [globalSnap, localSnap],
            boundServerNames: ["harness"],
            moduleKind: .execution,
            isExecutionModuleActive: true
        )

        #expect(result.tools.count == 1)
        #expect(result.tools.first?.description.contains("Local search") == true)
    }

    @Test
    func `loadProjectMCPSettings читает .mcp.json недоверенного проекта и находит перекрытый Global`() async throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appendingPathComponent("mcp-sep-\(UUID().uuidString)", isDirectory: true)
        let homeDir = tempRoot.appendingPathComponent("home", isDirectory: true)
        let projectDir = tempRoot.appendingPathComponent("project", isDirectory: true)
        defer { try? fm.removeItem(at: tempRoot) }

        try fm.createDirectory(
            at: homeDir.appendingPathComponent(".mcp-coop/config", isDirectory: true),
            withIntermediateDirectories: true
        )
        try fm.createDirectory(at: projectDir, withIntermediateDirectories: true)

        let globalJSON = #"{"mcpServers":{"harness":{"url":"http://127.0.0.1:8787/mcp"}}}"#
        try Data(globalJSON.utf8).write(to: homeDir.appendingPathComponent(".mcp-coop/config/mcp_config.json"))

        let localJSON = #"{"mcpServers":{"harness":{"url":"http://127.0.0.1:9999/mcp"}}}"#
        try Data(localJSON.utf8).write(to: projectDir.appendingPathComponent(".mcp.json"))

        let pool = StubMCPSessionPool()
        let artifactStore = SessionArtifactStore(
            sessionsRootURL: homeDir.appendingPathComponent(".mcp-coop/sessions", isDirectory: true)
        )
        let service = RuntimeMCPManagementService(
            sessionPool: pool,
            keychainStore: StubKeychainStore(),
            resourceAttacher: MCPResourceAttachmentService(sessionPool: pool, artifactStore: artifactStore),
            homeDirectoryURL: homeDir
        )

        let untrustedProject = ProjectResourceConfig(
            id: UUID(),
            name: "UntrustedDemo",
            rootDirectoryURL: projectDir,
            isTrusted: false
        )

        let projectSettings = await service.loadProjectMCPSettings(project: untrustedProject)
        #expect(projectSettings.localServers.count == 1)
        #expect(projectSettings.globalServers.count == 1)
        #expect(projectSettings.overriddenGlobalKeys == ["harness"])

        let globalOnly = await service.loadGlobalServersAndSnapshots()
        #expect(globalOnly.count == 1)
        #expect(globalOnly.first?.scope == HarnessScope.global)
    }

    @Test
    func `loadProjectMCPSettings обнаруживает локальные MCP из корневой plugins и mcp_config.json`() async throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appendingPathComponent("mcp-plug-\(UUID().uuidString)", isDirectory: true)
        let homeDir = tempRoot.appendingPathComponent("home", isDirectory: true)
        let projectDir = tempRoot.appendingPathComponent("project", isDirectory: true)
        let pluginDir = projectDir.appendingPathComponent("plugins/mcp-coop", isDirectory: true)
        defer { try? fm.removeItem(at: tempRoot) }

        try fm.createDirectory(
            at: homeDir.appendingPathComponent(".mcp-coop/config", isDirectory: true),
            withIntermediateDirectories: true
        )
        try fm.createDirectory(at: pluginDir, withIntermediateDirectories: true)

        let pluginMCPJSON = #"{"mcpServers":{"coop-plugin":{"url":"http://127.0.0.1:8788/mcp"}}}"#
        try Data(pluginMCPJSON.utf8).write(to: pluginDir.appendingPathComponent("mcp_config.json"))

        let rootMCPJSON = #"{"mcpServers":{"root-local":{"url":"http://127.0.0.1:8789/mcp"}}}"#
        try Data(rootMCPJSON.utf8).write(to: projectDir.appendingPathComponent("mcp_config.json"))

        let pool = StubMCPSessionPool()
        let artifactStore = SessionArtifactStore(
            sessionsRootURL: homeDir.appendingPathComponent(".mcp-coop/sessions", isDirectory: true)
        )
        let service = RuntimeMCPManagementService(
            sessionPool: pool,
            keychainStore: StubKeychainStore(),
            resourceAttacher: MCPResourceAttachmentService(sessionPool: pool, artifactStore: artifactStore),
            homeDirectoryURL: homeDir
        )

        let untrustedProject = ProjectResourceConfig(
            id: UUID(),
            name: "DynamicHarnessDemo",
            rootDirectoryURL: projectDir,
            isTrusted: false
        )

        let projectSettings = await service.loadProjectMCPSettings(project: untrustedProject)
        let titles = Set(projectSettings.localServers.map(\.title))
        #expect(titles.contains("coop-plugin"))
        #expect(titles.contains("root-local"))
        #expect(projectSettings.localServers.first(where: { $0.title == "coop-plugin" })?.pluginName == "mcp-coop")
    }

    @Test
    func `Дубликаты плагина сливаются в 1 локальный сервер и .mcp.json побеждает плагин`() async throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appendingPathComponent("mcp-merge-\(UUID().uuidString)", isDirectory: true)
        let homeDir = tempRoot.appendingPathComponent("home", isDirectory: true)
        let projectDir = tempRoot.appendingPathComponent("project", isDirectory: true)
        let rootPluginDir = projectDir.appendingPathComponent("plugins/mcp-coop", isDirectory: true)
        let hiddenPluginDir = projectDir.appendingPathComponent(".agents/plugins/mcp-coop", isDirectory: true)
        defer { try? fm.removeItem(at: tempRoot) }

        try fm.createDirectory(at: homeDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: rootPluginDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: hiddenPluginDir, withIntermediateDirectories: true)

        let pluginJSON = #"{"mcpServers":{"harness":{"url":"http://127.0.0.1:8787/mcp"}}}"#
        try Data(pluginJSON.utf8).write(to: rootPluginDir.appendingPathComponent("mcp_config.json"))
        try Data(pluginJSON.utf8).write(to: hiddenPluginDir.appendingPathComponent("mcp_config.json"))

        let pool = StubMCPSessionPool()
        let artifactStore = SessionArtifactStore(
            sessionsRootURL: homeDir.appendingPathComponent(".mcp-coop/sessions", isDirectory: true)
        )
        let service = RuntimeMCPManagementService(
            sessionPool: pool,
            keychainStore: StubKeychainStore(),
            resourceAttacher: MCPResourceAttachmentService(sessionPool: pool, artifactStore: artifactStore),
            homeDirectoryURL: homeDir
        )
        let project = ProjectResourceConfig(
            id: UUID(),
            name: "MergeDemo",
            rootDirectoryURL: projectDir,
            isTrusted: true
        )

        let initial = await service.loadProjectMCPSettings(project: project)
        #expect(initial.localServers.count == 1)
        #expect(initial.localServers.first?.pluginName == "mcp-coop")

        let overrideJSON = #"{"mcpServers":{"harness":{"url":"http://127.0.0.1:9999/mcp"}}}"#
        try Data(overrideJSON.utf8).write(to: projectDir.appendingPathComponent(".mcp.json"))

        let overridden = await service.loadProjectMCPSettings(project: project)
        #expect(overridden.localServers.count == 1)
        #expect(overridden.localServers.first?.pluginName == nil)
        #expect(overridden.localServers.first?.sourceDisplayPath == ".mcp.json")
    }

    @Test
    func `checkProjectMCPServerHealth соблюдает Workspace Trust Gate`() async throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appendingPathComponent(
            "mcp-health-\(UUID().uuidString)",
            isDirectory: true
        )
        let homeDir = tempRoot.appendingPathComponent("home", isDirectory: true)
        let projectDir = tempRoot.appendingPathComponent("project", isDirectory: true)
        defer { try? fm.removeItem(at: tempRoot) }

        try fm.createDirectory(at: homeDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: projectDir, withIntermediateDirectories: true)
        let localJSON = #"{"mcpServers":{"harness":{"url":"http://127.0.0.1:8787/mcp"}}}"#
        try Data(localJSON.utf8).write(to: projectDir.appendingPathComponent(".mcp.json"))

        let pool = StubMCPSessionPool()
        let artifactStore = SessionArtifactStore(
            sessionsRootURL: homeDir.appendingPathComponent(".mcp-coop/sessions", isDirectory: true)
        )
        let service = RuntimeMCPManagementService(
            sessionPool: pool,
            keychainStore: StubKeychainStore(),
            resourceAttacher: MCPResourceAttachmentService(sessionPool: pool, artifactStore: artifactStore),
            homeDirectoryURL: homeDir
        )
        let serverID = HarnessEntityDescriptor.makeMCPServerID(scope: .local, serverKey: "harness")

        let untrusted = ProjectResourceConfig(
            id: UUID(),
            name: "Untrusted",
            rootDirectoryURL: projectDir,
            isTrusted: false
        )
        let blocked = await service.checkProjectMCPServerHealth(serverID: serverID, project: untrusted)
        #expect(blocked == nil)
        #expect(await pool.checkedServerIDs.isEmpty)

        let trusted = ProjectResourceConfig(
            id: untrusted.id,
            name: "Trusted",
            rootDirectoryURL: projectDir,
            isTrusted: true
        )
        let connected = await service.checkProjectMCPServerHealth(serverID: serverID, project: trusted)
        #expect(connected?.status.isConnected == true)
        #expect(await pool.checkedServerIDs == [serverID])
    }
}
