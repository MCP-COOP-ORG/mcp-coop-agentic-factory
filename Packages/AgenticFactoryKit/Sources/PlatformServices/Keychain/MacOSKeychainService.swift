// ABOUTME: PlatformServices/Keychain/MacOSKeychainService.swift
// ROLE: Потокобезопасный единый JSON-сейф API-ключей LLM и секретов MCP в macOS Keychain с RAM-кэшем и InMemory-фолбэком для тестов.
// BOUNDARIES: Запрещены зависимости от EngineSandbox/SandboxTokens, UI-фреймворков и AppStrings, а также запись секретов на диск открытым текстом.
// CONTEXT: Адаптер безопасного хранения секретов PlatformServices, изолирующий EngineRuntime и сторы настроек от прямых вызовов Security.framework.

package import Domain
package import Foundation
import Security
import Synchronization

// MARK: - Канонические константы единого сейфа связки ключей

/// Типизированные идентификаторы единой записи Keychain и маркеров изолированного тестового окружения.
package enum KeychainServiceTokens: Sendable {
    package static let vaultServiceName = "com.mcp-coop.agentic-factory.vault"
    package static let vaultAccountName = "secrets-vault-v1"
    package static let mcpAccountSeparator = "::"
    package static let cacheKeySeparator = ":"

    package static let envKeyProfileRootOverride = SandboxSecurityTokens.envKeyProfileRootOverride
    package static let envKeyXCTestConfigurationFilePath = SandboxSecurityTokens.envKeyXCTestConfigurationFilePath
    package static let envKeyXCTestBundlePath = SandboxSecurityTokens.envKeyXCTestBundlePath
    private static let swiftPMTestingHelperMarker = "swiftpm-testing-helper"
    private static let xctestExecutableMarker = "xctest"

    fileprivate static let saveErrorPrefix = "Failed to save secrets vault to macOS Keychain"
    fileprivate static let updateErrorPrefix = "Failed to update secrets vault in macOS Keychain"
    fileprivate static let loadErrorPrefix = "Failed to load secrets vault from macOS Keychain"
    fileprivate static let deleteErrorPrefix = "Failed to delete secrets vault from macOS Keychain"
    fileprivate static let existsErrorPrefix = "Failed to query secrets vault metadata in macOS Keychain"
    fileprivate static let unexpectedDataFormatMessage = "Unexpected data format returned from Keychain vault."
    fileprivate static let fallbackStatusPrefix = "OSStatus "

    /// Определяет запуск внутри изолированного процесса модульных или UI-тестов, чтобы не трогать реальные ключи
    /// пользователя.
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

/// Типизированные ошибки низкоуровневых операций `Security.framework` над сейфом секретов.
package enum KeychainError: Error, LocalizedError, DomainErrorDescribable, Sendable, Equatable {
    case osStatusError(OSStatus, message: String)
    case unexpectedDataFormat

    package var userFacingCategory: UserFacingErrorCategory {
        switch self {
        case .osStatusError:
            .keychainAccessFailed
        case .unexpectedDataFormat:
            .keychainDataCorrupted
        }
    }

    package var technicalErrorDetail: String? {
        errorDescription
    }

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

// MARK: - Модель данных единого JSON-сейфа

/// Единая сериализуемая таблица всех API-ключей моделей и секретов MCP-серверов внутри одной записи Keychain.
struct KeychainSecretsVaultPayload: Codable, Sendable, Equatable {
    var version: Int
    var llmAPIKeys: [String: String]
    var mcpServerSecrets: [String: String]

    init(
        version: Int = 1,
        llmAPIKeys: [String: String] = [:],
        mcpServerSecrets: [String: String] = [:]
    ) {
        self.version = version
        self.llmAPIKeys = llmAPIKeys
        self.mcpServerSecrets = mcpServerSecrets
    }

    var isEmpty: Bool {
        llmAPIKeys.isEmpty && mcpServerSecrets.isEmpty
    }
}

// MARK: - Инъектируемый бэкенд SecItem (Struct Witness)

/// Абстракция системных вызовов `SecItem*` для детерминированного модульного тестирования веток ошибок без диалогов
/// macOS.
package struct KeychainSecItemBackend: Sendable {
    package var exists: @Sendable (_ query: [String: String]) -> OSStatus
    package var update: @Sendable (_ query: [String: String], _ attributesData: Data) -> OSStatus
    package var add: @Sendable (_ query: [String: String], _ valueData: Data) -> OSStatus
    package var copyMatching: @Sendable (_ query: [String: String]) -> (status: OSStatus, data: Data?)
    package var delete: @Sendable (_ query: [String: String]) -> OSStatus

    package init(
        exists: @escaping @Sendable (_ query: [String: String]) -> OSStatus,
        update: @escaping @Sendable (_ query: [String: String], _ attributesData: Data) -> OSStatus,
        add: @escaping @Sendable (_ query: [String: String], _ valueData: Data) -> OSStatus,
        copyMatching: @escaping @Sendable (_ query: [String: String]) -> (status: OSStatus, data: Data?),
        delete: @escaping @Sendable (_ query: [String: String]) -> OSStatus
    ) {
        self.exists = exists
        self.update = update
        self.add = add
        self.copyMatching = copyMatching
        self.delete = delete
    }

    package static let live = Self(
        exists: { baseQuery in
            var query: [String: Any] = baseQuery
            query[kSecClass as String] = kSecClassGenericPassword
            query[kSecReturnAttributes as String] = true
            query[kSecReturnData as String] = false
            query[kSecMatchLimit as String] = kSecMatchLimitOne
            var result: AnyObject?
            // Указатель на локальную переменную `result` валиден на время синхронного вызова Security API.
            return unsafe SecItemCopyMatching(query as CFDictionary, &result)
        },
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
            // Указатель на локальную переменную `result` валиден на время синхронного вызова Security API.
            let status = unsafe SecItemCopyMatching(query as CFDictionary, &result)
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

// MARK: - Продакшн-адаптер единого сейфа macOS Keychain

/// Хранилище всех API-ключей моделей и секретов MCP-серверов в единой JSON-записи связки ключей macOS с локальным
/// read-through кэшем.
package struct MacOSKeychainService: LLMKeychainStoring, MCPKeychainStoring, Sendable {
    private static let ipcQueue = DispatchQueue(label: "com.mcp-coop.keychain.ipc", qos: .userInitiated)
    private static let unlockedVaultCache = Mutex<[String: KeychainSecretsVaultPayload]>([:])

    package let serviceName: String
    package let accountName: String
    private let fallbackInMemoryStore: InMemoryKeychainStore?
    private let backend: KeychainSecItemBackend

    var inMemoryFallback: InMemoryKeychainStore? {
        fallbackInMemoryStore
    }

    package init(
        serviceName: String = KeychainServiceTokens.vaultServiceName,
        accountName: String = KeychainServiceTokens.vaultAccountName,
        useInMemoryWhenProfileOverridden: Bool = true,
        customInMemoryStore: InMemoryKeychainStore? = nil,
        backend: KeychainSecItemBackend = .live
    ) {
        self.serviceName = serviceName
        self.accountName = accountName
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
        try mutateVault { vault in
            vault.llmAPIKeys[modelID.uuidString] = apiKey
        }
    }

    package func loadAPIKey(forModelID modelID: UUID) throws -> String? {
        if let fallbackInMemoryStore {
            return try fallbackInMemoryStore.loadAPIKey(forModelID: modelID)
        }
        return try readVault().llmAPIKeys[modelID.uuidString]
    }

    package func deleteAPIKey(forModelID modelID: UUID) throws {
        if let fallbackInMemoryStore {
            return try fallbackInMemoryStore.deleteAPIKey(forModelID: modelID)
        }
        try mutateVault { vault in
            _ = vault.llmAPIKeys.removeValue(forKey: modelID.uuidString)
        }
    }

    // MARK: MCPKeychainStoring

    package func saveServerSecret(_ secretValue: String, serverID: String, keyName: String) throws {
        if let fallbackInMemoryStore {
            return try fallbackInMemoryStore.saveServerSecret(secretValue, serverID: serverID, keyName: keyName)
        }
        let account = InMemoryKeychainStore.makeMCPAccount(serverID: serverID, keyName: keyName)
        try mutateVault { vault in
            vault.mcpServerSecrets[account] = secretValue
        }
    }

    package func loadServerSecret(serverID: String, keyName: String) throws -> String? {
        if let fallbackInMemoryStore {
            return try fallbackInMemoryStore.loadServerSecret(serverID: serverID, keyName: keyName)
        }
        let account = InMemoryKeychainStore.makeMCPAccount(serverID: serverID, keyName: keyName)
        return try readVault().mcpServerSecrets[account]
    }

    package func deleteServerSecret(serverID: String, keyName: String) throws {
        if let fallbackInMemoryStore {
            return try fallbackInMemoryStore.deleteServerSecret(serverID: serverID, keyName: keyName)
        }
        let account = InMemoryKeychainStore.makeMCPAccount(serverID: serverID, keyName: keyName)
        try mutateVault { vault in
            _ = vault.mcpServerSecrets.removeValue(forKey: account)
        }
    }

    package static func clearRuntimeCache() {
        ipcQueue.sync {
            unlockedVaultCache.withLock { $0.removeAll() }
        }
    }

    // MARK: Внутренние синхронизированные операции над JSON-сейфом

    func runOnIPCQueue<T: Sendable>(_ operation: @escaping @Sendable () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            Self.ipcQueue.async {
                do {
                    try continuation.resume(returning: operation())
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func readVault() throws -> KeychainSecretsVaultPayload {
        if let cached = Self.unlockedVaultCache.withLock({ $0[vaultCacheKey] }) {
            return cached
        }
        return try Self.ipcQueue.sync {
            try loadVaultOnIPCQueue()
        }
    }

    func readVaultAsync() async throws -> KeychainSecretsVaultPayload {
        if let cached = Self.unlockedVaultCache.withLock({ $0[vaultCacheKey] }) {
            return cached
        }
        return try await runOnIPCQueue {
            try loadVaultOnIPCQueue()
        }
    }

    private func mutateVault(_ transform: (inout KeychainSecretsVaultPayload) -> Void) throws {
        try Self.ipcQueue.sync {
            var vault = try loadVaultOnIPCQueue()
            transform(&vault)
            try persistVaultOnIPCQueue(vault)
        }
    }

    func mutateVaultAsync(
        _ transform: @escaping @Sendable (inout KeychainSecretsVaultPayload) -> Void
    ) async throws {
        try await runOnIPCQueue {
            var vault = try loadVaultOnIPCQueue()
            transform(&vault)
            try persistVaultOnIPCQueue(vault)
        }
    }

    private func loadVaultOnIPCQueue() throws -> KeychainSecretsVaultPayload {
        let key = vaultCacheKey
        if let cached = Self.unlockedVaultCache.withLock({ $0[key] }) {
            return cached
        }

        let query = vaultQuery
        let existsStatus = backend.exists(query)
        if existsStatus == errSecItemNotFound {
            let emptyVault = KeychainSecretsVaultPayload()
            Self.unlockedVaultCache.withLock { $0[key] = emptyVault }
            return emptyVault
        }
        guard existsStatus == errSecSuccess else {
            throw KeychainError.osStatusError(existsStatus, message: KeychainServiceTokens.existsErrorPrefix)
        }

        let (status, rawData) = backend.copyMatching(query)
        if status == errSecItemNotFound {
            let emptyVault = KeychainSecretsVaultPayload()
            Self.unlockedVaultCache.withLock { $0[key] = emptyVault }
            return emptyVault
        }
        guard status == errSecSuccess else {
            throw KeychainError.osStatusError(status, message: KeychainServiceTokens.loadErrorPrefix)
        }
        guard let rawData,
              let decoded = try? JSONDecoder().decode(KeychainSecretsVaultPayload.self, from: rawData) else {
            throw KeychainError.unexpectedDataFormat
        }

        Self.unlockedVaultCache.withLock { $0[key] = decoded }
        return decoded
    }

    private func persistVaultOnIPCQueue(_ vault: KeychainSecretsVaultPayload) throws {
        let key = vaultCacheKey
        let query = vaultQuery

        if vault.isEmpty {
            let deleteStatus = backend.delete(query)
            guard deleteStatus == errSecSuccess || deleteStatus == errSecItemNotFound else {
                throw KeychainError.osStatusError(deleteStatus, message: KeychainServiceTokens.deleteErrorPrefix)
            }
            Self.unlockedVaultCache.withLock { $0[key] = vault }
            return
        }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(vault)

        let updateStatus = backend.update(query, data)
        if updateStatus == errSecItemNotFound {
            let addStatus = backend.add(query, data)
            guard addStatus == errSecSuccess else {
                throw KeychainError.osStatusError(addStatus, message: KeychainServiceTokens.saveErrorPrefix)
            }
        } else if updateStatus != errSecSuccess {
            throw KeychainError.osStatusError(updateStatus, message: KeychainServiceTokens.updateErrorPrefix)
        }

        Self.unlockedVaultCache.withLock { $0[key] = vault }
    }

    private var vaultQuery: [String: String] {
        [
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: accountName
        ]
    }

    private var vaultCacheKey: String {
        "\(serviceName)\(KeychainServiceTokens.cacheKeySeparator)\(accountName)"
    }
}
