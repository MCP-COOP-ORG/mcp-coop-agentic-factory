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

        static let smokeTitleKey = "smoke.title"
        static let smokeTitleDefault = "Agentic Factory — Phase 3A Smoke Harness"
        static let smokeSubtitleKey = "smoke.subtitle"
        static let smokeSubtitleDefault = "Headless runtime, reactive stores, and hexagonal adapters verification"
        static let smokeModelsCountFormatKey = "smoke.modelsCountFormat"
        static let smokeModelsCountFormatDefault = "Models: %d"
        static let smokeProjectsCountFormatKey = "smoke.projectsCountFormat"
        static let smokeProjectsCountFormatDefault = "Projects: %d"
        static let smokeSessionsCountFormatKey = "smoke.sessionsCountFormat"
        static let smokeSessionsCountFormatDefault = "Sessions: %d"
        static let smokeActiveLocaleFormatKey = "smoke.activeLocaleFormat"
        static let smokeActiveLocaleFormatDefault = "Active locale: %@"
        static let smokeSwitchEnglishKey = "smoke.switchEnglish"
        static let smokeSwitchEnglishDefault = "English (EN)"
        static let smokeSwitchRussianKey = "smoke.switchRussian"
        static let smokeSwitchRussianDefault = "Russian (RU)"
        static let smokeCreateScratchKey = "smoke.createScratchSession"
        static let smokeCreateScratchDefault = "New Scratch Session"
        static let smokeStatusReadyKey = "smoke.statusReady"
        static let smokeStatusReadyDefault = "System Ready"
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

    /// Строки компактного диагностического Smoke-стенда Фазы 3A.
    package enum Smoke {
        package static func title(manager: LanguageManager? = nil) -> String {
            tr(Tokens.smokeTitleKey, default: Tokens.smokeTitleDefault, manager: manager)
        }

        package static func subtitle(manager: LanguageManager? = nil) -> String {
            tr(Tokens.smokeSubtitleKey, default: Tokens.smokeSubtitleDefault, manager: manager)
        }

        package static func modelsCountFormat(manager: LanguageManager? = nil) -> String {
            tr(Tokens.smokeModelsCountFormatKey, default: Tokens.smokeModelsCountFormatDefault, manager: manager)
        }

        package static func projectsCountFormat(manager: LanguageManager? = nil) -> String {
            tr(Tokens.smokeProjectsCountFormatKey, default: Tokens.smokeProjectsCountFormatDefault, manager: manager)
        }

        package static func sessionsCountFormat(manager: LanguageManager? = nil) -> String {
            tr(Tokens.smokeSessionsCountFormatKey, default: Tokens.smokeSessionsCountFormatDefault, manager: manager)
        }

        package static func activeLocaleFormat(manager: LanguageManager? = nil) -> String {
            tr(Tokens.smokeActiveLocaleFormatKey, default: Tokens.smokeActiveLocaleFormatDefault, manager: manager)
        }

        package static func modelsCount(_ count: Int, manager: LanguageManager? = nil) -> String {
            trFormat(Tokens.smokeModelsCountFormatKey, default: Tokens.smokeModelsCountFormatDefault, manager: manager, count)
        }

        package static func projectsCount(_ count: Int, manager: LanguageManager? = nil) -> String {
            trFormat(Tokens.smokeProjectsCountFormatKey, default: Tokens.smokeProjectsCountFormatDefault, manager: manager, count)
        }

        package static func sessionsCount(_ count: Int, manager: LanguageManager? = nil) -> String {
            trFormat(Tokens.smokeSessionsCountFormatKey, default: Tokens.smokeSessionsCountFormatDefault, manager: manager, count)
        }

        package static func activeLocale(_ localeIdentifier: String, manager: LanguageManager? = nil) -> String {
            trFormat(Tokens.smokeActiveLocaleFormatKey, default: Tokens.smokeActiveLocaleFormatDefault, manager: manager, localeIdentifier)
        }

        package static func switchEnglish(manager: LanguageManager? = nil) -> String {
            tr(Tokens.smokeSwitchEnglishKey, default: Tokens.smokeSwitchEnglishDefault, manager: manager)
        }

        package static func switchRussian(manager: LanguageManager? = nil) -> String {
            tr(Tokens.smokeSwitchRussianKey, default: Tokens.smokeSwitchRussianDefault, manager: manager)
        }

        package static func createScratchSession(manager: LanguageManager? = nil) -> String {
            tr(Tokens.smokeCreateScratchKey, default: Tokens.smokeCreateScratchDefault, manager: manager)
        }

        package static func statusReady(manager: LanguageManager? = nil) -> String {
            tr(Tokens.smokeStatusReadyKey, default: Tokens.smokeStatusReadyDefault, manager: manager)
        }
    }
}
