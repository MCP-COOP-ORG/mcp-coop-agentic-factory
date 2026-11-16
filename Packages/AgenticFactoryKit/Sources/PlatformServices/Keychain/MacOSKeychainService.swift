// ABOUTME: PlatformServices/Keychain/MacOSKeychainService.swift
// ROLE: Потокобезопасное хранилище API-ключей LLM и секретов MCP в macOS Keychain с изолированным InMemory-фолбэком.
// BOUNDARIES: Запрещены зависимости от EngineSandbox/SandboxTokens, UI-фреймворков и AppStrings.
// CONTEXT: Модуль PlatformServices (Keychain) пакета AgenticFactoryKit.

package import Domain
package import Foundation
import Security
import Synchronization

// MARK: - Канонические константы сервиса связки ключей

/// Типизированные идентификаторы сервисов Keychain и маркеров тестового окружения.
package enum KeychainServiceTokens: Sendable {
    package static let llmServiceName = "com.mcp-coop.agentic-factory.llm-keys"
    package static let mcpServiceName = "com.mcp-coop.agentic-factory.mcp-secrets"
    package static let mcpAccountSeparator = "::"
    package static let cacheKeySeparator = ":"

    package static let envKeyProfileRootOverride = "MCP_COOP_PROFILE_ROOT"
    package static let envKeyXCTestConfigurationFilePath = "XCTestConfigurationFilePath"
    package static let envKeyXCTestBundlePath = "XCTestBundlePath"
    private static let swiftPMTestingHelperMarker = "swiftpm-testing-helper"
    private static let xctestExecutableMarker = "xctest"

    fileprivate static let saveErrorPrefix = "Failed to save secret to macOS Keychain"
    fileprivate static let updateErrorPrefix = "Failed to update secret in macOS Keychain"
    fileprivate static let loadErrorPrefix = "Failed to load secret from macOS Keychain"
    fileprivate static let deleteErrorPrefix = "Failed to delete secret from macOS Keychain"
    fileprivate static let unexpectedDataFormatMessage = "Unexpected data format returned from Keychain."
    fileprivate static let fallbackStatusPrefix = "OSStatus "

    /// Определяет запуск внутри изолированного процесса модульных или UI-тестов, чтобы не мутировать ключи пользователя.
    package static var isRunningInIsolatedTestEnvironment: Bool {
        let env = ProcessInfo.processInfo.environment
        if let overridePath = env[envKeyProfileRootOverride], !overridePath.isEmpty {
            return true
        }
        if let configPath = env[envKeyXCTestConfigurationFilePath], !configPath.isEmpty {
            return true
        }
        if let bundlePath = env[envKeyXCTestBundlePath], !bundlePath.isEmpty {
            return true
        }
        return CommandLine.arguments.contains { arg in
            arg.contains(swiftPMTestingHelperMarker) || arg.contains(xctestExecutableMarker)
        }
    }
}

// MARK: - Ошибки Keychain

/// Типизированные ошибки низкоуровневых операций `Security.framework`.
package enum KeychainError: Error, LocalizedError, Sendable, Equatable {
    case osStatusError(OSStatus, message: String)
    case unexpectedDataFormat

    package var errorDescription: String? {
        switch self {
        case let .osStatusError(status, message):
            let secMsg = (SecCopyErrorMessageString(status, nil) as String?)
                ?? "\(KeychainServiceTokens.fallbackStatusPrefix)\(status)"
            return "\(message): \(secMsg) (\(status))"
        case .unexpectedDataFormat:
            return KeychainServiceTokens.unexpectedDataFormatMessage
        }
    }
}

// MARK: - Инъектируемый бэкенд SecItem (Struct Witness)

/// Абстракция системных вызовов `SecItem*` для детерминированного модульного тестирования веток ошибок без диалогов macOS.
package struct KeychainSecItemBackend: Sendable {
    package var update: @Sendable (_ query: [String: String], _ attributesData: Data) -> OSStatus
    package var add: @Sendable (_ query: [String: String], _ valueData: Data) -> OSStatus
    package var copyMatching: @Sendable (_ query: [String: String]) -> (status: OSStatus, data: Data?)
    package var delete: @Sendable (_ query: [String: String]) -> OSStatus

    package init(
        update: @escaping @Sendable (_ query: [String: String], _ attributesData: Data) -> OSStatus,
        add: @escaping @Sendable (_ query: [String: String], _ valueData: Data) -> OSStatus,
        copyMatching: @escaping @Sendable (_ query: [String: String]) -> (status: OSStatus, data: Data?),
        delete: @escaping @Sendable (_ query: [String: String]) -> OSStatus
    ) {
        self.update = update
        self.add = add
        self.copyMatching = copyMatching
        self.delete = delete
    }

    package static let live = Self(
        update: { baseQuery, data in
            var cfQuery: [String: Any] = baseQuery
            cfQuery[kSecClass as String] = kSecClassGenericPassword
            let updateAttrs: [String: Any] = [kSecValueData as String: data]
            return SecItemUpdate(cfQuery as CFDictionary, updateAttrs as CFDictionary)
        },
        add: { baseQuery, data in
            var addQuery: [String: Any] = baseQuery
            addQuery[kSecClass as String] = kSecClassGenericPassword
            addQuery[kSecValueData as String] = data
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            return SecItemAdd(addQuery as CFDictionary, nil)
        },
        copyMatching: { baseQuery in
            var query: [String: Any] = baseQuery
            query[kSecClass as String] = kSecClassGenericPassword
            query[kSecReturnData as String] = true
            query[kSecMatchLimit as String] = kSecMatchLimitOne
            var result: AnyObject?
            let status = SecItemCopyMatching(query as CFDictionary, &result)
            return (status, result as? Data)
        },
        delete: { baseQuery in
            var query: [String: Any] = baseQuery
            query[kSecClass as String] = kSecClassGenericPassword
            return SecItemDelete(query as CFDictionary)
        }
    )
}

// MARK: - Потокобезопасное хранилище в памяти

/// Реализация `LLMKeychainStoring` и `MCPKeychainStoring` в оперативной памяти поверх `Synchronization.Mutex`.
package final class InMemoryKeychainStore: LLMKeychainStoring, MCPKeychainStoring, Sendable {
    private let llmStorage = Mutex<[UUID: String]>([:])
    private let mcpStorage = Mutex<[String: String]>([:])

    package static let shared = InMemoryKeychainStore()

    package init() {}

    package func saveAPIKey(_ apiKey: String, forModelID modelID: UUID) throws {
        llmStorage.withLock { $0[modelID] = apiKey }
    }

    package func loadAPIKey(forModelID modelID: UUID) throws -> String? {
        llmStorage.withLock { $0[modelID] }
    }

    package func deleteAPIKey(forModelID modelID: UUID) throws {
        llmStorage.withLock { _ = $0.removeValue(forKey: modelID) }
    }

    package func saveServerSecret(_ secretValue: String, serverID: String, keyName: String) throws {
        let account = Self.makeMCPAccount(serverID: serverID, keyName: keyName)
        mcpStorage.withLock { $0[account] = secretValue }
    }

    package func loadServerSecret(serverID: String, keyName: String) throws -> String? {
        let account = Self.makeMCPAccount(serverID: serverID, keyName: keyName)
        return mcpStorage.withLock { $0[account] }
    }

    package func deleteServerSecret(serverID: String, keyName: String) throws {
        let account = Self.makeMCPAccount(serverID: serverID, keyName: keyName)
        mcpStorage.withLock { _ = $0.removeValue(forKey: account) }
    }

    package static func makeMCPAccount(serverID: String, keyName: String) -> String {
        "\(serverID)\(KeychainServiceTokens.mcpAccountSeparator)\(keyName)"
    }

    package func reset() {
        llmStorage.withLock { $0.removeAll() }
        mcpStorage.withLock { $0.removeAll() }
    }
}

// MARK: - Продакшн-адаптер macOS Keychain

/// Хранилище API-ключей моделей и секретов MCP-серверов в связке ключей macOS с локальным read-through кэшем.
package struct MacOSKeychainService: LLMKeychainStoring, MCPKeychainStoring, Sendable {
    private static let runtimeCache = Mutex<[String: String]>([:])

    package let serviceName: String
    package let mcpServiceName: String
    private let fallbackInMemoryStore: InMemoryKeychainStore?
    private let backend: KeychainSecItemBackend

    package init(
        serviceName: String = KeychainServiceTokens.llmServiceName,
        mcpServiceName: String = KeychainServiceTokens.mcpServiceName,
        useInMemoryWhenProfileOverridden: Bool = true,
        customInMemoryStore: InMemoryKeychainStore? = nil,
        backend: KeychainSecItemBackend = .live
    ) {
        self.serviceName = serviceName
        self.mcpServiceName = mcpServiceName
        self.backend = backend
        if let customInMemoryStore {
            self.fallbackInMemoryStore = customInMemoryStore
        } else if useInMemoryWhenProfileOverridden, KeychainServiceTokens.isRunningInIsolatedTestEnvironment {
            self.fallbackInMemoryStore = .shared
        } else {
            self.fallbackInMemoryStore = nil
        }
    }

    // MARK: LLMKeychainStoring

    package func saveAPIKey(_ apiKey: String, forModelID modelID: UUID) throws {
        if let fallbackInMemoryStore {
            return try fallbackInMemoryStore.saveAPIKey(apiKey, forModelID: modelID)
        }
        try saveValue(apiKey, service: serviceName, account: modelID.uuidString)
    }

    package func loadAPIKey(forModelID modelID: UUID) throws -> String? {
        if let fallbackInMemoryStore {
            return try fallbackInMemoryStore.loadAPIKey(forModelID: modelID)
        }
        return try loadValue(service: serviceName, account: modelID.uuidString)
    }

    package func deleteAPIKey(forModelID modelID: UUID) throws {
        if let fallbackInMemoryStore {
            return try fallbackInMemoryStore.deleteAPIKey(forModelID: modelID)
        }
        try deleteValue(service: serviceName, account: modelID.uuidString)
    }

    // MARK: MCPKeychainStoring

    package func saveServerSecret(_ secretValue: String, serverID: String, keyName: String) throws {
        if let fallbackInMemoryStore {
            return try fallbackInMemoryStore.saveServerSecret(secretValue, serverID: serverID, keyName: keyName)
        }
        let account = InMemoryKeychainStore.makeMCPAccount(serverID: serverID, keyName: keyName)
        try saveValue(secretValue, service: mcpServiceName, account: account)
    }

    package func loadServerSecret(serverID: String, keyName: String) throws -> String? {
        if let fallbackInMemoryStore {
            return try fallbackInMemoryStore.loadServerSecret(serverID: serverID, keyName: keyName)
        }
        let account = InMemoryKeychainStore.makeMCPAccount(serverID: serverID, keyName: keyName)
        return try loadValue(service: mcpServiceName, account: account)
    }

    package func deleteServerSecret(serverID: String, keyName: String) throws {
        if let fallbackInMemoryStore {
            return try fallbackInMemoryStore.deleteServerSecret(serverID: serverID, keyName: keyName)
        }
        let account = InMemoryKeychainStore.makeMCPAccount(serverID: serverID, keyName: keyName)
        try deleteValue(service: mcpServiceName, account: account)
    }

    package static func clearRuntimeCache() {
        runtimeCache.withLock { $0.removeAll() }
    }

    // MARK: Внутренние операции поверх KeychainSecItemBackend

    private func saveValue(_ value: String, service: String, account: String) throws {
        let data = Data(value.utf8)
        let query = baseQuery(service: service, account: account)
        let status = backend.update(query, data)

        if status == errSecItemNotFound {
            let addStatus = backend.add(query, data)
            guard addStatus == errSecSuccess else {
                throw KeychainError.osStatusError(addStatus, message: KeychainServiceTokens.saveErrorPrefix)
            }
        } else if status != errSecSuccess {
            throw KeychainError.osStatusError(status, message: KeychainServiceTokens.updateErrorPrefix)
        }

        let key = cacheKey(service: service, account: account)
        Self.runtimeCache.withLock { $0[key] = value }
    }

    private func loadValue(service: String, account: String) throws -> String? {
        let key = cacheKey(service: service, account: account)
        if let cached = Self.runtimeCache.withLock({ $0[key] }) {
            return cached
        }

        let (status, rawData) = backend.copyMatching(baseQuery(service: service, account: account))
        if status == errSecItemNotFound {
            return nil
        }
        guard status == errSecSuccess else {
            throw KeychainError.osStatusError(status, message: KeychainServiceTokens.loadErrorPrefix)
        }
        guard let rawData, let value = String(data: rawData, encoding: .utf8) else {
            throw KeychainError.unexpectedDataFormat
        }

        Self.runtimeCache.withLock { $0[key] = value }
        return value
    }

    private func deleteValue(service: String, account: String) throws {
        let key = cacheKey(service: service, account: account)
        Self.runtimeCache.withLock { _ = $0.removeValue(forKey: key) }

        let status = backend.delete(baseQuery(service: service, account: account))
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.osStatusError(status, message: KeychainServiceTokens.deleteErrorPrefix)
        }
    }

    private func baseQuery(service: String, account: String) -> [String: String] {
        [
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }

    private func cacheKey(service: String, account: String) -> String {
        "\(service)\(KeychainServiceTokens.cacheKeySeparator)\(account)"
    }
}
