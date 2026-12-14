// ABOUTME: Domain/Contracts/MCPRuntimeContracts.swift
// ROLE: Чистые контракты пула MCP-сессий, хранилища секретов Keychain, записи конфигов и чтения ресурсов.
// BOUNDARIES: Запрещены сетевой стек JSON-RPC, процессы stdio, прямое обращение к Security.framework.
// CONTEXT: Базовые протоколы и структуры данных для управления пулом сессий MCP-серверов и хранением ключей.

package import Foundation

// MARK: - Содержимое прочитанного ресурса MCP

/// Содержимое ресурса, прочитанного через `resources/read` от MCP-сервера.
package struct MCPResourceReadPayload: Sendable, Equatable, Hashable {
    package let uri: String
    package let suggestedFileName: String
    package let mimeType: String?
    package let data: Data

    package init(
        uri: String,
        suggestedFileName: String,
        mimeType: String? = nil,
        data: Data
    ) {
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

    /// Создаёт черновик конфигурации из снимка сессии MCP-сервера.
    package init(snapshot: MCPServerSessionSnapshot, scope: HarnessScope? = nil) {
        self.serverKey = snapshot.serverTitle
        self.scope = scope ?? snapshot.scope
        self.transport = snapshot.transport
        self.envKeyNames = snapshot.requiredEnvKeys
    }

    /// Создаёт черновик конфигурации из дескриптора каталога харнеса, если он описывает MCP-сервер.
    package init?(descriptor: HarnessEntityDescriptor, scope: HarnessScope? = nil) {
        guard case let .mcpServer(transport, envKeys) = descriptor.payload else {
            return nil
        }
        self.serverKey = descriptor.title
        self.scope = scope ?? descriptor.scope
        self.transport = transport
        self.envKeyNames = envKeys
    }

    /// Возвращает копию черновика с принудительно заданным скоупом (`Global` или `Local`).
    package func withScope(_ newScope: HarnessScope) -> MCPServerConfigurationDraft {
        MCPServerConfigurationDraft(
            serverKey: serverKey,
            scope: newScope,
            transport: transport,
            envKeyNames: envKeyNames
        )
    }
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

    /// Возвращает снимки MCP-серверов, изолированные по корню указанной рабочей области (`nil` — только глобальные).
    func currentSnapshots(forWorkspaceRootPath workspaceRootPath: String?) async -> [String: MCPServerSessionSnapshot]

    /// Вызывает инструмент `toolName` на сервере `serverID` с JSON-аргументами (`tools/call`) в контексте
    /// `workspaceRootPath`.
    func callTool(
        serverID: String,
        toolName: String,
        argumentsJSON: String,
        workspaceRootPath: String?
    ) async throws -> AgentToolExecutionOutput

    /// Читает содержимое ресурса `uri` с сервера `serverID` (`resources/read`) в контексте `workspaceRootPath`.
    func readResource(
        serverID: String,
        uri: String,
        workspaceRootPath: String?
    ) async throws -> MCPResourceReadPayload

    /// Обновляет `MCP Roots` при смене папки проекта, Scratch или git worktree.
    func updateActiveRoots(_ roots: [URL]) async
}

package extension MCPSessionPooling {
    func currentSnapshots(
        forWorkspaceRootPath _: String?
    ) async -> [String: MCPServerSessionSnapshot] {
        await currentSnapshots()
    }
}
