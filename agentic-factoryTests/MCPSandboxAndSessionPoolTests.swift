//
//  MCPSandboxAndSessionPoolTests.swift
//  agentic-factoryTests
//  Core/Sandbox & Core/Runtime/MCP
//  Модульные и интеграционные SDD-тесты подсистемы песочницы Seatbelt, стерильного окружения, каналов подпроцессов и пула сессий MCP (AC-1..AC-4, AC-7)
//

import Foundation
import MCP
import Synchronization
import System
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("MCP Sandbox, Transport & Session Pool SDD Tests (AC-1..AC-4, AC-7)")
struct MCPSandboxAndSessionPoolTests {
    private static let testWorkspacePrefix = "mcpcoop-mcp-tests-"

    // MARK: - 1. SeatbeltProfileBuilder (AC-3, AC-5)

    @Test("AC-3: SeatbeltProfileBuilder supports workspaceReadOnly flag for .mcpStdioServer")
    func seatbeltProfileWorkspaceReadOnlyPolicy() {
        let builder = SeatbeltProfileBuilder()
        let workspaceURL = URL(fileURLWithPath: "/Users/developer/Projects/TestApp", isDirectory: true)
        let authority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: workspaceURL.path),
            rootDirectoryURL: workspaceURL
        )

        // Read-only профиль: разрешает только чтение файлов корня, не содержит allow file-write* для рабочей директории
        let roProfile = builder.buildProfile(
            for: authority,
            policy: .mcpStdioServer(allowedRoots: [workspaceURL], workspaceReadOnly: true, allowedOutboundHostnames: [])
        )
        #expect(roProfile.contains("(allow file-read*"))
        #expect(!roProfile.contains("(allow file-write* (subpath \"/Users/developer/Projects/TestApp\"))"))

        // Read-write профиль: явно разрешает запись в корень проекта
        let rwProfile = builder.buildProfile(
            for: authority,
            policy: .mcpStdioServer(allowedRoots: [workspaceURL], workspaceReadOnly: false, allowedOutboundHostnames: [])
        )
        #expect(rwProfile.contains("(allow file-write* (subpath \"/Users/developer/Projects/TestApp\"))"))
    }

    @Test("AC-3: SeatbeltProfileBuilder enforces loopback-only network when allowedOutboundHostnames is empty vs allow network-outbound")
    func seatbeltProfileNetworkIsolation() {
        let builder = SeatbeltProfileBuilder()
        let workspaceURL = URL(fileURLWithPath: "/tmp/project", isDirectory: true)
        let authority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .scratch(sessionID: UUID()),
            rootDirectoryURL: workspaceURL
        )

        // Без внешних хостов: разрешены только локальные loopback-сокеты (127.0.0.1)
        let loopbackProfile = builder.buildProfile(
            for: authority,
            policy: .mcpStdioServer(allowedRoots: [workspaceURL], workspaceReadOnly: false, allowedOutboundHostnames: [])
        )
        #expect(!loopbackProfile.contains("(allow network-outbound)"))
        #expect(loopbackProfile.contains("(allow network-bind (local ip \"localhost:*\"))"))
        #expect(loopbackProfile.contains("(allow network-inbound (local ip \"localhost:*\"))"))

        // При указании разрешённых хостов: выдаётся директива (allow network-outbound)
        let outboundProfile = builder.buildProfile(
            for: authority,
            policy: .mcpStdioServer(allowedRoots: [workspaceURL], workspaceReadOnly: false, allowedOutboundHostnames: ["api.github.com"])
        )
        #expect(outboundProfile.contains("(allow network-outbound)"))
    }

    @Test("AC-3: SeatbeltProfileBuilder blocks sensitive credential directories (~/.ssh, ~/.aws, ~/.gnupg)")
    func seatbeltProfileBlocksSensitiveDirectories() {
        let builder = SeatbeltProfileBuilder()
        let workspaceURL = URL(fileURLWithPath: "/tmp/project", isDirectory: true)
        let authority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .scratch(sessionID: UUID()),
            rootDirectoryURL: workspaceURL
        )

        let profile = builder.buildProfile(
            for: authority,
            policy: .mcpStdioServer(allowedRoots: [workspaceURL])
        )

        // Проверяем обязательные запреты на чтение и запись секретов хоста
        #expect(profile.contains("/.ssh\"))"))
        #expect(profile.contains("/.aws\"))"))
        #expect(profile.contains("/.gnupg\"))"))
    }

    // MARK: - 2. CleanEnvironmentBuilder (AC-4, AC-6)

    @Test("AC-4 & AC-6: CleanEnvironmentBuilder injects scoped MCP secrets and maintains sterile PATH/HOME/LANG")
    func cleanEnvironmentScopedSecretsAndSterileIsolation() {
        let builder = CleanEnvironmentBuilder()
        let workspaceURL = URL(fileURLWithPath: "/tmp/mcp-test-workspace", isDirectory: true)
        let authority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .scratch(sessionID: UUID()),
            rootDirectoryURL: workspaceURL
        )

        let env = builder.buildEnvironment(
            for: authority,
            additionalEnvironment: [
                "ANTHROPIC_API_KEY": "sk-leaked-key",
                "ALLOWED_FLAG": "custom_value"
            ],
            scopedServerSecretsByServer: [
                "github": ["GITHUB_TOKEN": "ghp_secret123"]
            ]
        )

        // Секрет MCP-сервера успешно передан
        #expect(env["GITHUB_TOKEN"] == "ghp_secret123")
        // Попытка утечки секрета хоста через additionalEnvironment заблокирована
        #expect(env["ANTHROPIC_API_KEY"] == nil)
        // Безопасный кастомный флаг передан
        #expect(env["ALLOWED_FLAG"] == "custom_value")
        // Системные переменные стерильны
        #expect(env[SandboxTokens.envKeyPath] == SandboxTokens.defaultSafePathValue)
        #expect(env[SandboxTokens.envKeyLang] == SandboxTokens.defaultLocaleValue)
        #expect(env[SandboxTokens.envKeyHome] == "\(workspaceURL.path)/\(SandboxTokens.sandboxHomeSubfolderName)")
    }

    @Test("AC-4: CleanEnvironmentBuilder resolves placeholders in string templates")
    func cleanEnvironmentPlaceholderResolution() {
        let template = "Bearer ${GITHUB_TOKEN} with url=${API_URL}"
        let secrets = [
            "GITHUB_TOKEN": "ghp_secret123",
            "API_URL": "https://api.github.com"
        ]
        let resolved = CleanEnvironmentBuilder.resolvePlaceholders(in: template, secrets: secrets)
        #expect(resolved == "Bearer ghp_secret123 with url=https://api.github.com")
    }

    // MARK: - 3. SandboxStreamingProcessChannel (AC-2, AC-3)

    @Test("AC-2 & AC-3: SandboxStreamingProcessChannel launches process, pipes stdout/stdin, captures stderr ring buffer, and terminates cleanly")
    func streamingProcessChannelExecutionAndTermination() async throws {
        let workspaceURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testWorkspacePrefix)
        defer { try? FileManager.default.removeItem(at: workspaceURL) }

        let sessionID = UUID()
        let authority = WorkspaceAuthority(
            sessionID: sessionID,
            mode: .scratch(sessionID: sessionID),
            rootDirectoryURL: workspaceURL
        )

        // Запускаем оболочку, пишущую в stdout и stderr
        let channel = try SandboxStreamingProcessChannel.launch(
            executablePath: "/bin/sh",
            arguments: ["-c", "echo 'hello_stdout'; echo 'diagnostic_error' >&2"],
            workingDirectoryURL: workspaceURL,
            authority: authority,
            allowedRoots: [workspaceURL]
        )

        // Ждём с ограниченным пуллингом записи в stderr даже при параллельной нагрузке CPU
        var stderrLines: [String] = []
        for _ in 0..<80 {
            stderrLines = channel.recentStderrLines()
            if stderrLines.contains(where: { $0.contains("diagnostic_error") }) {
                break
            }
            try? await Task.sleep(for: .milliseconds(25))
        }
        #expect(stderrLines.contains(where: { $0.contains("diagnostic_error") }))

        // Читаем stdout из переданного FileDescriptor
        let stdoutHandle = FileHandle(fileDescriptor: channel.stdoutReadDescriptor.rawValue, closeOnDealloc: false)
        let outputData = stdoutHandle.availableData
        let outputString = String(data: outputData, encoding: .utf8) ?? ""
        #expect(outputString.contains("hello_stdout"))

        // Корректное завершение процесса
        await channel.terminate()
        #expect(!channel.isRunning)
    }

    // MARK: - 4. MCPKeychainTokenStorage & InMemoryKeychainStore (AC-4)

    @Test("AC-4: MCPKeychainTokenStorage stores, loads and clears OAuthAccessToken with InMemoryKeychainStore")
    func keychainTokenStorageOAuthRoundTrip() throws {
        let memoryStore = InMemoryKeychainStore()
        let serverID = "github-mcp-server"
        let storage = MCPKeychainTokenStorage(serverID: serverID, keychain: memoryStore)

        // Сохранение и извлечение сырого секрета сервера
        try memoryStore.saveServerSecret("sk-raw-token", serverID: serverID, keyName: "API_KEY")
        let loadedSecret = try memoryStore.loadServerSecret(serverID: serverID, keyName: "API_KEY")
        #expect(loadedSecret == "sk-raw-token")

        // Сохранение OAuthAccessToken в JSON
        let token = OAuthAccessToken(
            value: "access_token_abc_123",
            tokenType: "Bearer",
            expiresAt: Date().addingTimeInterval(3600),
            scopes: ["repo", "read:user"],
            authorizationServer: URL(string: "https://github.com/login/oauth"),
            refreshToken: "refresh_token_xyz_789",
            clientID: "client-id-001"
        )
        storage.save(token)

        let loadedToken = storage.load()
        #expect(loadedToken != nil)
        #expect(loadedToken?.value == "access_token_abc_123")
        #expect(loadedToken?.tokenType == "Bearer")
        #expect(loadedToken?.scopes == ["repo", "read:user"])
        #expect(loadedToken?.refreshToken == "refresh_token_xyz_789")
        #expect(loadedToken?.clientID == "client-id-001")

        // Очистка OAuth токена
        storage.clear()
        #expect(storage.load() == nil)

        // Удаление сырого секрета
        try memoryStore.deleteServerSecret(serverID: serverID, keyName: "API_KEY")
        #expect(try memoryStore.loadServerSecret(serverID: serverID, keyName: "API_KEY") == nil)
    }

    // MARK: - 5. MCPSessionPool Lifecycle & Diagnostics (AC-1, AC-7)

    @Test("AC-1: MCPSessionPool initial state is empty, transitions invalid executable to error status, and disconnectAll clears state")
    func sessionPoolLifecycleAndErrorDiagnostics() async {
        let memoryStore = InMemoryKeychainStore()
        let pool = MCPSessionPool(keychain: memoryStore)

        // Начальное состояние пусто
        let initialSnapshots = await pool.currentSnapshots()
        #expect(initialSnapshots.isEmpty)

        // Попытка подключения сервера с несуществующим бинарником
        let invalidServer = HarnessEntityDescriptor(
            id: "invalid-server-spec",
            kind: .mcpServer,
            scope: .global,
            title: "Invalid Binary Server",
            sourceDisplayPath: "config.json",
            canonicalFilePath: "/nonexistent/config.json",
            payload: .mcpServer(
                transport: .stdio(command: "/nonexistent/bin/server", args: []),
                envKeys: []
            )
        )

        let workspaceURL = URL(fileURLWithPath: "/tmp", isDirectory: true)
        let authority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .scratch(sessionID: UUID()),
            rootDirectoryURL: workspaceURL
        )

        let snapshot = await pool.connectOrCheckServer(server: invalidServer, workspaceAuthority: authority)
        #expect(snapshot.status.isFailed)
        #expect(snapshot.status.errorMessage != nil)

        // Снимок сохранён в пуле
        let snapshotsAfterError = await pool.currentSnapshots()
        #expect(snapshotsAfterError.count == 1)
        #expect(snapshotsAfterError["invalid-server-spec"]?.status.isFailed == true)

        // disconnectAll очищает снимки
        await pool.disconnectAll()
        let snapshotsAfterClear = await pool.currentSnapshots()
        #expect(snapshotsAfterClear.isEmpty)
    }

    @Test("AC-1 & AC-7: MCPSessionPool roots synchronization and escalation handler registration")
    func sessionPoolRootsAndEscalationHandling() async {
        let memoryStore = InMemoryKeychainStore()
        let pool = MCPSessionPool(keychain: memoryStore)

        // Проверка обновления активных корней MCP Roots
        let testRoots = [
            URL(fileURLWithPath: "/Users/developer/Projects/ProjectA"),
            URL(fileURLWithPath: "/Users/developer/Projects/ProjectB")
        ]
        await pool.updateActiveRoots(testRoots)
        let currentRoots = await pool.currentRoots()
        #expect(currentRoots.count == 2)
        #expect(currentRoots == testRoots)

        // Регистрация обработчика контролируемой эскалации
        let escalationExpectation = Mutex<Bool>(false)
        await pool.setEscalationHandler { request in
            escalationExpectation.withLock { $0 = true }
            return true
        }
        #expect(escalationExpectation.withLock { !$0 })
    }

    @Test(
        "AC-1, AC-2 & AC-4: MCPSessionPool transitions from .authRequired to .connected, performs live sandboxed Stdio JSON-RPC round-trip, and enforces handshake timeout",
        .timeLimit(.minutes(1))
    )
    func sessionPoolAuthRequiredAndLiveMockStdioJSONRPCRoundTrip() async throws {
        let workspaceURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testWorkspacePrefix)
        defer { try? FileManager.default.removeItem(at: workspaceURL) }

        // Создаём локальный mock JSON-RPC респондер на чистых встроенных операциях /bin/sh (без внешних сабпроцессов и буферизации)
        let scriptURL = workspaceURL.appendingPathComponent("mock_mcp_stdio.sh")
        let scriptContent = #"""
        #!/bin/sh
        echo "mock_stdio_stderr_diagnostic" >&2
        while IFS= read -r line; do
            after_id=${line#*'"id":'}
            req_id=${after_id%%,*}
            req_id=${req_id%%"}"*}
            case "$line" in
                *'"method":"initialize"'*|*'"method": "initialize"'*)
                    printf '{"jsonrpc":"2.0","id":%s,"result":{"protocolVersion":"2025-03-26","capabilities":{"tools":{},"resources":{}},"serverInfo":{"name":"MockStdioMCP","version":"1.0.0"}}}\n' "$req_id"
                    ;;
                *tools*list*)
                    printf '{"jsonrpc":"2.0","id":%s,"result":{"tools":[{"name":"inspect_repo","description":"Read repository summary","inputSchema":{"type":"object","properties":{"repo":{"type":"string"}},"required":["repo"]},"annotations":{"readOnlyHint":true,"destructiveHint":false}}]}}\n' "$req_id"
                    ;;
                *resources*list*)
                    printf '{"jsonrpc":"2.0","id":%s,"result":{"resources":[{"uri":"memo://architecture","name":"Architecture Memo","description":"Core GoT summary","mimeType":"text/plain"}]}}\n' "$req_id"
                    ;;
                *tools*call*)
                    printf '{"jsonrpc":"2.0","id":%s,"result":{"content":[{"type":"text","text":"Repo status: clean (%s)"}],"isError":false}}\n' "$req_id" "$SCOPED_TOKEN"
                    ;;
                *resources*read*)
                    printf '{"jsonrpc":"2.0","id":%s,"result":{"contents":[{"uri":"memo://architecture","mimeType":"text/plain","text":"# Architecture Memo Content"}]}}\n' "$req_id"
                    ;;
            esac
        done
        """#
        try Data(scriptContent.utf8).write(to: scriptURL, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)

        let memoryStore = InMemoryKeychainStore()
        let pool = MCPSessionPool(
            keychain: memoryStore,
            handshakeTimeoutMilliseconds: 3_000,
            toolCallTimeoutMilliseconds: 3_000
        )
        let sessionID = UUID()
        let authority = WorkspaceAuthority(
            sessionID: sessionID,
            mode: .scratch(sessionID: sessionID),
            rootDirectoryURL: workspaceURL
        )
        let serverDescriptor = HarnessEntityDescriptor(
            id: "mock-stdio-server",
            kind: .mcpServer,
            scope: .local,
            title: "mock-stdio",
            sourceDisplayPath: ".mcp.json",
            canonicalFilePath: workspaceURL.appendingPathComponent(".mcp.json").path,
            payload: .mcpServer(
                transport: .stdio(command: "/bin/sh", args: [scriptURL.path]),
                envKeys: ["SCOPED_TOKEN"]
            )
        )

        // 1. При отсутствии секрета в Keychain пул обязан вернуть .authRequired без запуска процесса
        let authRequiredSnapshot = await pool.connectOrCheckServer(
            server: serverDescriptor,
            workspaceAuthority: authority
        )
        #expect(authRequiredSnapshot.status.requiresAuthentication)

        // 2. Сохраняем секрет в InMemoryKeychainStore и переподключаем сервер
        try memoryStore.saveServerSecret("token_verified_777", serverID: serverDescriptor.id, keyName: "SCOPED_TOKEN")
        let connectedSnapshot = await pool.connectOrCheckServer(
            server: serverDescriptor,
            workspaceAuthority: authority
        )
        #expect(connectedSnapshot.status == MCPServerRuntimeStatus.connected(toolsCount: 1, resourcesCount: 1, promptsCount: 0))
        #expect(connectedSnapshot.discoveredTools.count == 1)
        #expect(connectedSnapshot.discoveredTools.first?.toolName == "inspect_repo")
        #expect(connectedSnapshot.discoveredTools.first?.annotations.readOnlyHint == true)
        #expect(connectedSnapshot.discoveredResources.count == 1)
        #expect(connectedSnapshot.discoveredResources.first?.uri == "memo://architecture")
        #expect(connectedSnapshot.recentStderrLines.contains(where: { $0.contains("mock_stdio_stderr_diagnostic") }))

        // 3. Вызов инструмента через живую сессию подтверждает проброс секрета в стерильное окружение
        let toolOutput = try await pool.callTool(
            serverID: serverDescriptor.id,
            toolName: "inspect_repo",
            argumentsJSON: #"{"repo":"agentic-factory"}"#,
            workspaceAuthority: authority
        )
        #expect(!toolOutput.isError)
        #expect(toolOutput.content == "Repo status: clean (token_verified_777)")

        // 4. Чтение ресурса через живую сессию
        let resourcePayload = try await pool.readResource(
            serverID: serverDescriptor.id,
            uri: "memo://architecture",
            workspaceAuthority: authority
        )
        #expect(resourcePayload.suggestedFileName == "architecture")
        #expect(String(data: resourcePayload.data, encoding: .utf8) == "# Architecture Memo Content")

        // 5. Проверка принудительного прерывания по таймауту (Bounded Handshake Timeout) при зависшем процессе
        let fastTimeoutPool = MCPSessionPool(
            keychain: memoryStore,
            handshakeTimeoutMilliseconds: 250,
            toolCallTimeoutMilliseconds: 250
        )
        let hangingDescriptor = HarnessEntityDescriptor(
            id: "hanging-stdio-server",
            kind: .mcpServer,
            scope: .local,
            title: "hanging-stdio",
            sourceDisplayPath: ".mcp.json",
            canonicalFilePath: workspaceURL.appendingPathComponent(".mcp.json").path,
            payload: .mcpServer(
                transport: .stdio(command: "/bin/sh", args: ["-c", "while IFS= read -r _; do :; done"]),
                envKeys: []
            )
        )
        let timeoutSnapshot = await fastTimeoutPool.connectOrCheckServer(
            server: hangingDescriptor,
            workspaceAuthority: authority
        )
        #expect(timeoutSnapshot.status.isFailed)
        #expect(timeoutSnapshot.status.errorMessage?.contains("timed out") == true)

        await fastTimeoutPool.disconnectAll()
        await pool.disconnectAll()
    }

    @Test("AC-4: MCPHTTPTransportFactory creates HTTPClientTransport for OAuth 2.1, static Bearer token, and unauthenticated endpoints")
    func httpTransportFactoryConfigurations() async throws {
        let memoryStore = InMemoryKeychainStore()
        let endpoint = try #require(URL(string: "https://mcp.example.com/mcp"))

        // 1. Ветка с конфигурацией OAuth 2.1 + PKCE
        let oauthConfig = MCPOAuthConfiguration(
            authorizationEndpoint: "https://mcp.example.com/oauth/authorize",
            tokenEndpoint: "https://mcp.example.com/oauth/token",
            clientID: "client-123"
        )
        let oauthTransport = MCPHTTPTransportFactory.makeTransport(
            endpoint: endpoint,
            serverID: "oauth-server",
            keychain: memoryStore,
            oauthConfig: oauthConfig
        )
        #expect(await oauthTransport.endpoint == endpoint)

        // 2. Ветка со статическим Bearer-токеном из Keychain
        try memoryStore.saveServerSecret("static_bearer_xyz", serverID: "bearer-server", keyName: "API_TOKEN")
        let bearerTransport = MCPHTTPTransportFactory.makeTransport(
            endpoint: endpoint,
            serverID: "bearer-server",
            keychain: memoryStore,
            requiredEnvKeys: ["API_TOKEN"]
        )
        #expect(await bearerTransport.endpoint == endpoint)

        // 3. Ветка без авторизации
        let openTransport = MCPHTTPTransportFactory.makeTransport(
            endpoint: endpoint,
            serverID: "open-server",
            keychain: memoryStore
        )
        #expect(await openTransport.endpoint == endpoint)
    }
}
