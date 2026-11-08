//
//  MacOSKeychainService.swift
//  MCP Coop: Agentic Factory
//  Core/Persistence/ModelStore
//  Безопасное хранилище API-ключей моделей в системном macOS Keychain с поддержкой тестового InMemory-хранилища (AC-2 / Sendable / Zero Magic)
//  Навигация для ИИ (Related Files):
//  - Контракт Keychain-хранилища: Domain/Contracts/RuntimeContracts.swift
//  - Системные токены сервиса: Core/Sandbox/Boundary/SandboxTokens.swift
//

import Foundation
import Security
import Synchronization

// MARK: - Ошибки Keychain (KeychainError)

/// Ошибки при работе с системным связкой ключей macOS Keychain (`AC-2`).
public enum KeychainError: Error, LocalizedError, Sendable, Equatable {
    case osStatusError(OSStatus, message: String)
    case unexpectedDataFormat

    public var errorDescription: String? {
        switch self {
        case let .osStatusError(status, message):
            let secMessage = (SecCopyErrorMessageString(status, nil) as String?) ?? "OSStatus \(status)"
            return "\(message): \(secMessage) (\(status))"
        case .unexpectedDataFormat:
            return "Unexpected data format returned from Keychain."
        }
    }
}

// MARK: - Тестовое потокобезопасное InMemory-хранилище (InMemoryKeychainStore)

/// Потокобезопасная реализация `LLMKeychainStoring` в оперативной памяти на базе `Synchronization.Mutex`.
/// Применяется в юнит- и UI-тестах для изоляции от системного окна разрешений macOS Keychain.
nonisolated public final class InMemoryKeychainStore: LLMKeychainStoring, Sendable {
    private let storage = Mutex<[UUID: String]>([:])

    /// Глобальный разделяемый инстанс для тестовых профилей окружения.
    public static let shared = InMemoryKeychainStore()

    public init() {}

    /// Сохраняет ключ в памяти по идентификатору модели.
    public func saveAPIKey(_ apiKey: String, forModelID modelID: UUID) throws {
        storage.withLock { $0[modelID] = apiKey }
    }

    /// Загружает сохранённый ключ из памяти.
    public func loadAPIKey(forModelID modelID: UUID) throws -> String? {
        storage.withLock { $0[modelID] }
    }

    /// Удаляет сохранённый ключ из памяти.
    public func deleteAPIKey(forModelID modelID: UUID) throws {
        storage.withLock { _ = $0.removeValue(forKey: modelID) }
    }

    /// Полностью очищает все ключи в тестовом хранилище.
    public func reset() {
        storage.withLock { $0.removeAll() }
    }

    /// Количество ключей, хранящихся в памяти (для тестов).
    public var count: Int {
        storage.withLock { $0.count }
    }
}

// MARK: - Реализация для macOS Keychain (MacOSKeychainService)

/// Продакшн-хранилище API-ключей в связке ключей macOS (`Security.framework`).
/// При установленной переменной `MCP_COOP_PROFILE_ROOT` автоматически переключается
/// на `InMemoryKeychainStore.shared`, исключая системные модальные запросы пароля в тестах (`AC-2`).
nonisolated public struct MacOSKeychainService: LLMKeychainStoring, Sendable {
    private enum Tokens {
        static let cacheSeparator = ":"
        static let missingKeySentinel = ""
    }

    /// Потокобезопасный in-memory кэш ключей на время жизни процесса (исключает повторные обращения к Keychain на каждом шаге ReAct/Graph).
    private static let runtimeCache = Mutex<[String: String]>([:])

    /// Имя сервиса в Keychain (`SandboxTokens.keychainLLMServiceName`).
    public let serviceName: String

    /// Корневая домашняя директория для локального защищённого хранилища `llm-keys.json` (`0o600`).
    private let homeDirectoryURL: URL

    /// Опциональный фолбэк на хранилище в памяти при работе в тестовом или изолированном профиле.
    private let fallbackInMemoryStore: InMemoryKeychainStore?

    public init(
        serviceName: String = SandboxTokens.keychainLLMServiceName,
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser,
        useInMemoryWhenProfileOverridden: Bool = true,
        customInMemoryStore: InMemoryKeychainStore? = nil
    ) {
        self.serviceName = serviceName
        self.homeDirectoryURL = homeDirectoryURL

        if let customInMemoryStore {
            self.fallbackInMemoryStore = customInMemoryStore
        } else if useInMemoryWhenProfileOverridden,
                  SandboxTokens.isRunningInIsolatedTestEnvironment {
            self.fallbackInMemoryStore = .shared
        } else {
            self.fallbackInMemoryStore = nil
        }
    }

    /// Сохраняет API-ключ в локальное защищённое хранилище `0o600` (`~/.mcp-coop/config/llm-keys.json`) и оперативный кэш процесса.
    public func saveAPIKey(_ apiKey: String, forModelID modelID: UUID) throws {
        if let fallbackInMemoryStore {
            try fallbackInMemoryStore.saveAPIKey(apiKey, forModelID: modelID)
            return
        }

        let cacheKey = makeCacheKey(for: modelID)
        Self.runtimeCache.withLock { $0[cacheKey] = apiKey }
        try saveKeyToLocalVault(apiKey, forModelID: modelID)
    }

    /// Загружает API-ключ по идентификатору модели `modelID` (сначала из in-memory кэша и `0o600` vault-файла, с однократной авто-миграцией из системного Keychain).
    public func loadAPIKey(forModelID modelID: UUID) throws -> String? {
        if let fallbackInMemoryStore {
            return try fallbackInMemoryStore.loadAPIKey(forModelID: modelID)
        }

        let cacheKey = makeCacheKey(for: modelID)
        if let cached = Self.runtimeCache.withLock({ $0[cacheKey] }) {
            return cached.isEmpty ? nil : cached
        }

        if let vaultKey = loadKeyFromLocalVault(forModelID: modelID), !vaultKey.isEmpty {
            Self.runtimeCache.withLock { $0[cacheKey] = vaultKey }
            return vaultKey
        }

        // Однократная миграция из системного macOS Keychain (если ключ был сохранён в предыдущих сборках)
        var query = baseKeychainQuery(for: modelID)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)

        if status == errSecItemNotFound {
            Self.runtimeCache.withLock { $0[cacheKey] = Tokens.missingKeySentinel }
            return nil
        }

        guard status == errSecSuccess else {
            throw KeychainError.osStatusError(status, message: "Failed to load API key from macOS Keychain")
        }

        guard let data = result as? Data, let apiKey = String(data: data, encoding: .utf8) else {
            throw KeychainError.unexpectedDataFormat
        }

        Self.runtimeCache.withLock { $0[cacheKey] = apiKey }
        try? saveKeyToLocalVault(apiKey, forModelID: modelID)
        return apiKey
    }

    /// Удаляет API-ключ по идентификатору модели `modelID` из кэша, локального `0o600` хранилища и системного Keychain.
    public func deleteAPIKey(forModelID modelID: UUID) throws {
        if let fallbackInMemoryStore {
            try fallbackInMemoryStore.deleteAPIKey(forModelID: modelID)
            return
        }

        let cacheKey = makeCacheKey(for: modelID)
        Self.runtimeCache.withLock { _ = $0.removeValue(forKey: cacheKey) }
        try? deleteKeyFromLocalVault(forModelID: modelID)

        let query = baseKeychainQuery(for: modelID)
        let status = SecItemDelete(query as CFDictionary)
        if status == errSecItemNotFound || status == errSecSuccess || status == errSecInteractionNotAllowed {
            return
        }
    }

    private func makeCacheKey(for modelID: UUID) -> String {
        "\(serviceName)\(Tokens.cacheSeparator)\(modelID.uuidString)"
    }

    private var vaultFileURL: URL {
        SandboxTokens.llmKeysVaultFileURL(homeDirectoryURL: homeDirectoryURL)
    }

    private func loadKeyFromLocalVault(forModelID modelID: UUID) -> String? {
        guard let dict = try? SandboxTokens.loadJSONConfig(
            from: vaultFileURL,
            defaultValue: [String: String](),
            persistDefaultIfMissing: false
        ) else {
            return nil
        }
        return dict[modelID.uuidString]
    }

    private func saveKeyToLocalVault(_ apiKey: String, forModelID modelID: UUID) throws {
        var dict = (try? SandboxTokens.loadJSONConfig(
            from: vaultFileURL,
            defaultValue: [String: String](),
            persistDefaultIfMissing: false
        )) ?? [:]
        dict[modelID.uuidString] = apiKey
        try SandboxTokens.saveJSONConfig(dict, to: vaultFileURL)
        try? FileManager.default.setAttributes(
            [.posixPermissions: SandboxTokens.ownerOnlyFilePermissions],
            ofItemAtPath: vaultFileURL.path
        )
    }

    private func deleteKeyFromLocalVault(forModelID modelID: UUID) throws {
        guard FileManager.default.fileExists(atPath: vaultFileURL.path) else { return }
        var dict = (try? SandboxTokens.loadJSONConfig(
            from: vaultFileURL,
            defaultValue: [String: String](),
            persistDefaultIfMissing: false
        )) ?? [:]
        dict.removeValue(forKey: modelID.uuidString)
        try SandboxTokens.saveJSONConfig(dict, to: vaultFileURL)
        try? FileManager.default.setAttributes(
            [.posixPermissions: SandboxTokens.ownerOnlyFilePermissions],
            ofItemAtPath: vaultFileURL.path
        )
    }

    private func baseKeychainQuery(for modelID: UUID) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: modelID.uuidString
        ]
    }
}
