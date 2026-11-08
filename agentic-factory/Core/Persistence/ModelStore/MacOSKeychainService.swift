//
//  MacOSKeychainService.swift
//  MCP Coop: Agentic Factory
//  Core/Persistence/ModelStore
//  Безопасное хранилище API-ключей моделей и секретов MCP-серверов в системном macOS Keychain с тестовым InMemory-хранилищем (AC-2, AC-4 / Sendable / Zero Magic / 100% DRY)
//

import Foundation
import Security
import Synchronization

// MARK: - Ошибки Keychain (KeychainError)

/// Ошибки при работе со связкой ключей macOS Keychain (`AC-2`, `AC-4`).
public enum KeychainError: Error, LocalizedError, Sendable, Equatable {
    case osStatusError(OSStatus, message: String)
    case unexpectedDataFormat

    public var errorDescription: String? {
        switch self {
        case let .osStatusError(status, message):
            let secMsg = (SecCopyErrorMessageString(status, nil) as String?) ?? "OSStatus \(status)"
            return "\(message): \(secMsg) (\(status))"
        case .unexpectedDataFormat:
            return "Unexpected data format returned from Keychain."
        }
    }
}

// MARK: - Тестовое хранилище в памяти (InMemoryKeychainStore)

/// Потокобезопасная реализация `LLMKeychainStoring` и `MCPKeychainStoring` в оперативной памяти на базе `Synchronization.Mutex`.
nonisolated public final class InMemoryKeychainStore: LLMKeychainStoring, MCPKeychainStoring, Sendable {
    private let llmStorage = Mutex<[UUID: String]>([:])
    private let mcpStorage = Mutex<[String: String]>([:])

    public static let shared = InMemoryKeychainStore()

    public init() {}

    // MARK: LLMKeychainStoring
    public func saveAPIKey(_ apiKey: String, forModelID modelID: UUID) throws {
        llmStorage.withLock { $0[modelID] = apiKey }
    }

    public func loadAPIKey(forModelID modelID: UUID) throws -> String? {
        llmStorage.withLock { $0[modelID] }
    }

    public func deleteAPIKey(forModelID modelID: UUID) throws {
        llmStorage.withLock { _ = $0.removeValue(forKey: modelID) }
    }

    // MARK: MCPKeychainStoring
    public func saveServerSecret(_ secretValue: String, serverID: String, keyName: String) throws {
        let account = Self.makeMCPAccount(serverID: serverID, keyName: keyName)
        mcpStorage.withLock { $0[account] = secretValue }
    }

    public func loadServerSecret(serverID: String, keyName: String) throws -> String? {
        let account = Self.makeMCPAccount(serverID: serverID, keyName: keyName)
        return mcpStorage.withLock { $0[account] }
    }

    public func deleteServerSecret(serverID: String, keyName: String) throws {
        let account = Self.makeMCPAccount(serverID: serverID, keyName: keyName)
        mcpStorage.withLock { _ = $0.removeValue(forKey: account) }
    }

    public static func makeMCPAccount(serverID: String, keyName: String) -> String {
        "\(serverID)\(SandboxTokens.keychainMCPAccountSeparator)\(keyName)"
    }

    public func reset() {
        llmStorage.withLock { $0.removeAll() }
        mcpStorage.withLock { $0.removeAll() }
    }
}

// MARK: - Системная реализация для macOS Keychain (MacOSKeychainService)

/// Продакшн-хранилище API-ключей и MCP-секретов в системной связке ключей macOS (`AC-2`, `AC-4`).
nonisolated public struct MacOSKeychainService: LLMKeychainStoring, MCPKeychainStoring, Sendable {
    private enum Tokens {
        static let cacheSeparator = ":"
    }

    private static let runtimeCache = Mutex<[String: String]>([:])
    public let serviceName: String
    private let fallbackInMemoryStore: InMemoryKeychainStore?

    public init(
        serviceName: String = SandboxTokens.keychainLLMServiceName,
        useInMemoryWhenProfileOverridden: Bool = true,
        customInMemoryStore: InMemoryKeychainStore? = nil
    ) {
        self.serviceName = serviceName
        if let customInMemoryStore {
            self.fallbackInMemoryStore = customInMemoryStore
        } else if useInMemoryWhenProfileOverridden, SandboxTokens.isRunningInIsolatedTestEnvironment {
            self.fallbackInMemoryStore = .shared
        } else {
            self.fallbackInMemoryStore = nil
        }
    }

    // MARK: - LLMKeychainStoring
    public func saveAPIKey(_ apiKey: String, forModelID modelID: UUID) throws {
        if let fallbackInMemoryStore { return try fallbackInMemoryStore.saveAPIKey(apiKey, forModelID: modelID) }
        try saveValue(apiKey, service: serviceName, account: modelID.uuidString)
    }

    public func loadAPIKey(forModelID modelID: UUID) throws -> String? {
        if let fallbackInMemoryStore { return try fallbackInMemoryStore.loadAPIKey(forModelID: modelID) }
        return try loadValue(service: serviceName, account: modelID.uuidString)
    }

    public func deleteAPIKey(forModelID modelID: UUID) throws {
        if let fallbackInMemoryStore { return try fallbackInMemoryStore.deleteAPIKey(forModelID: modelID) }
        try deleteValue(service: serviceName, account: modelID.uuidString)
    }

    // MARK: - MCPKeychainStoring
    public func saveServerSecret(_ secretValue: String, serverID: String, keyName: String) throws {
        let account = InMemoryKeychainStore.makeMCPAccount(serverID: serverID, keyName: keyName)
        if let fallbackInMemoryStore { return try fallbackInMemoryStore.saveServerSecret(secretValue, serverID: serverID, keyName: keyName) }
        try saveValue(secretValue, service: SandboxTokens.keychainMCPServiceName, account: account)
    }

    public func loadServerSecret(serverID: String, keyName: String) throws -> String? {
        let account = InMemoryKeychainStore.makeMCPAccount(serverID: serverID, keyName: keyName)
        if let fallbackInMemoryStore { return try fallbackInMemoryStore.loadServerSecret(serverID: serverID, keyName: keyName) }
        return try loadValue(service: SandboxTokens.keychainMCPServiceName, account: account)
    }

    public func deleteServerSecret(serverID: String, keyName: String) throws {
        let account = InMemoryKeychainStore.makeMCPAccount(serverID: serverID, keyName: keyName)
        if let fallbackInMemoryStore { return try fallbackInMemoryStore.deleteServerSecret(serverID: serverID, keyName: keyName) }
        try deleteValue(service: SandboxTokens.keychainMCPServiceName, account: account)
    }

    // MARK: - Общие низкоуровневые операции SecItem (100% DRY)

    private func saveValue(_ value: String, service: String, account: String) throws {
        let data = Data(value.utf8)
        let query = baseQuery(service: service, account: account)
        let updateAttrs: [String: Any] = [kSecValueData as String: data]
        let status = SecItemUpdate(query as CFDictionary, updateAttrs as CFDictionary)

        if status == errSecItemNotFound {
            var addQuery = query
            addQuery[kSecValueData as String] = data
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
            guard addStatus == errSecSuccess else {
                throw KeychainError.osStatusError(addStatus, message: "Failed to save secret to macOS Keychain")
            }
        } else if status != errSecSuccess {
            throw KeychainError.osStatusError(status, message: "Failed to update secret in macOS Keychain")
        }

        let cacheKey = "\(service)\(Tokens.cacheSeparator)\(account)"
        Self.runtimeCache.withLock { $0[cacheKey] = value }
    }

    private func loadValue(service: String, account: String) throws -> String? {
        let cacheKey = "\(service)\(Tokens.cacheSeparator)\(account)"
        if let cached = Self.runtimeCache.withLock({ $0[cacheKey] }) {
            return cached
        }

        var query = baseQuery(service: service, account: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else {
            throw KeychainError.osStatusError(status, message: "Failed to load secret from macOS Keychain")
        }
        guard let data = result as? Data, let value = String(data: data, encoding: .utf8) else {
            throw KeychainError.unexpectedDataFormat
        }

        Self.runtimeCache.withLock { $0[cacheKey] = value }
        return value
    }

    private func deleteValue(service: String, account: String) throws {
        let cacheKey = "\(service)\(Tokens.cacheSeparator)\(account)"
        Self.runtimeCache.withLock { _ = $0.removeValue(forKey: cacheKey) }

        let query = baseQuery(service: service, account: account)
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.osStatusError(status, message: "Failed to delete secret from macOS Keychain")
        }
    }

    private func baseQuery(service: String, account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }
}
