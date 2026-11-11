//
//  MCPRuntimeContracts.swift
//  MCP Coop: Agentic Factory
//  Domain/Contracts
//  Чистые доменные контракты пула живых MCP-сессий (MCPSessionPooling), хранилища секретов коннекторов в Keychain (MCPKeychainStoring), записи конфигов (MCPConnectorConfigWriting) и карантина ресурсов (SDD AC-1..AC-12 / Clean Architecture / DIP / Sendable)
//

import Foundation

// MARK: - Снимок состояния живого MCP-сервера в пуле (MCPServerSessionSnapshot)

/// Полный слепок состояния подключённого MCP-сервера: статус, инструменты, ресурсы и диагностика.
nonisolated public struct MCPServerSessionSnapshot: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let serverID: String
    public let serverTitle: String
    public let scope: HarnessScope
    public let transport: HarnessMCPTransportKind
    public let requiredEnvKeys: [String]
    public let status: MCPServerRuntimeStatus
    public let discoveredTools: [MCPDiscoveredToolDescriptor]
    public let discoveredResources: [MCPDiscoveredResourceDescriptor]
    public let recentStderrLines: [String]

    public var id: String { serverID }

    public init(
        serverID: String,
        serverTitle: String,
        scope: HarnessScope,
        transport: HarnessMCPTransportKind,
        requiredEnvKeys: [String] = [],
        status: MCPServerRuntimeStatus = .disconnected,
        discoveredTools: [MCPDiscoveredToolDescriptor] = [],
        discoveredResources: [MCPDiscoveredResourceDescriptor] = [],
        recentStderrLines: [String] = []
    ) {
        self.serverID = serverID
        self.serverTitle = serverTitle
        self.scope = scope
        self.transport = transport
        self.requiredEnvKeys = requiredEnvKeys
        self.status = status
        self.discoveredTools = discoveredTools
        self.discoveredResources = discoveredResources
        self.recentStderrLines = recentStderrLines
    }
}

// MARK: - Результат выполнения инструмента MCP и чтения ресурса (AgentToolExecutionOutput & MCPResourceReadPayload)

/// Детерминированный результат вызова инструмента MCP (`tools/call` — `AC-1`, `AC-5`).
nonisolated public struct AgentToolExecutionOutput: Codable, Sendable, Equatable, Hashable {
    public let content: String
    public let isError: Bool

    public init(content: String, isError: Bool = false) {
        self.content = content
        self.isError = isError
    }
}

/// Содержимое ресурса, прочитанного через `resources/read` от MCP-сервера (`AC-12`).
nonisolated public struct MCPResourceReadPayload: Sendable, Equatable, Hashable {
    public let serverID: String
    public let uri: String
    public let suggestedFileName: String
    public let mimeType: String?
    public let data: Data

    public init(
        serverID: String,
        uri: String,
        suggestedFileName: String,
        mimeType: String? = nil,
        data: Data
    ) {
        self.serverID = serverID
        self.uri = uri
        self.suggestedFileName = suggestedFileName
        self.mimeType = mimeType
        self.data = data
    }
}

// MARK: - Контракт безопасного хранения секретов и OAuth-токенов коннекторов в Keychain (AC-4)

/// Протокол хранения переменных окружения (`API_KEY`, `TOKEN`) и OAuth 2.1 токенов MCP-серверов в системном macOS Keychain (`100% DRY` с `MacOSKeychainService`).
nonisolated public protocol MCPKeychainStoring: Sendable {
    func saveServerSecret(_ secretValue: String, serverID: String, keyName: String) throws
    func loadServerSecret(serverID: String, keyName: String) throws -> String?
    func deleteServerSecret(serverID: String, keyName: String) throws
    func loadConfiguredSecrets(for serverID: String, keyNames: [String]) -> [String: String]
}

nonisolated public extension MCPKeychainStoring {
    func loadConfiguredSecrets(for serverID: String, keyNames: [String]) -> [String: String] {
        var resolved: [String: String] = [:]
        for key in keyNames {
            if let value = try? loadServerSecret(serverID: serverID, keyName: key),
               !value.isEmpty {
                resolved[key] = value
            }
        }
        return resolved
    }
}

// MARK: - Контракт записи и обновления mcp_config.json / .mcp.json (AC-10)

/// Черновик создания или обновления MCP-сервера / коннектора без сохранения открытых секретов на диск.
nonisolated public struct MCPServerConfigurationDraft: Sendable, Equatable, Hashable {
    public let serverKey: String
    public let scope: HarnessScope
    public let transport: HarnessMCPTransportKind
    public let envKeyNames: [String]

    public init(
        serverKey: String,
        scope: HarnessScope,
        transport: HarnessMCPTransportKind,
        envKeyNames: [String] = []
    ) {
        self.serverKey = serverKey
        self.scope = scope
        self.transport = transport
        self.envKeyNames = envKeyNames
    }
}

/// Протокол безопасного сохранения и удаления записей `mcpServers` в `~/.mcp-coop/config/mcp_config.json` или `<project>/.mcp.json` (`AC-10`).
nonisolated public protocol MCPConnectorConfigWriting: Sendable {
    func upsertServer(
        _ draft: MCPServerConfigurationDraft,
        workspaceRootURL: URL?,
        homeDirectoryURL: URL
    ) throws -> URL

    func removeServer(
        serverKey: String,
        scope: HarnessScope,
        workspaceRootURL: URL?,
        homeDirectoryURL: URL
    ) throws
}

// MARK: - Контракт пула живых клиентских сессий MCP (AC-1, AC-2, AC-7, AC-8)

/// Контракт управления живыми `MCP.Client` сессиями (`modelcontextprotocol/swift-sdk`), вызовом инструментов и чтением ресурсов.
nonisolated public protocol MCPSessionPooling: Sendable {
    /// Синхронизирует каталог обнаруженных в харнесе MCP-серверов и активный корень `MCP Roots`.
    func synchronizeCatalog(
        servers: [HarnessEntityDescriptor],
        workspaceAuthority: WorkspaceAuthority?
    ) async -> [String: MCPServerSessionSnapshot]

    /// Выполняет подключение (или проверку здоровья `Health Check`) конкретного MCP-сервера.
    func connectOrCheckServer(
        server: HarnessEntityDescriptor,
        workspaceAuthority: WorkspaceAuthority?
    ) async -> MCPServerSessionSnapshot

    /// Отключает сервер и освобождает дочерний процесс / сетевую сессию.
    func disconnectServer(serverID: String) async

    /// Возвращает актуальные снимки всех зарегистрированных MCP-серверов.
    func currentSnapshots() async -> [String: MCPServerSessionSnapshot]

    /// Вызывает инструмент `toolName` на сервере `serverID` с JSON-аргументами (`tools/call`).
    func callTool(
        serverID: String,
        toolName: String,
        argumentsJSON: String,
        workspaceAuthority: WorkspaceAuthority?
    ) async throws -> AgentToolExecutionOutput

    /// Читает содержимое ресурса `uri` с сервера `serverID` (`resources/read`).
    func readResource(
        serverID: String,
        uri: String,
        workspaceAuthority: WorkspaceAuthority?
    ) async throws -> MCPResourceReadPayload

    /// Обновляет `MCP Roots` при смене папки проекта, `Scratch` или `git worktree` (`notifications/roots/list_changed` — `AC-7`).
    func updateActiveRoots(_ roots: [URL]) async

    /// Регистрирует обработчик контролируемой эскалации (`Elicitation` / `Sampling` — `AC-9`).
    func setEscalationHandler(_ handler: (@Sendable (MCPUserEscalationRequest) async -> Bool)?) async

    /// Регистрирует провайдер локального сессионного loopback-прокси для дочерних `Stdio` MCP-серверов (`con-runtime-local-permissions AC-5, AC-7`).
    func setEgressProxyEndpointProvider(_ provider: (@Sendable () async -> SandboxEgressProxyEndpoint?)?) async
}

nonisolated public extension MCPSessionPooling {
    /// Обратно-совместимый no-op по умолчанию для изолированных тестовых дублёров `MCPSessionPooling`.
    func setEgressProxyEndpointProvider(_ provider: (@Sendable () async -> SandboxEgressProxyEndpoint?)?) async {}
}

// MARK: - Контракт прикрепления внешних ресурсов MCP в карантин сессии (AC-12)

/// Протокол сервиса безопасного чтения ресурса MCP (`resources/read`) и сохранения в карантин `SessionArtifactStoring` (`AC-12`).
nonisolated public protocol MCPResourceAttaching: Sendable {
    func attachResource(
        serverID: String,
        uri: String,
        sessionID: UUID,
        actorTag: AgentActorTag,
        workspaceAuthority: WorkspaceAuthority?
    ) async throws -> AgentArtifactItem
}
