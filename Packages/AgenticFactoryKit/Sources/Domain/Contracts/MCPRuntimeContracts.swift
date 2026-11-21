// ABOUTME: Domain/Contracts/MCPRuntimeContracts.swift
// ROLE: Чистые контракты пула MCP-сессий, хранилища секретов Keychain, записи конфигов и чтения ресурсов.
// BOUNDARIES: Запрещены сетевой стек JSON-RPC, процессы stdio, прямое обращение к Security.framework.
// CONTEXT: .context/entities/modules/mod-domain.md

package import Foundation

// MARK: - Содержимое прочитанного ресурса MCP

/// Содержимое ресурса, прочитанного через `resources/read` от MCP-сервера.
// periphery:ignore
package struct MCPResourceReadPayload: Sendable, Equatable, Hashable {
    package let serverID: String
    package let uri: String
    package let suggestedFileName: String
    package let mimeType: String?
    package let data: Data

    package init(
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

// MARK: - Контракт безопасного хранения секретов и токенов MCP в Keychain

/// Протокол хранения переменных окружения и токенов MCP-серверов в системном Keychain.
package protocol MCPKeychainStoring: Sendable {
    func saveServerSecret(_ secretValue: String, serverID: String, keyName: String) throws
    func loadServerSecret(serverID: String, keyName: String) throws -> String?
    func deleteServerSecret(serverID: String, keyName: String) throws
    func loadConfiguredSecrets(for serverID: String, keyNames: [String]) -> [String: String]
}

package extension MCPKeychainStoring {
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

// MARK: - Контракт записи и обновления mcp_config.json

/// Черновик создания или обновления MCP-сервера без сохранения открытых секретов на диск.
package struct MCPServerConfigurationDraft: Sendable, Equatable, Hashable {
    package let serverKey: String
    package let scope: HarnessScope
    package let transport: HarnessMCPTransportKind
    package let envKeyNames: [String]

    package init(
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

/// Протокол безопасного сохранения и удаления записей `mcpServers` в файлах конфигурации.
package protocol MCPConnectorConfigWriting: Sendable {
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

// MARK: - Контракт пула живых клиентских сессий MCP

/// Контракт управления живыми MCP-сессиями, вызовом инструментов и чтением ресурсов.
package protocol MCPSessionPooling: Sendable {
    /// Синхронизирует каталог обнаруженных в харнесе MCP-серверов и активный корень `MCP Roots`.
    func synchronizeCatalog(
        servers: [HarnessEntityDescriptor],
        workspaceAuthority: WorkspaceAuthority?
    ) async -> [String: MCPServerSessionSnapshot]

    /// Выполняет подключение или проверку здоровья конкретного MCP-сервера.
    func connectOrCheckServer(
        server: HarnessEntityDescriptor,
        workspaceAuthority: WorkspaceAuthority?
    ) async -> MCPServerSessionSnapshot

    /// Отключает сервер и освобождает дочерний процесс или сетевую сессию.
    func disconnectServer(serverID: String) async

    /// Возвращает актуальные снимки всех зарегистрированных MCP-серверов.
    func currentSnapshots() async -> [String: MCPServerSessionSnapshot]

    /// Вызывает инструмент `toolName` на сервере `serverID` с JSON-аргументами (`tools/call`).
    // periphery:ignore:parameters workspaceAuthority
    func callTool(
        serverID: String,
        toolName: String,
        argumentsJSON: String,
        workspaceAuthority: WorkspaceAuthority?
    ) async throws -> AgentToolExecutionOutput

    /// Читает содержимое ресурса `uri` с сервера `serverID` (`resources/read`).
    // periphery:ignore
    func readResource(
        serverID: String,
        uri: String,
        workspaceAuthority: WorkspaceAuthority?
    ) async throws -> MCPResourceReadPayload

    /// Обновляет `MCP Roots` при смене папки проекта, Scratch или git worktree.
    func updateActiveRoots(_ roots: [URL]) async

    /// Регистрирует обработчик контролируемой эскалации к пользователю.
    // periphery:ignore
    func setEscalationHandler(_ handler: (@Sendable (MCPUserEscalationRequest) async -> Bool)?) async

    /// Регистрирует провайдер локального сессионного loopback-прокси для дочерних процессов.
    // periphery:ignore
    func setEgressProxyEndpointProvider(_ provider: (@Sendable () async -> SandboxEgressProxyEndpoint?)?) async
}

package extension MCPSessionPooling {
    // periphery:ignore
    // swiftlint:disable:next async_without_await
    func setEgressProxyEndpointProvider(_ provider: (@Sendable () async -> SandboxEgressProxyEndpoint?)?) async {}
}

// MARK: - Контракт прикрепления внешних ресурсов MCP в карантин сессии

/// Протокол сервиса безопасного чтения ресурса MCP и сохранения в карантин сессии.
package protocol MCPResourceAttaching: Sendable {
    // periphery:ignore
    func attachResource(
        serverID: String,
        uri: String,
        sessionID: UUID,
        actorTag: AgentActorTag,
        workspaceAuthority: WorkspaceAuthority?
    ) async throws -> AgentArtifactItem
}
