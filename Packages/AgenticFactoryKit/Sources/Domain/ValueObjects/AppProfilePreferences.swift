// ABOUTME: Domain/ValueObjects/AppProfilePreferences.swift
// ROLE: Доменные перечисления визуальной темы (AppThemeMode) и языка интерфейса (AppLanguageCode) профиля пользователя.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit, локализованные заголовки AppStrings и обращения к UserDefaults.
// CONTEXT: spec/phase-2-headless-engine-sdd.md (Раздел 4, Слайс 2.1)

private enum AppProfilePreferenceTokens {
    static let systemRawValue = "system"
    static let lightRawValue = "light"
    static let legacyDarkRawValue = "warmGraphite"
    static let canonicalDarkAlias = "dark"
    static let englishRawValue = "en"
    static let russianRawValue = "ru"
    static let invalidThemePrefix = "Unsupported AppThemeMode raw value: "
}

/// Режим цветовой темы приложения с сохранением бинарной совместимости rawValue с унаследованным профилем UserDefaults.
package enum AppThemeMode: String, Sendable, Equatable, Hashable, CaseIterable, Identifiable {
    case system = "system"
    case light = "light"
    case dark = "warmGraphite"

    /// Канонический псевдоним тёмной графитовой палитры для обратной совместимости.
    package static let warmGraphite: Self = .dark

    /// Детерминированный порядок отображения режимов в переключателе настроек.
    package static let pickerOrder: [Self] = [.system, .light, .dark]

    package var id: String { rawValue }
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

/// Выбранный языковой режим приложения с сохранением совместимости кодов BCP-47 (`en`, `ru`) и системного режима (`system`).
package enum AppLanguageCode: String, Sendable, Equatable, Hashable, Codable, CaseIterable, Identifiable {
    case system = "system"
    case english = "en"
    case russian = "ru"

    package var id: String { rawValue }

    /// Возвращает явный идентификатор локали BCP-47 либо `nil`, если выбран автоматический системный язык macOS.
    package var localeIdentifier: String? {
        switch self {
        case .system:
            return nil
        case .english, .russian:
            return rawValue
        }
    }
}
