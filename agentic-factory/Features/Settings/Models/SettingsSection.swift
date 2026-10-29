//
//  SettingsSection.swift
//  MCP Coop: Agentic Factory
//  Features/Settings/Models
//  Типизированное перечисление разделов модального окна настроек (Zero Magic Strings)
//

import Foundation

/// Разделы навигации в левой колонке модального окна настроек.
public enum SettingsSection: String, CaseIterable, Identifiable, Sendable {
    case appearance

    public var id: String { rawValue }

    /// Локализованный заголовок раздела для бокового меню и шапки страницы.
    @MainActor
    public var title: String {
        switch self {
        case .appearance:
            return AppStrings.settingsAppearanceTitle
        }
    }

    /// Локализованное описание раздела под главным заголовком страницы.
    @MainActor
    public var subtitle: String {
        switch self {
        case .appearance:
            return AppStrings.settingsAppearanceSubtitle
        }
    }

    /// Стабильный Accessibility ID для пункта меню в левой колонке настроек.
    public var navigationAccessibilityID: String {
        switch self {
        case .appearance:
            return AppAccessibilityIDs.settingsNavAppearance
        }
    }
}
