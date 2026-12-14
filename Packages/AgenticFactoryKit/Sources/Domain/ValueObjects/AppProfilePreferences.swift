// ABOUTME: Domain/ValueObjects/AppProfilePreferences.swift
// ROLE: Доменные перечисления визуальной темы (AppThemeMode) и языка интерфейса (AppLanguageCode) профиля пользователя.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit, локализованные заголовки AppStrings и обращения к UserDefaults.
// CONTEXT: Пользовательские настройки темы оформления и языка интерфейса без зависимостей от платформенных фреймворков.

import Foundation

private enum AppProfilePreferenceTokens {
    static let canonicalDarkAlias = "dark"
    static let invalidThemePrefix = "Unsupported AppThemeMode raw value: "
}

/// Режим цветовой темы приложения с сохранением бинарной совместимости rawValue с унаследованным профилем UserDefaults.
package enum AppThemeMode: String, Sendable, Equatable, Hashable, CaseIterable, Identifiable {
    case system
    case light
    case dark = "warmGraphite"

    /// Канонический псевдоним тёмной графитовой палитры для обратной совместимости.
    package static let warmGraphite: Self = .dark

    /// Детерминированный порядок отображения режимов в переключателе настроек.
    package static let pickerOrder: [Self] = [.system, .light, .dark]

    package var id: String {
        rawValue
    }
}

/// Вариант светлой цветовой палитры приложения.
package enum AppLightThemeVariant: String, Sendable, Equatable, Hashable, Codable, CaseIterable, Identifiable {
    case classic = "light"
    case parchment

    /// Значение по умолчанию для новых и унаследованных профилей.
    package static let defaultValue: Self = .classic

    package var id: String {
        rawValue
    }
}

/// Вариант тёмной цветовой палитры приложения.
package enum AppDarkThemeVariant: String, Sendable, Equatable, Hashable, Codable, CaseIterable, Identifiable {
    case warmGraphite
    case blueprint

    /// Значение по умолчанию для новых и унаследованных профилей.
    package static let defaultValue: Self = .warmGraphite

    package var id: String {
        rawValue
    }
}

extension AppThemeMode: Codable {
    package init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        if let exact = Self(rawValue: raw) {
            self = exact
        } else if raw == AppProfilePreferenceTokens.canonicalDarkAlias {
            self = .dark
        } else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "\(AppProfilePreferenceTokens.invalidThemePrefix)\(raw)"
            )
        }
    }

    package func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// Выбранный языковой режим приложения с сохранением совместимости кодов BCP-47 (`en`, `ru`) и системного режима
/// (`system`).
package enum AppLanguageCode: String, Sendable, Equatable, Hashable, Codable, CaseIterable, Identifiable {
    case system
    case english = "en"
    case russian = "ru"

    package var id: String {
        rawValue
    }

    /// Возвращает явный идентификатор локали BCP-47 либо `nil`, если выбран автоматический системный язык macOS.
    package var localeIdentifier: String? {
        switch self {
        case .system:
            nil
        case .english, .russian:
            rawValue
        }
    }

    /// Вычисляет фактический язык интерфейса (`.english` или `.russian`) с учётом системных предпочтений BCP-47.
    package func resolved(preferredLanguages: [String] = Locale.preferredLanguages) -> Self {
        switch self {
        case .english:
            return .english
        case .russian:
            return .russian
        case .system:
            for candidate in preferredLanguages {
                let normalized = candidate.lowercased()
                if normalized.hasPrefix(Self.russian.rawValue) {
                    return .russian
                }
                if normalized.hasPrefix(Self.english.rawValue) {
                    return .english
                }
            }
            return .english
        }
    }
}
