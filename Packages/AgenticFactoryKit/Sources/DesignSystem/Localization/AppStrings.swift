// ABOUTME: DesignSystem/Localization/AppStrings.swift
// ROLE: Тонкая точка входа каталога локализации с базовыми резолверами, названиями языков и строками Smoke-стенда.
// BOUNDARIES: Запрещено сваливать сюда доменные переводы — они выносятся в тематические расширения AppStrings+*.
// CONTEXT: Центральный реестр локализации DesignSystem, делегирующий доступ к Localizable.xcstrings через LanguageManager.

package import Domain
import Foundation

/// Корневое пространство имён типизированной локализации приложения поверх `Bundle.module`.
package enum AppStrings {
    private enum Tokens {
        static let languageSystemKey = "language.system.title"
        static let languageEnglishKey = "language.english.title"
        static let languageRussianKey = "language.russian.title"
    }

    /// Базовый резолвер ключа из переданного `LanguageManager` или дефолтного `LanguageManager.shared`.
    package static func tr(_ key: String, manager: LanguageManager? = nil) -> String {
        (manager ?? .shared).localized(key)
    }

    /// Форматирующий резолвер ключа с подстановкой позиционных аргументов `CVarArg`.
    package static func trFormat(
        _ key: String,
        manager: LanguageManager? = nil,
        _ arguments: any CVarArg...
    ) -> String {
        (manager ?? .shared).localizedFormatArguments(key, arguments: arguments)
    }

    /// Возвращает локализованное название режима языка для селекторов настроек.
    package static func languageTitle(_ code: AppLanguageCode, manager: LanguageManager? = nil) -> String {
        switch code {
        case .system:
            tr(Tokens.languageSystemKey, manager: manager)
        case .english:
            tr(Tokens.languageEnglishKey, manager: manager)
        case .russian:
            tr(Tokens.languageRussianKey, manager: manager)
        }
    }
}
