//
//  AppLanguage.swift
//  MCP Coop: Agentic Factory
//  Core/Localization/Models
//  Перечисление поддерживаемых языков приложения и системного режима
//

import Foundation

/// Режимы выбора языка интерфейса:
/// - `system`: Автоматическое определение по системным настройкам macOS (Вариант А по умолчанию)
/// - `english`: Принудительный английский язык (en)
/// - `russian`: Принудительный русский язык (ru)
public enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case system  = "system"
    case english = "en"
    case russian = "ru"

    public var id: String { rawValue }

    /// Локализованное название режима для отображения в UI (Settings).
    @MainActor
    public var title: String {
        switch self {
        case .system:  return AppStrings.languageSystemTitle
        case .english: return AppStrings.languageEnglishTitle
        case .russian: return AppStrings.languageRussianTitle
        }
    }

    /// Код локали BCP 47 для конкретного языка или `nil` при использовании системной локали.
    public var localeIdentifier: String? {
        switch self {
        case .system:            return nil
        case .english, .russian: return rawValue
        }
    }
}
