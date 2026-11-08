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

/// Ошибки при работе с системной связкой ключей macOS Keychain (`AC-2`).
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

/// Продакшн-хранилище API-ключей исключительно в системной связке ключей macOS (`Security.framework`).
/// Никогда не сохраняет секреты на диск в открытом виде; использует только краткоживущий in-memory кэш процесса
/// для предотвращения повторных вызовов `SecItemCopyMatching` на промежуточных шагах одного сеанса (`AC-2`).
nonisolated public struct MacOSKeychainService: LLMKeychainStoring, Sendable {
    private enum Tokens {
        static let cacheSeparator = ":"
    }

    /// Потокобезопасный in-memory кэш ключей только в оперативной памяти процесса (без записи на диск).
    private static let runtimeCache = Mutex<[String: String]>([:])

    /// Имя сервиса в Keychain (`SandboxTokens.keychainLLMServiceName`).
    public let serviceName: String

    /// Опциональный фолбэк на хранилище в памяти при работе в тестовом или изолированном профиле.
    private let fallbackInMemoryStore: InMemoryKeychainStore?

    public init(
        serviceName: String = SandboxTokens.keychainLLMServiceName,
        useInMemoryWhenProfileOverridden: Bool = true,
        customInMemoryStore: InMemoryKeychainStore? = nil
    ) {
        self.serviceName = serviceName

        if let customInMemoryStore {
            self.fallbackInMemoryStore = customInMemoryStore
        } else if useInMemoryWhenProfileOverridden,
                  SandboxTokens.isRunningInIsolatedTestEnvironment {
            self.fallbackInMemoryStore = .shared
        } else {
            self.fallbackInMemoryStore = nil
        }
    }

    /// Сохраняет или обновляет API-ключ в системном macOS Keychain по идентификатору модели `modelID`.
    public func saveAPIKey(_ apiKey: String, forModelID modelID: UUID) throws {
        if let fallbackInMemoryStore {
            try fallbackInMemoryStore.saveAPIKey(apiKey, forModelID: modelID)
            return
        }

        let data = Data(apiKey.utf8)
        let query = baseKeychainQuery(for: modelID)
        let attributesToUpdate: [String: Any] = [
            kSecValueData as String: data
        ]

        let updateStatus = SecItemUpdate(query as CFDictionary, attributesToUpdate as CFDictionary)
        if updateStatus == errSecItemNotFound {
            var addQuery = query
            addQuery[kSecValueData as String] = data
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
            guard addStatus == errSecSuccess else {
                throw KeychainError.osStatusError(addStatus, message: "Failed to save API key to macOS Keychain")
            }
        } else if updateStatus != errSecSuccess {
            throw KeychainError.osStatusError(updateStatus, message: "Failed to update API key in macOS Keychain")
        }

        let cacheKey = makeCacheKey(for: modelID)
        Self.runtimeCache.withLock { $0[cacheKey] = apiKey }
    }

    /// Загружает API-ключ из системного macOS Keychain по идентификатору модели `modelID` (с кэшированием в RAM на время работы процесса).
    public func loadAPIKey(forModelID modelID: UUID) throws -> String? {
        if let fallbackInMemoryStore {
            return try fallbackInMemoryStore.loadAPIKey(forModelID: modelID)
        }

        let cacheKey = makeCacheKey(for: modelID)
        if let cached = Self.runtimeCache.withLock({ $0[cacheKey] }) {
            return cached
        }

        var query = baseKeychainQuery(for: modelID)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)

        if status == errSecItemNotFound {
            return nil
        }

        guard status == errSecSuccess else {
            throw KeychainError.osStatusError(status, message: "Failed to load API key from macOS Keychain")
        }

        guard let data = result as? Data, let apiKey = String(data: data, encoding: .utf8) else {
            throw KeychainError.unexpectedDataFormat
        }

        Self.runtimeCache.withLock { $0[cacheKey] = apiKey }
        return apiKey
    }

    /// Удаляет API-ключ из системного macOS Keychain и очищает его из оперативного кэша процесса.
    public func deleteAPIKey(forModelID modelID: UUID) throws {
        if let fallbackInMemoryStore {
            try fallbackInMemoryStore.deleteAPIKey(forModelID: modelID)
            return
        }

        let cacheKey = makeCacheKey(for: modelID)
        Self.runtimeCache.withLock { _ = $0.removeValue(forKey: cacheKey) }

        let query = baseKeychainQuery(for: modelID)
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.osStatusError(status, message: "Failed to delete API key from macOS Keychain")
        }
    }

    private func makeCacheKey(for modelID: UUID) -> String {
        "\(serviceName)\(Tokens.cacheSeparator)\(modelID.uuidString)"
    }

    private func baseKeychainQuery(for modelID: UUID) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: modelID.uuidString
        ]
    }
}
