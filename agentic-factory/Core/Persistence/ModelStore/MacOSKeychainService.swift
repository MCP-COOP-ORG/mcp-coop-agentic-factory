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
                  let override = ProcessInfo.processInfo.environment[SandboxTokens.envKeyProfileRootOverride],
                  !override.isEmpty {
            self.fallbackInMemoryStore = .shared
        } else {
            self.fallbackInMemoryStore = nil
        }
    }

    /// Сохраняет API-ключ в связку ключей под аккаунтом `modelID.uuidString`.
    public func saveAPIKey(_ apiKey: String, forModelID modelID: UUID) throws {
        if let fallbackInMemoryStore {
            try fallbackInMemoryStore.saveAPIKey(apiKey, forModelID: modelID)
            return
        }

        let account = modelID.uuidString

        // Удаляем предыдущую запись, если она уже существовала
        let deleteQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(deleteQuery as CFDictionary)

        // Добавляем новую запись с флагом kSecAttrAccessibleAfterFirstUnlock
        let addQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: account,
            kSecValueData as String: Data(apiKey.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
        ]

        let status = SecItemAdd(addQuery as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw KeychainError.osStatusError(status, message: "Failed to save API key to macOS Keychain")
        }
    }

    /// Загружает API-ключ из связки ключей по идентификатору модели `modelID`.
    public func loadAPIKey(forModelID modelID: UUID) throws -> String? {
        if let fallbackInMemoryStore {
            return try fallbackInMemoryStore.loadAPIKey(forModelID: modelID)
        }

        let account = modelID.uuidString
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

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

        return apiKey
    }

    /// Удаляет API-ключ из связки ключей по идентификатору модели `modelID`.
    public func deleteAPIKey(forModelID modelID: UUID) throws {
        if let fallbackInMemoryStore {
            try fallbackInMemoryStore.deleteAPIKey(forModelID: modelID)
            return
        }

        let account = modelID.uuidString
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: account
        ]

        let status = SecItemDelete(query as CFDictionary)
        if status == errSecItemNotFound || status == errSecSuccess {
            return
        }

        throw KeychainError.osStatusError(status, message: "Failed to delete API key from macOS Keychain")
    }
}
