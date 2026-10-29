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
    func resetToDefaults()
}

/// Универсальное хранилище настроек профиля приложения поверх `UserDefaults`.
/// Все параметры имеют системные значения по умолчанию (`.system`) и автоматически восстанавливаются при запуске.
@MainActor
public final class AppProfileStore: AppProfileStoring {
    public static let shared = AppProfileStore()

    /// Типизированные ключи профиля настроек (Zero Magic Strings).
    public enum StorageKey: String, CaseIterable, Sendable {
        case themeType = "app.profile.themeType"
        case language = "app.profile.language"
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
