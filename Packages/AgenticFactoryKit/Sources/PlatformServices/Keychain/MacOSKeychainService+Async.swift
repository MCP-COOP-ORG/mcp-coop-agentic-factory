// ABOUTME: PlatformServices/Keychain/MacOSKeychainService+Async.swift
// ROLE: Неблокирующие async-обёртки для SecItem IPC через выделенную серийную очередь и withCheckedThrowingContinuation.
// BOUNDARIES: Запрещены удержание Synchronization.Mutex вокруг IPC и блокировка потоков кооперативного пула Swift Concurrency.
// CONTEXT: Расширение MacOSKeychainService и Keychain-портов в модуле PlatformServices.

package import Domain
package import Foundation

package extension MacOSKeychainService {
    /// Сохраняет API-ключ модели без блокировки потоков кооперативного пула.
    func saveAPIKeyNonBlocking(_ apiKey: String, forModelID modelID: UUID) async throws {
        if let inMemoryFallback {
            return try inMemoryFallback.saveAPIKey(apiKey, forModelID: modelID)
        }
        try await mutateVaultAsync { vault in
            vault.llmAPIKeys[modelID.uuidString] = apiKey
        }
    }

    /// Загружает API-ключ модели без блокировки потоков кооперативного пула.
    func loadAPIKeyNonBlocking(forModelID modelID: UUID) async throws -> String? {
        if let inMemoryFallback {
            return try inMemoryFallback.loadAPIKey(forModelID: modelID)
        }
        return try await readVaultAsync().llmAPIKeys[modelID.uuidString]
    }

    /// Удаляет API-ключ модели без блокировки потоков кооперативного пула.
    func deleteAPIKeyNonBlocking(forModelID modelID: UUID) async throws {
        if let inMemoryFallback {
            return try inMemoryFallback.deleteAPIKey(forModelID: modelID)
        }
        try await mutateVaultAsync { vault in
            _ = vault.llmAPIKeys.removeValue(forKey: modelID.uuidString)
        }
    }

    /// Сохраняет секрет MCP-сервера без блокировки потоков кооперативного пула.
    func saveServerSecretNonBlocking(_ secretValue: String, serverID: String, keyName: String) async throws {
        if let inMemoryFallback {
            return try inMemoryFallback.saveServerSecret(secretValue, serverID: serverID, keyName: keyName)
        }
        let account = InMemoryKeychainStore.makeMCPAccount(serverID: serverID, keyName: keyName)
        try await mutateVaultAsync { vault in
            vault.mcpServerSecrets[account] = secretValue
        }
    }

    /// Загружает секрет MCP-сервера без блокировки потоков кооперативного пула.
    func loadServerSecretNonBlocking(serverID: String, keyName: String) async throws -> String? {
        if let inMemoryFallback {
            return try inMemoryFallback.loadServerSecret(serverID: serverID, keyName: keyName)
        }
        let account = InMemoryKeychainStore.makeMCPAccount(serverID: serverID, keyName: keyName)
        return try await readVaultAsync().mcpServerSecrets[account]
    }

    /// Удаляет секрет MCP-сервера без блокировки потоков кооперативного пула.
    func deleteServerSecretNonBlocking(serverID: String, keyName: String) async throws {
        if let inMemoryFallback {
            return try inMemoryFallback.deleteServerSecret(serverID: serverID, keyName: keyName)
        }
        let account = InMemoryKeychainStore.makeMCPAccount(serverID: serverID, keyName: keyName)
        try await mutateVaultAsync { vault in
            _ = vault.mcpServerSecrets.removeValue(forKey: account)
        }
    }
}

package extension LLMKeychainStoring {
    func saveAPIKeyNonBlocking(_ apiKey: String, forModelID modelID: UUID) async throws {
        if let macOS = self as? MacOSKeychainService {
            try await macOS.saveAPIKeyNonBlocking(apiKey, forModelID: modelID)
            return
        }
        try saveAPIKey(apiKey, forModelID: modelID)
    }

    func loadAPIKeyNonBlocking(forModelID modelID: UUID) async throws -> String? {
        if let macOS = self as? MacOSKeychainService {
            return try await macOS.loadAPIKeyNonBlocking(forModelID: modelID)
        }
        return try loadAPIKey(forModelID: modelID)
    }

    func deleteAPIKeyNonBlocking(forModelID modelID: UUID) async throws {
        if let macOS = self as? MacOSKeychainService {
            try await macOS.deleteAPIKeyNonBlocking(forModelID: modelID)
            return
        }
        try deleteAPIKey(forModelID: modelID)
    }
}

package extension MCPKeychainStoring {
    func saveServerSecretNonBlocking(_ secretValue: String, serverID: String, keyName: String) async throws {
        if let macOS = self as? MacOSKeychainService {
            try await macOS.saveServerSecretNonBlocking(secretValue, serverID: serverID, keyName: keyName)
            return
        }
        try saveServerSecret(secretValue, serverID: serverID, keyName: keyName)
    }

    func loadServerSecretNonBlocking(serverID: String, keyName: String) async throws -> String? {
        if let macOS = self as? MacOSKeychainService {
            return try await macOS.loadServerSecretNonBlocking(serverID: serverID, keyName: keyName)
        }
        return try loadServerSecret(serverID: serverID, keyName: keyName)
    }

    func deleteServerSecretNonBlocking(serverID: String, keyName: String) async throws {
        if let macOS = self as? MacOSKeychainService {
            try await macOS.deleteServerSecretNonBlocking(serverID: serverID, keyName: keyName)
            return
        }
        try deleteServerSecret(serverID: serverID, keyName: keyName)
    }
}
