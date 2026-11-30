// ABOUTME: DesignSystem/Localization/LanguageManager.swift
// ROLE: Реактивный @Observable менеджер локализации на базе Bundle.module и профиля приложения.
// BOUNDARIES: Запрещены обращения к Bundle.main, визуальным компонентам и слоям Engine/PresentationState.
// CONTEXT: Обеспечивает переключение системного языка интерфейса (EN/RU) в реальном времени во всех UI-слоях.

package import Domain
package import Foundation
package import Observation

/// Псевдоним типа кода языка для бесшовного использования в UI-модулях.
package typealias AppLanguage = AppLanguageCode

/// Реактивный источник истины для активного языка интерфейса, локали форматирования и `.lproj`-бандла пакета.
@Observable
package final class LanguageManager {
    private enum Tokens {
        static let lprojExtension = "lproj"
    }

    /// Дефолтный экземпляр для статических вызовов и превью без привязки к профилю пользователя.
    package static let shared = LanguageManager()

    @ObservationIgnored
    private let profileStore: any AppProfileStoring?

    @ObservationIgnored
    private let preferredLanguagesOverride: [String]?

    /// Выбранный режим языка приложения с автоматической записью в `AppProfileStoring`.
    package var currentLanguage: AppLanguageCode {
        didSet {
            profileStore?.languageCode = currentLanguage
        }
    }

    /// Создаёт менеджер локализации с опциональным хранилищем профиля и инжектируемым списком системных языков для
    /// тестов.
    package init(
        profileStore: any AppProfileStoring? = nil,
        defaultLanguage: AppLanguageCode = .system,
        preferredLanguages: [String]? = nil
    ) {
        self.profileStore = profileStore
        self.preferredLanguagesOverride = preferredLanguages
        self.currentLanguage = profileStore?.languageCode ?? defaultLanguage
    }

    /// Двухбуквенный код фактически активного языка (`"en"` или `"ru"`), вычисленный с учётом системных предпочтений
    /// BCP-47.
    package var resolvedLanguageCode: String {
        switch currentLanguage {
        case .english:
            return AppLanguageCode.english.rawValue
        case .russian:
            return AppLanguageCode.russian.rawValue
        case .system:
            let candidates = preferredLanguagesOverride ?? Locale.preferredLanguages
            for candidate in candidates {
                let normalized = candidate.lowercased()
                if normalized.hasPrefix(AppLanguageCode.russian.rawValue) {
                    return AppLanguageCode.russian.rawValue
                }
                if normalized.hasPrefix(AppLanguageCode.english.rawValue) {
                    return AppLanguageCode.english.rawValue
                }
            }
            return AppLanguageCode.english.rawValue
        }
    }

    /// Актуальная локаль `Locale` для передачи в `.environment(\.locale, ...)` и строкового форматирования.
    package var activeLocale: Locale {
        _ = currentLanguage
        switch currentLanguage {
        case .system:
            if preferredLanguagesOverride != nil {
                return Locale(identifier: resolvedLanguageCode)
            }
            return Locale.autoupdatingCurrent
        case .english, .russian:
            return Locale(identifier: currentLanguage.rawValue)
        }
    }

    /// Активный `.lproj`-бандл внутри `Bundle.module` с безопасным фолбэком на `Bundle.module`.
    package var activeBundle: Bundle {
        _ = currentLanguage
        let code = resolvedLanguageCode
        if let path = Bundle.module.path(forResource: code, ofType: Tokens.lprojExtension),
           let bundle = Bundle(path: path) {
            return bundle
        }
        return Bundle.module
    }

    /// Возвращает локализованную строку по ключу из `Localizable.xcstrings`, регистрируя чтение `currentLanguage` для
    /// `@Observable`.
    package func localized(_ key: String) -> String {
        _ = currentLanguage
        return activeBundle.localizedString(forKey: key, value: nil, table: nil)
    }

    /// Возвращает отформатированную локализованную строку с учётом активной локали.
    package func localizedFormat(_ key: String, _ arguments: any CVarArg...) -> String {
        localizedFormatArguments(key, arguments: arguments)
    }

    func localizedFormatArguments(_ key: String, arguments: [any CVarArg]) -> String {
        let format = localized(key)
        // Аргументы CVarArg передаются из типобезопасных обёрток AppStrings и соответствуют плейсхолдерам в
        // Localizable.xcstrings.
        return unsafe String(format: format, locale: activeLocale, arguments: arguments)
    }
}
