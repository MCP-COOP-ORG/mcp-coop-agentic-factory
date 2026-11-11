//
//  AppProfileStore.swift
//  MCP Coop: Agentic Factory
//  Core/Persistence
//  Единое типизированное хранилище пользовательского профиля и настроек приложения (SOLID / DRY / Zero Magic Strings)
//

import Foundation

/// Контракт хранилища профиля настроек приложения (Dependency Inversion Principle).
@MainActor
public protocol AppProfileStoring: AnyObject {
    var themeType: ThemeType { get set }
    var language: AppLanguage { get set }
    var engineeringMode: AgentEngineeringMode { get set }
    var contextGraphMode: AgentContextGraphMode { get set }
    var apiRateLimitMode: AgentAPIRateLimitMode { get set }
    var sandboxRoutingPolicy: SandboxRoutingPolicy { get set }
    var trustedHookDigests: Set<String> { get set }
    var lastActiveSessionID: UUID? { get set }
    var autoCleanEmptyScratchSessions: Bool { get set }
    var externalIDE: ExternalIDESelection? { get set }
    func isHookDigestTrusted(_ sha256Hex: String) -> Bool
    func trustHookDigest(_ sha256Hex: String)
    func resetToDefaults()
}

public extension AppProfileStoring {
    var externalIDE: ExternalIDESelection? {
        get { nil }
        set {}
    }

    var engineeringMode: AgentEngineeringMode {
        get { .graph }
        set {}
    }

    var contextGraphMode: AgentContextGraphMode {
        get { .enabled }
        set {}
    }

    var apiRateLimitMode: AgentAPIRateLimitMode {
        get { .unlimited }
        set {}
    }

    var sandboxRoutingPolicy: SandboxRoutingPolicy {
        get { .autoHybrid }
        set {}
    }
}

/// Универсальное хранилище настроек профиля приложения поверх `UserDefaults`.
/// Все параметры имеют системные значения по умолчанию (`.system`) и автоматически восстанавливаются при запуске.
@MainActor
public final class AppProfileStore: AppProfileStoring {
    public static let shared = AppProfileStore()
    public static let defaultAutoCleanEmptyScratchSessions = true

    /// Типизированные ключи профиля настроек (Zero Magic Strings).
    public enum StorageKey: String, CaseIterable, Sendable {
        case themeType = "app.profile.themeType"
        case language = "app.profile.language"
        case engineeringMode = "app.profile.engineeringMode"
        case contextGraphMode = "app.profile.contextGraphMode"
        case apiRateLimitMode = "app.profile.apiRateLimitMode"
        case sandboxRoutingPolicy = "app.profile.sandboxRoutingPolicy"
        case trustedHookDigests = "app.profile.trustedHookDigests"
        case lastActiveSessionID = "app.profile.lastActiveSessionID"
        case autoCleanEmptyScratchSessions = "app.profile.autoCleanEmptyScratchSessions"
        case externalIDE = "app.profile.externalIDE"
    }

    private let userDefaults: UserDefaults

    public init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
    }

    /// Выбранный режим визуальной темы (по умолчанию `.system`).
    public var themeType: ThemeType {
        get { value(forKey: .themeType, default: .system) }
        set { setValue(newValue, forKey: .themeType) }
    }

    /// Выбранный режим языка интерфейса (по умолчанию `.system`).
    public var language: AppLanguage {
        get { value(forKey: .language, default: .system) }
        set { setValue(newValue, forKey: .language) }
    }

    /// Выбранный режим исполнения когнитивного пайплайна (Loop vs Graph, по умолчанию `.graph` — `SDD AC-9`).
    public var engineeringMode: AgentEngineeringMode {
        get { value(forKey: .engineeringMode, default: .graph) }
        set { setValue(newValue, forKey: .engineeringMode) }
    }

    /// Выбранный режим доступности графа контекста `.context/` и инструмента `query_context` для агента (Enabled vs Disabled, по умолчанию `.enabled` — `SDD AC-11`).
    public var contextGraphMode: AgentContextGraphMode {
        get { value(forKey: .contextGraphMode, default: .enabled) }
        set { setValue(newValue, forKey: .contextGraphMode) }
    }

    /// Единый режим работы с лимитами API провайдеров LLM (Unlimited vs Rate-Limited, по умолчанию `.unlimited` — `SDD AC-13`).
    public var apiRateLimitMode: AgentAPIRateLimitMode {
        get { value(forKey: .apiRateLimitMode, default: .unlimited) }
        set { setValue(newValue, forKey: .apiRateLimitMode) }
    }

    /// Политика гибридной маршрутизации команд между `Seatbelt` и `Micro-VM` (по умолчанию `.autoHybrid` — `AC-5`, `AC-7`).
    public var sandboxRoutingPolicy: SandboxRoutingPolicy {
        get { value(forKey: .sandboxRoutingPolicy, default: .autoHybrid) }
        set { setValue(newValue, forKey: .sandboxRoutingPolicy) }
    }

    /// Реестр доверенных SHA-256 дайджестов внешних скриптов хуков (`AC-9`).
    public var trustedHookDigests: Set<String> {
        get {
            let stored = userDefaults.stringArray(forKey: StorageKey.trustedHookDigests.rawValue) ?? []
            return Set(stored.map { $0.lowercased() })
        }
        set {
            let normalized = newValue.map { $0.lowercased() }.sorted()
            userDefaults.set(normalized, forKey: StorageKey.trustedHookDigests.rawValue)
        }
    }

    /// Проверяет, входит ли указанный SHA-256 дайджест в реестр доверенных скриптов.
    public func isHookDigestTrusted(_ sha256Hex: String) -> Bool {
        trustedHookDigests.contains(sha256Hex.lowercased())
    }

    /// Добавляет SHA-256 дайджест скрипта хука в реестр доверенных.
    public func trustHookDigest(_ sha256Hex: String) {
        var current = trustedHookDigests
        current.insert(sha256Hex.lowercased())
        trustedHookDigests = current
    }

    /// Идентификатор последней активной сессии для автоматического восстановления при перезапуске приложения.
    public var lastActiveSessionID: UUID? {
        get {
            guard let raw = userDefaults.string(forKey: StorageKey.lastActiveSessionID.rawValue) else {
                return nil
            }
            return UUID(uuidString: raw)
        }
        set {
            if let newValue {
                userDefaults.set(newValue.uuidString, forKey: StorageKey.lastActiveSessionID.rawValue)
            } else {
                userDefaults.removeObject(forKey: StorageKey.lastActiveSessionID.rawValue)
            }
        }
    }

    /// Флаг автоматического удаления пустых `Scratch`-папок (без промптов и пользовательских файлов) при закрытии сессии.
    public var autoCleanEmptyScratchSessions: Bool {
        get {
            guard userDefaults.object(forKey: StorageKey.autoCleanEmptyScratchSessions.rawValue) != nil else {
                return Self.defaultAutoCleanEmptyScratchSessions
            }
            return userDefaults.bool(forKey: StorageKey.autoCleanEmptyScratchSessions.rawValue)
        }
        set {
            userDefaults.set(newValue, forKey: StorageKey.autoCleanEmptyScratchSessions.rawValue)
        }
    }

    /// Выбранная внешняя среда разработки (IDE) для открытия файлов и рабочих каталогов (`AC-6`).
    public var externalIDE: ExternalIDESelection? {
        get {
            guard let data = userDefaults.data(forKey: StorageKey.externalIDE.rawValue) else {
                return nil
            }
            return try? JSONDecoder().decode(ExternalIDESelection.self, from: data)
        }
        set {
            if let newValue {
                if let encoded = try? JSONEncoder().encode(newValue) {
                    userDefaults.set(encoded, forKey: StorageKey.externalIDE.rawValue)
                }
            } else {
                userDefaults.removeObject(forKey: StorageKey.externalIDE.rawValue)
            }
        }
    }

    /// Сбрасывает все сохранённые настройки профиля к системным значениям по умолчанию.
    public func resetToDefaults() {
        for key in StorageKey.allCases {
            userDefaults.removeObject(forKey: key.rawValue)
        }
    }

    // MARK: - Универсальные generic-методы чтения и записи (DRY)

    private func value<T: RawRepresentable>(
        forKey key: StorageKey,
        default defaultValue: T
    ) -> T where T.RawValue == String {
        guard let raw = userDefaults.string(forKey: key.rawValue),
              let resolved = T(rawValue: raw) else {
            return defaultValue
        }
        return resolved
    }

    private func setValue<T: RawRepresentable>(
        _ newValue: T,
        forKey key: StorageKey
    ) where T.RawValue == String {
        userDefaults.set(newValue.rawValue, forKey: key.rawValue)
    }
}
