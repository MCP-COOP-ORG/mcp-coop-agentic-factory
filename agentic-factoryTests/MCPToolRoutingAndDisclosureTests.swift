//
//  MCPToolRoutingAndDisclosureTests.swift
//  agentic-factoryTests
//  Core/Runtime/MCP
//  Модульные и интеграционные SDD-тесты маршрутизации инструментов MCP, прогрессивного раскрытия, каталога пресетов, экранирования секретов и когнитивной безопасности (AC-4, AC-5, AC-6, AC-8, AC-10, AC-12 / Zero Magic Tokens)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("MCP Tool Routing, Progressive Disclosure, and Adapter Ecosystem Tests (AC-4, AC-5, AC-6, AC-8, AC-10, AC-12)", .serialized)
struct MCPToolRoutingAndDisclosureTests {
    private static let testTempPrefix = "mcpcoop-mcp-tests-"
    private static let testSessionID = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!

    // MARK: - Тестовые моки сессионного пула и хранилища артефактов

    private struct MockMCPSessionPool: MCPSessionPooling, Sendable {
        let snapshots: [String: MCPServerSessionSnapshot]

        init(snapshots: [String: MCPServerSessionSnapshot] = [:]) {
            self.snapshots = snapshots
        }

        func synchronizeCatalog(
            servers: [HarnessEntityDescriptor],
            workspaceAuthority: WorkspaceAuthority?
        ) async -> [String: MCPServerSessionSnapshot] {
            snapshots
        }

        func connectOrCheckServer(
            server: HarnessEntityDescriptor,
            workspaceAuthority: WorkspaceAuthority?
        ) async -> MCPServerSessionSnapshot {
            snapshots[server.id] ?? MCPServerSessionSnapshot(
                serverID: server.id,
                serverTitle: server.title,
                scope: server.scope,
                transport: .stdio(command: "echo", args: [])
            )
        }

        func disconnectServer(serverID: String) async {}

        func currentSnapshots() async -> [String: MCPServerSessionSnapshot] {
            snapshots
        }

        func callTool(
            serverID: String,
            toolName: String,
            argumentsJSON: String,
            workspaceAuthority: WorkspaceAuthority?
        ) async throws -> AgentToolExecutionOutput {
            AgentToolExecutionOutput(content: "Mock result for \(serverID):\(toolName)", isError: false)
        }

        func readResource(
            serverID: String,
            uri: String,
            workspaceAuthority: WorkspaceAuthority?
        ) async throws -> MCPResourceReadPayload {
            let sampleData = Data("sample resource content".utf8)
            return MCPResourceReadPayload(
                serverID: serverID,
                uri: uri,
                suggestedFileName: "users_schema.sql",
                mimeType: "text/plain",
                data: sampleData
            )
        }

        func updateActiveRoots(_ roots: [URL]) async {}
        func setEscalationHandler(_ handler: (@Sendable (MCPUserEscalationRequest) async -> Bool)?) async {}
    }

    // MARK: - Сценарий 1: Каталог пресетов коннекторов (AC-10)

    @Test("AC-10: Preset catalog contains all 8 presets, supports lookup via preset(id:), and populates descriptor fields accurately")
    func presetCatalogValidationAndDescriptorCreation() throws {
        let expectedPresetIDs = [
            "filesystem",
            "git",
            "fetch",
            "memory",
            "github",
            "postgres",
            "sqlite",
            "brave-search"
        ]

        // 1. Проверка наличия всех 8 требуемых пресетов и их корректных полей
        for presetID in expectedPresetIDs {
            let preset = MCPConnectorPresetCatalog.preset(id: presetID)
            #expect(preset != nil, "Preset with ID '\(presetID)' must exist in catalog")
            #expect(preset?.id == presetID)
            #expect(!(preset?.title.isEmpty ?? true))
            #expect(!(preset?.summary.isEmpty ?? true))
            #expect(!(preset?.symbolName.isEmpty ?? true))
        }

        // 2. Регистронезависимый поиск
        #expect(MCPConnectorPresetCatalog.preset(id: "GITHUB")?.id == "github")
        #expect(MCPConnectorPresetCatalog.preset(id: "Postgres")?.id == "postgres")
        #expect(MCPConnectorPresetCatalog.preset(id: "Unknown-ID") == nil)

        // 3. Генерация дескриптора сущности харнеса через makeDescriptor
        let filesystemPreset = try #require(MCPConnectorPresetCatalog.preset(id: "filesystem"))
        let customWorkingDir = "/Users/developer/Projects/TargetApp"
        let fsDescriptor = MCPConnectorPresetCatalog.makeDescriptor(
            from: filesystemPreset,
            scope: .local,
            workingDirectoryPath: customWorkingDir
        )

        #expect(fsDescriptor.title == "filesystem")
        #expect(fsDescriptor.scope == .local)
        #expect(fsDescriptor.kind == .mcpServer)

        if case let .mcpServer(transport, envKeys) = fsDescriptor.payload {
            #expect(envKeys.isEmpty)
            if case let .stdio(command, args) = transport {
                #expect(command == "npx")
                #expect(args.contains(customWorkingDir), "Working directory '.' should be substituted with provided path")
            } else {
                Issue.record("Expected stdio transport for filesystem preset")
            }
        } else {
            Issue.record("Expected mcpServer payload for filesystem preset")
        }

        let githubPreset = try #require(MCPConnectorPresetCatalog.preset(id: "github"))
        let ghDescriptor = MCPConnectorPresetCatalog.makeDescriptor(
            from: githubPreset,
            scope: .global
        )
        #expect(ghDescriptor.scope == .global)
        if case let .mcpServer(_, envKeys) = ghDescriptor.payload {
            #expect(envKeys.contains("GITHUB_PERSONAL_ACCESS_TOKEN"))
        } else {
            Issue.record("Expected mcpServer payload for github preset")
        }
    }

    // MARK: - Сценарий 2: Атомарная запись конфигурации, маскирование секретов и парсинг (AC-4, AC-9, AC-10)

    @Test("AC-4, AC-9, AC-10: HarnessMCPConfigWriter writes placeholders and never secrets, with round-trip parsing and removal")
    func harnessMCPConfigWriterAndParserRoundTrip() throws {
        let tempDirectory = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testTempPrefix)
        defer {
            try? FileManager.default.removeItem(at: tempDirectory)
        }

        let writer = HarnessMCPConfigWriter()
        let draft = MCPServerConfigurationDraft(
            serverKey: "github",
            scope: .local,
            transport: .stdio(command: "npx", args: ["-y", "@modelcontextprotocol/server-github"]),
            envKeyNames: ["GITHUB_TOKEN"]
        )

        // 1. Запись конфигурации в .mcp.json
        let targetConfigFileURL = try writer.upsertServer(
            draft,
            workspaceRootURL: tempDirectory,
            homeDirectoryURL: tempDirectory
        )
        #expect(FileManager.default.fileExists(atPath: targetConfigFileURL.path))

        // 2. Проверка содержимого файла на диске: плейсхолдер ${GITHUB_TOKEN} и отсутствие открытых секретов
        let rawJSONString = try String(contentsOf: targetConfigFileURL, encoding: .utf8)
        #expect(rawJSONString.contains("\"${GITHUB_TOKEN}\""), "Config on disk must contain placeholder syntax")
        #expect(!rawJSONString.contains("ghp_secret_plaintext_value"), "Plaintext secrets must NEVER be written to disk")

        // 3. Обратный парсинг через HarnessMCPConfigParser
        let parsedDescriptors = HarnessMCPConfigParser.parseConfigFile(at: targetConfigFileURL, scope: .local)
        #expect(parsedDescriptors.count == 1)
        let parsedServer = try #require(parsedDescriptors.first)
        #expect(parsedServer.title == "github")
        #expect(parsedServer.scope == .local)

        if case let .mcpServer(transport, envKeys) = parsedServer.payload {
            #expect(envKeys.contains("GITHUB_TOKEN"))
            if case let .stdio(cmd, args) = transport {
                #expect(cmd == "npx")
                #expect(args == ["-y", "@modelcontextprotocol/server-github"])
            } else {
                Issue.record("Expected stdio transport from parsed .mcp.json")
            }
        } else {
            Issue.record("Expected mcpServer payload")
        }

        // 4. Удаление сервера через removeServer
        try writer.removeServer(
            serverKey: "github",
            scope: .local,
            workspaceRootURL: tempDirectory,
            homeDirectoryURL: tempDirectory
        )

        let afterRemovalDescriptors = HarnessMCPConfigParser.parseConfigFile(at: targetConfigFileURL, scope: .local)
        #expect(afterRemovalDescriptors.isEmpty, "Server should be removed from configuration")

        let rawAfterRemoval = try String(contentsOf: targetConfigFileURL, encoding: .utf8)
        #expect(!rawAfterRemoval.contains("\"github\""), "Config should no longer contain removed server key")
    }

    // MARK: - Сценарий 3: Адаптер схем, неймспейсы и классификация профилей безопасности (AC-5, AC-6)

    @Test("AC-5, AC-6: MCPToolSchemaAdapter handles namespacing, parsing, and safety classification")
    func mcpToolSchemaAdapterNamespacingAndSafetyProfile() {
        let adapter = MCPToolSchemaAdapter()

        // 1. Формирование и парсинг имён с неймспейсом
        let namespaced = MCPToolSchemaAdapter.namespacedToolName(serverID: "github", toolName: "create_issue")
        #expect(namespaced == "mcp__github__create_issue")

        let parsed = MCPToolSchemaAdapter.parseNamespacedToolName("mcp__github__create_issue")
        #expect(parsed?.serverID == "github")
        #expect(parsed?.toolName == "create_issue")

        #expect(MCPToolSchemaAdapter.parseNamespacedToolName("read_file") == nil)
        #expect(MCPToolSchemaAdapter.parseNamespacedToolName("mcp__orphan") == nil)

        // 2. Классификация профилей безопасности (ToolAnnotations)
        let readOnlyProfile = MCPToolSchemaAdapter.classifySafetyProfile(readOnlyHint: true, destructiveHint: false)
        #expect(readOnlyProfile == .readOnlySafe)

        let destructiveProfile = MCPToolSchemaAdapter.classifySafetyProfile(readOnlyHint: false, destructiveHint: true)
        #expect(destructiveProfile == .destructive)

        let mutatingProfile = MCPToolSchemaAdapter.classifySafetyProfile(readOnlyHint: false, destructiveHint: false)
        #expect(mutatingProfile == .writeMutating)

        let conflictingProfile = MCPToolSchemaAdapter.classifySafetyProfile(readOnlyHint: true, destructiveHint: true)
        #expect(conflictingProfile == .destructive, "Destructive hint takes precedence over read-only")

        // 3. Конвертация дескриптора в AgentToolDefinition с бейджем в описании
        let descriptor = MCPDiscoveredToolDescriptor(
            serverID: "postgres",
            serverTitle: "PostgreSQL Inspector",
            toolName: "drop_table",
            description: "Drops an entire SQL table",
            inputSchemaJSON: #"{"type":"object","properties":{"table":{"type":"string","description":"Table name"}},"required":["table"]}"#,
            annotations: MCPToolAnnotationHints(readOnlyHint: false, destructiveHint: true)
        )

        let toolDef = adapter.convert(descriptor: descriptor)
        #expect(toolDef.name == "mcp__postgres__drop_table")
        #expect(toolDef.description.contains("[Destructive]"), "Destructive badge must be added to tool description")
        #expect(toolDef.requiredParameters == ["table"])
        #expect(toolDef.properties.count == 1)
        #expect(toolDef.properties.first?.name == "table")
    }

    // MARK: - Сценарий 4: Прогрессивное раскрытие (Eager vs Lazy) и когнитивный граф (AC-5, AC-6)

    @Test("AC-5, AC-6: Progressive disclosure Eager <= 20 vs Lazy > 20 and Cognitive Graph safety routing")
    func mcpProgressiveDisclosureAndCognitiveGraphSafety() {
        let compiler = MCPProgressiveDisclosureCompiler()

        // Подготовка 15 инструментов (<= 20, Eager)
        var eagerTools: [MCPDiscoveredToolDescriptor] = []
        for i in 1...15 {
            eagerTools.append(
                MCPDiscoveredToolDescriptor(
                    serverID: "server_a",
                    serverTitle: "Server A",
                    toolName: "tool_\(i)",
                    description: "Tool description \(i)",
                    annotations: .readOnlySafe
                )
            )
        }
        let eagerSnapshot = MCPServerSessionSnapshot(
            serverID: "server_a",
            serverTitle: "Server A",
            scope: .local,
            transport: .stdio(command: "echo", args: []),
            status: .connected(toolsCount: 15, resourcesCount: 0, promptsCount: 0),
            discoveredTools: eagerTools
        )

        // 1. Проверка Eager-режима: возвращаются все прямые схемы, XML-блок отсутствует
        let eagerResult = compiler.compileTools(
            from: [eagerSnapshot],
            boundServerNames: ["server_a"],
            moduleKind: .execution,
            isExecutionModuleActive: true
        )
        #expect(!eagerResult.isLazyMode)
        #expect(eagerResult.tools.count == 15)
        #expect(eagerResult.availableToolsXML == nil)

        // Подготовка 25 инструментов (> 20, Lazy)
        var lazyTools: [MCPDiscoveredToolDescriptor] = []
        for i in 1...25 {
            lazyTools.append(
                MCPDiscoveredToolDescriptor(
                    serverID: "server_b",
                    serverTitle: "Server B",
                    toolName: "heavy_tool_\(i)",
                    description: "Heavy tool description \(i)",
                    annotations: .readOnlySafe
                )
            )
        }
        let lazySnapshot = MCPServerSessionSnapshot(
            serverID: "server_b",
            serverTitle: "Server B",
            scope: .local,
            transport: .stdio(command: "echo", args: []),
            status: .connected(toolsCount: 25, resourcesCount: 0, promptsCount: 0),
            discoveredTools: lazyTools
        )

        // 2. Проверка Lazy-режима: подставляются мостовые инструменты и XML-каталог
        let lazyResult = compiler.compileTools(
            from: [lazySnapshot],
            boundServerNames: ["server_b"],
            moduleKind: .execution,
            isExecutionModuleActive: true
        )
        #expect(lazyResult.isLazyMode)
        #expect(lazyResult.tools.contains(where: { $0.name == MCPDomainTokens.lazyBridgeToolName }))
        #expect(lazyResult.tools.contains(where: { $0.name == MCPDomainTokens.searchToolsName }))
        let appendix = lazyResult.availableToolsXML ?? ""
        #expect(appendix.contains("<\(MCPDomainTokens.availableMCPToolsXMLTag)>"))
        #expect(appendix.contains("server_id=\"server_b\""))

        // 3. Проверка когнитивной безопасности узлов графа (AC-5)
        let mixedTools: [MCPDiscoveredToolDescriptor] = [
            MCPDiscoveredToolDescriptor(
                serverID: "github",
                serverTitle: "GitHub",
                toolName: "get_issue",
                description: "Get issue details",
                annotations: MCPToolAnnotationHints(readOnlyHint: true, destructiveHint: false)
            ),
            MCPDiscoveredToolDescriptor(
                serverID: "github",
                serverTitle: "GitHub",
                toolName: "delete_repo",
                description: "Delete repository",
                annotations: MCPToolAnnotationHints(readOnlyHint: false, destructiveHint: true)
            ),
            MCPDiscoveredToolDescriptor(
                serverID: "github",
                serverTitle: "GitHub",
                toolName: "create_branch",
                description: "Create new git branch",
                annotations: MCPToolAnnotationHints(readOnlyHint: false, destructiveHint: false)
            )
        ]
        let mixedSnapshot = MCPServerSessionSnapshot(
            serverID: "github",
            serverTitle: "GitHub",
            scope: .local,
            transport: .stdio(command: "echo", args: []),
            status: .connected(toolsCount: 3, resourcesCount: 0, promptsCount: 0),
            discoveredTools: mixedTools
        )

        // [DEC] узел полностью изолирован от инструментов
        let decResult = compiler.compileTools(
            from: [mixedSnapshot],
            boundServerNames: ["github"],
            moduleKind: .decision,
            isExecutionModuleActive: true
        )
        #expect(decResult.tools.isEmpty)
        #expect(decResult.availableToolsXML == nil)

        // [THK] при активном [EXC]: доступны ТОЛЬКО readOnlySafe инструменты
        let thkActiveExecResult = compiler.compileTools(
            from: [mixedSnapshot],
            boundServerNames: ["github"],
            moduleKind: .thinking,
            isExecutionModuleActive: true
        )
        #expect(thkActiveExecResult.tools.count == 1)
        #expect(thkActiveExecResult.tools.first?.name == "mcp__github__get_issue")

        // [THK] при неактивном [EXC] (Solo THK): доступны все инструменты
        let soloThkResult = compiler.compileTools(
            from: [mixedSnapshot],
            boundServerNames: ["github"],
            moduleKind: .thinking,
            isExecutionModuleActive: false
        )
        #expect(soloThkResult.tools.count == 3)

        // [EXC]: доступны все инструменты
        let excResult = compiler.compileTools(
            from: [mixedSnapshot],
            boundServerNames: ["github"],
            moduleKind: .execution,
            isExecutionModuleActive: true
        )
        #expect(excResult.tools.count == 3)

        // 4. Локальный поиск через executeSearchMCPTools
        let searchResults = compiler.executeSearchMCPTools(query: "issue", serverID: "github", in: [mixedSnapshot])
        #expect(searchResults.count == 1)
        #expect(searchResults.first?.toolName == "get_issue")

        let searchEmpty = compiler.executeSearchMCPTools(query: "nonexistent", serverID: "github", in: [mixedSnapshot])
        #expect(searchEmpty.isEmpty)
    }

    // MARK: - Сценарий 5: Парсинг MCP URI ресурсов и диспетчеризация исполнителя инструментов (AC-8, AC-12)

    @Test("AC-8, AC-12: Resource URI parsing and tool call executor canHandle routing")
    func mcpResourceAttachmentAndToolCallExecutorRouting() async throws {
        // 1. Парсинг канонических MCP URI через MCPResourceAttachmentService.parseMCPURI
        let validURI1 = "mcp://postgres/schema/users"
        let parsed1 = MCPResourceAttachmentService.parseMCPURI(validURI1)
        #expect(parsed1?.serverID == "postgres")
        #expect(parsed1?.resourceURI == "schema/users")

        let validURI2 = "mcp://github/repo/pulls/42"
        let parsed2 = MCPResourceAttachmentService.parseMCPURI(validURI2)
        #expect(parsed2?.serverID == "github")
        #expect(parsed2?.resourceURI == "repo/pulls/42")

        #expect(MCPResourceAttachmentService.parseMCPURI("https://example.com") == nil)
        #expect(MCPResourceAttachmentService.parseMCPURI("mcp://") == nil)
        #expect(MCPResourceAttachmentService.parseMCPURI("invalid_format") == nil)

        // 2. Интеграция MCPResourceAttachmentService с карантинным SessionArtifactStore
        let tempDir = try SandboxTestSupport.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let mockPool = MockMCPSessionPool()
        let artifactStore = SessionArtifactStore(sessionsRootURL: tempDir)
        let attachmentService = MCPResourceAttachmentService(sessionPool: mockPool, artifactStore: artifactStore)

        let artifact = try await attachmentService.attachResource(
            serverID: "postgres",
            uri: "schema/users",
            sessionID: Self.testSessionID,
            actorTag: .mainAgent
        )
        #expect(artifact.fileName == "users_schema.sql")
        #expect(artifact.byteCount > 0)

        // 3. Проверка распознавания инструментов в MCPToolCallExecutor.canHandle
        let executor = MCPToolCallExecutor(sessionPool: mockPool)

        #expect(executor.canHandle(toolName: "mcp__github__create_issue"))
        #expect(executor.canHandle(toolName: "mcp__postgres__query"))
        #expect(executor.canHandle(toolName: "call_mcp_tool"))
        #expect(executor.canHandle(toolName: "search_mcp_tools"))

        let searchOutput = await executor.execute(
            toolName: MCPDomainTokens.searchToolsName,
            argumentsJSON: #"{"query":"issue"}"#,
            moduleKind: .thinking,
            isExecutionModuleActive: true,
            workspaceAuthority: nil
        )
        #expect(!searchOutput.isError)
        #expect(searchOutput.content == "[]")

        // Базовые кодинг-инструменты НЕ должны перехватываться MCP-исполнителем
        #expect(!executor.canHandle(toolName: "read_file"))
        #expect(!executor.canHandle(toolName: "write_file"))
        #expect(!executor.canHandle(toolName: "edit_file"))
        #expect(!executor.canHandle(toolName: "search_codebase"))
        #expect(!executor.canHandle(toolName: "run_command"))
        #expect(!executor.canHandle(toolName: "query_context"))
    }

    // MARK: - Сценарий 6: Гейт [THK] vs [EXC] в MCPToolCallExecutor и конвейер хуков AgentToolDispatcher (AC-5, AC-8)

    private struct MockHookDispatcher: AgentHookDispatching, Sendable {
        let allowPreToolUse: Bool

        func dispatch(
            payload: AgentHookPayload,
            authority: WorkspaceAuthority,
            customHooks: [AgentHookDescriptor]
        ) async throws(SandboxExecutionError) -> [AgentHookDecision] {
            if payload.eventKind == .preToolUse && !allowPreToolUse {
                return [
                    AgentHookDecision(
                        hookID: "security-gate",
                        eventKind: .preToolUse,
                        verdict: .block,
                        reason: "Blocked by test PreToolUse policy",
                        emittedLogs: [
                            AgentRuntimeLogRecord(level: .warning, actorTag: payload.actorTag, message: "PreToolUse blocked")
                        ]
                    )
                ]
            }
            return [
                AgentHookDecision(
                    hookID: "audit-hook",
                    eventKind: payload.eventKind,
                    verdict: .allow,
                    emittedLogs: [
                        AgentRuntimeLogRecord(level: .info, actorTag: payload.actorTag, message: "Hook \(payload.eventKind.rawValue) passed")
                    ]
                )
            ]
        }
    }

    @Test("AC-5 & AC-8: MCPToolCallExecutor enforces [THK] read-only gate and executes mutating/lazy tools in [EXC]")
    func mcpToolCallExecutorThinkingGateAndLazyBridgeExecution() async {
        let githubSnapshot = MCPServerSessionSnapshot(
            serverID: "github",
            serverTitle: "GitHub",
            scope: .local,
            transport: .stdio(command: "echo", args: []),
            status: .connected(toolsCount: 2, resourcesCount: 0, promptsCount: 0),
            discoveredTools: [
                MCPDiscoveredToolDescriptor(
                    serverID: "github",
                    serverTitle: "GitHub",
                    toolName: "get_issue",
                    description: "Read issue",
                    annotations: MCPToolAnnotationHints(readOnlyHint: true, destructiveHint: false)
                ),
                MCPDiscoveredToolDescriptor(
                    serverID: "github",
                    serverTitle: "GitHub",
                    toolName: "delete_repo",
                    description: "Delete repository",
                    annotations: MCPToolAnnotationHints(readOnlyHint: false, destructiveHint: true)
                )
            ]
        )
        let pool = MockMCPSessionPool(snapshots: ["github": githubSnapshot])
        let executor = MCPToolCallExecutor(sessionPool: pool)

        // 1. В узле [THK] при активном [EXC] read-only инструмент разрешён
        let readOnlyThk = await executor.execute(
            toolName: "mcp__github__get_issue",
            argumentsJSON: #"{"issue_number":42}"#,
            moduleKind: .thinking,
            isExecutionModuleActive: true,
            workspaceAuthority: nil
        )
        #expect(!readOnlyThk.isError)
        #expect(readOnlyThk.content == "Mock result for github:get_issue")

        // 2. В узле [THK] при активном [EXC] мутирующий/деструктивный инструмент блокируется гейтом
        let destructiveThk = await executor.execute(
            toolName: "mcp__github__delete_repo",
            argumentsJSON: #"{"repo":"agentic-factory"}"#,
            moduleKind: .thinking,
            isExecutionModuleActive: true,
            workspaceAuthority: nil
        )
        #expect(destructiveThk.isError)
        #expect(destructiveThk.content.contains("blocked in [THK]"))

        // 3. В узле [EXC] мутирующий инструмент выполняется успешно
        let destructiveExc = await executor.execute(
            toolName: "mcp__github__delete_repo",
            argumentsJSON: #"{"repo":"agentic-factory"}"#,
            moduleKind: .execution,
            isExecutionModuleActive: true,
            workspaceAuthority: nil
        )
        #expect(!destructiveExc.isError)
        #expect(destructiveExc.content == "Mock result for github:delete_repo")

        // 4. Ленивый мост call_mcp_tool также блокирует мутацию в [THK] и разрешает в [EXC]
        let lazyBlockedThk = await executor.execute(
            toolName: MCPDomainTokens.lazyBridgeToolName,
            argumentsJSON: #"{"server_id":"github","tool_name":"delete_repo","arguments":{"repo":"test"}}"#,
            moduleKind: .thinking,
            isExecutionModuleActive: true,
            workspaceAuthority: nil
        )
        #expect(lazyBlockedThk.isError)

        let lazyAllowedExc = await executor.execute(
            toolName: MCPDomainTokens.lazyBridgeToolName,
            argumentsJSON: #"{"server_id":"github","tool_name":"delete_repo","arguments":{"repo":"test"}}"#,
            moduleKind: .execution,
            isExecutionModuleActive: true,
            workspaceAuthority: nil
        )
        #expect(!lazyAllowedExc.isError)
        #expect(lazyAllowedExc.content == "Mock result for github:delete_repo")
    }

    @Test("AC-8: AgentToolDispatcher routes MCP tools through PreToolUse and PostToolUse hooks and summarizes call_mcp_tool")
    func agentToolDispatcherMCPHookPipeline() async throws {
        let tempDir = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testTempPrefix)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let authority = WorkspaceAuthority(
            sessionID: Self.testSessionID,
            mode: .scratch(sessionID: Self.testSessionID),
            rootDirectoryURL: tempDir
        )
        let context = AgentToolExecutionContext(
            sessionID: Self.testSessionID,
            actorTag: .mainAgent,
            workspaceAuthority: authority,
            activeModuleKind: .execution,
            isExecutionModuleActive: true
        )
        let githubSnapshot = MCPServerSessionSnapshot(
            serverID: "github",
            serverTitle: "GitHub",
            scope: .local,
            transport: .stdio(command: "echo", args: []),
            status: .connected(toolsCount: 1, resourcesCount: 0, promptsCount: 0),
            discoveredTools: [
                MCPDiscoveredToolDescriptor(
                    serverID: "github",
                    serverTitle: "GitHub",
                    toolName: "get_issue",
                    description: "Read issue",
                    annotations: MCPToolAnnotationHints(readOnlyHint: true, destructiveHint: false)
                )
            ]
        )
        let pool = MockMCPSessionPool(snapshots: ["github": githubSnapshot])
        let mcpExecutor = MCPToolCallExecutor(sessionPool: pool)

        // 1. Сценарий разрешённого вызова через PreToolUse + PostToolUse
        let allowingDispatcher = AgentToolDispatcher(
            executors: [],
            hookDispatcher: MockHookDispatcher(allowPreToolUse: true),
            mcpToolExecutor: mcpExecutor
        )
        let lazyCall = AgentToolCall(
            id: "call-lazy-1",
            toolName: MCPDomainTokens.lazyBridgeToolName,
            argumentsJSON: #"{"server_id":"github","tool_name":"get_issue","arguments":{"number":1}}"#
        )
        #expect(allowingDispatcher.summarizeArguments(for: lazyCall) == "github:get_issue")

        let allowedOutcome = await allowingDispatcher.dispatch(call: lazyCall, context: context)
        #expect(!allowedOutcome.result.isError)
        #expect(allowedOutcome.result.content == "Mock result for github:get_issue")
        #expect(allowedOutcome.argumentSummary == "github:get_issue")
        #expect(allowedOutcome.emittedLogs.contains(where: { $0.message.contains("Hook pre_tool_use passed") }))
        #expect(allowedOutcome.emittedLogs.contains(where: { $0.message.contains("Hook post_tool_use passed") }))

        // 2. Сценарий блокировки вызова хуком PreToolUse
        let blockingDispatcher = AgentToolDispatcher(
            executors: [],
            hookDispatcher: MockHookDispatcher(allowPreToolUse: false),
            mcpToolExecutor: mcpExecutor
        )
        let blockedOutcome = await blockingDispatcher.dispatch(call: lazyCall, context: context)
        #expect(blockedOutcome.result.isError)
        #expect(blockedOutcome.result.content.contains("Tool execution blocked by PreToolUse hook"))
    }
}
