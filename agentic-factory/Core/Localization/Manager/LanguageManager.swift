//
//  LanguageManager.swift
//  MCP Coop: Agentic Factory
//  Core/Localization/Manager
//  Реактивный менеджер локализации на базе @Observable с сохранением в профиль приложения
//

import SwiftUI

/// Централизованный менеджер локализации приложения.
/// По умолчанию работает в режиме `.system` (следует языку macOS и системным настройкам языка для приложения),
/// сохраняет выбор пользователя в `AppProfileStoring` и позволяет мгновенно переключать язык из `SettingsModalView` без перезапуска.
@MainActor
@Observable
public final class LanguageManager {

    /// Глобальный экземпляр менеджера локализации для инъекции на корневом уровне приложения.
    public static let shared = LanguageManager(profileStore: AppProfileStore.shared)

    private let profileStore: (any AppProfileStoring)?

    /// Выбранный пользователем режим языка (по умолчанию `.system`).
    public var currentLanguage: AppLanguage {
        didSet {
            profileStore?.language = currentLanguage
        }
    }

    public init(defaultLanguage: AppLanguage = .system) {
        self.profileStore = nil
        self.currentLanguage = defaultLanguage
    }

    public init(profileStore: any AppProfileStoring) {
        self.profileStore = profileStore
        self.currentLanguage = profileStore.language
    }

    /// Активная локаль `Locale` для SwiftUI `.environment(\.locale, ...)` и разрешения строк.
    public var activeLocale: Locale {
        guard let identifier = currentLanguage.localeIdentifier else {
            return .autoupdatingCurrent
        }
        return Locale(identifier: identifier)
    }

    /// Активный `Bundle` для мгновенного разрешения строк из соответствующего `.lproj` пакета.
    public var activeBundle: Bundle {
        guard let identifier = currentLanguage.localeIdentifier,
              let path = Bundle.main.path(forResource: identifier, ofType: "lproj"),
              let localizedBundle = Bundle(path: path) else {
            return .main
        }
        return localizedBundle
    }

    /// Разрешает локализованную строку из `Localizable.xcstrings` с учётом выбранного режима `currentLanguage`.
    /// Поскольку `LanguageManager` помечен `@Observable`, любое обращение к `AppStrings.*` внутри SwiftUI View
    /// автоматически подписывает View на изменения `currentLanguage`.
    public func localized(
        _ key: StaticString,
        defaultValue: String.LocalizationValue,
        comment: StaticString
    ) -> String {
        String(
            localized: key,
            defaultValue: defaultValue,
            bundle: activeBundle,
            locale: activeLocale,
            comment: comment
        )
    }
}
