//
//  LanguageManager.swift
//  MCP Coop: Agentic Factory
//  Core/Localization/Manager
//  Реактивный менеджер локализации с авто-определением системного языка macOS и сохранением в профиль
//

import Foundation
import Observation

/// Единый источник истины для локализации приложения.
/// Поддерживает автоматическое определение системного языка macOS (`.system`),
/// ручное переключение в реальном времени без перезапуска и сохранение выбора через `AppProfileStoring`.
@MainActor
@Observable
public final class LanguageManager {
    public static let shared = LanguageManager(profileStore: AppProfileStore.shared)

    private static let bundleExtension = "lproj"

    private let profileStore: (any AppProfileStoring)?

    /// Выбранный режим языка (по умолчанию `.system` — определяется автоматически из настроек macOS).
    public var currentLanguage: AppLanguage {
        didSet {
            profileStore?.language = currentLanguage
        }
    }

    public init(
        profileStore: (any AppProfileStoring)? = nil,
        defaultLanguage: AppLanguage = .system
    ) {
        self.profileStore = profileStore
        self.currentLanguage = profileStore?.language ?? defaultLanguage
    }

    /// Актуальная локаль `Locale` для передачи в SwiftUI `.environment(\.locale, ...)`.
    public var activeLocale: Locale {
        switch currentLanguage {
        case .system:
            return Locale.autoupdatingCurrent
        case .english, .russian:
            return Locale(identifier: currentLanguage.rawValue)
        }
    }

    /// Активный языковой бандл `.lproj`, обеспечивающий мгновенное реактивное обновление всех строк `AppStrings`.
    public var activeBundle: Bundle {
        let code = resolvedLanguageCode
        if let path = Bundle.main.path(forResource: code, ofType: Self.bundleExtension),
           let bundle = Bundle(path: path) {
            return bundle
        }
        return .main
    }

    /// Возвращает локализованную строку из `Localizable.xcstrings` для текущего активного языка.
    public func localized(
        _ key: String,
        defaultValue: String,
        comment: String
    ) -> String {
        // Обращение к `currentLanguage` регистрирует зависимость для макроса @Observable в SwiftUI.
        _ = currentLanguage
        return activeBundle.localizedString(forKey: key, value: defaultValue, table: nil)
    }

    /// Определяет 2-буквенный код языка (`ru` или `en`) с учётом системных предпочтений пользователя в macOS.
    private var resolvedLanguageCode: String {
        switch currentLanguage {
        case .english:
            return AppLanguage.english.rawValue
        case .russian:
            return AppLanguage.russian.rawValue
        case .system:
            let preferred = Bundle.main.preferredLocalizations.first ?? Locale.preferredLanguages.first ?? AppLanguage.english.rawValue
            if preferred.hasPrefix(AppLanguage.russian.rawValue) {
                return AppLanguage.russian.rawValue
            }
            return AppLanguage.english.rawValue
        }
    }
}
