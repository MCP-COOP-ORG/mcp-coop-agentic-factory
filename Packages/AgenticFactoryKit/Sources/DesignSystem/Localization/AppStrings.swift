// ABOUTME: DesignSystem/Localization/AppStrings.swift
// ROLE: Тонкая точка входа каталога локализации с базовыми резолверами, названиями языков и строками Smoke-стенда.
// BOUNDARIES: Запрещено сваливать сюда доменные переводы — они выносятся в тематические расширения AppStrings+<Contour>.swift.
// CONTEXT: spec/phase-3a-state-and-adapters-sdd.md (Раздел 4, Слайс 3A.1)

package import Domain
import Foundation

/// Корневое пространство имён типизированной локализации приложения поверх `Bundle.module`.
package enum AppStrings {
    private enum Tokens {
        static let languageSystemKey = "language.system.title"
        static let languageSystemDefault = "System Default"
        static let languageEnglishKey = "language.english.title"
        static let languageEnglishDefault = "English"
        static let languageRussianKey = "language.russian.title"
        static let languageRussianDefault = "Russian (Русский)"
    }

    /// Базовый резолвер ключа из переданного `LanguageManager` или дефолтного `LanguageManager.shared`.
    package static func tr(_ key: String, default defaultValue: String, manager: LanguageManager? = nil) -> String {
        (manager ?? .shared).localized(key, defaultValue: defaultValue)
    }

    /// Форматирующий резолвер ключа с подстановкой позиционных аргументов `CVarArg`.
    package static func trFormat(
        _ key: String,
        default defaultValue: String,
        manager: LanguageManager? = nil,
        _ arguments: any CVarArg...
    ) -> String {
        (manager ?? .shared).localizedFormatArguments(key, defaultValue: defaultValue, arguments: arguments)
    }

    /// Возвращает локализованное название режима языка для селекторов настроек.
    package static func languageTitle(_ code: AppLanguageCode, manager: LanguageManager? = nil) -> String {
        switch code {
        case .system:
            return tr(Tokens.languageSystemKey, default: Tokens.languageSystemDefault, manager: manager)
        case .english:
            return tr(Tokens.languageEnglishKey, default: Tokens.languageEnglishDefault, manager: manager)
        case .russian:
            return tr(Tokens.languageRussianKey, default: Tokens.languageRussianDefault, manager: manager)
        }
    }
}
