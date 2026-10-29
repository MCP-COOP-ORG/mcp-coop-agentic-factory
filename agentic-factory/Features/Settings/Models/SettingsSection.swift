//
//  SettingsSection.swift
//  MCP Coop: Agentic Factory
//  Features/Settings/Models
//  Типизированные модели подгрупп и разделов модального окна настроек (SOLID / Open-Closed / Zero Magic Strings)
//

import Foundation

/// Типы подгрупп в левой колонке навигации модального окна настроек.
/// Для добавления новой подгруппы достаточно добавить новый `case` в это перечисление.
public enum SettingsSidebarGroupKind: String, CaseIterable, Identifiable, Sendable {
    case settings
    case projects
    case notInProject

    public var id: String { rawValue }

    /// Локализованный заголовок подгруппы (переиспользует общие токены `AppStrings`).
    @MainActor
    public var title: String {
        switch self {
        case .settings:
            return AppStrings.settingsTitle
        case .projects:
            return AppStrings.projectsSectionTitle
        case .notInProject:
            return AppStrings.settingsNotInProjectGroupTitle
        }
    }

    /// Стабильный Accessibility ID заголовка подгруппы в левой колонке настроек.
    public var headerAccessibilityID: String {
        switch self {
        case .settings:
            return AppAccessibilityIDs.settingsGroupHeaderSettings
        case .projects:
            return AppAccessibilityIDs.settingsGroupHeaderProjects
        case .notInProject:
            return AppAccessibilityIDs.settingsGroupHeaderNotInProject
        }
    }
}

/// Модель подгруппы бокового меню настроек, объединяющая заголовок подгруппы и её список разделов.
public struct SettingsSidebarGroup: Identifiable, Equatable, Sendable {
    public let kind: SettingsSidebarGroupKind
    public let sections: [SettingsSection]

    public var id: String { kind.id }

    public init(kind: SettingsSidebarGroupKind, sections: [SettingsSection]) {
        self.kind = kind
        self.sections = sections
    }
}

/// Разделы навигации в левой колонке модального окна настроек.
public enum SettingsSection: String, CaseIterable, Identifiable, Sendable {
    case general
    case appearance
    case conversations

    public var id: String { rawValue }

    /// Подгруппа левого меню, к которой принадлежит данный раздел.
    public var group: SettingsSidebarGroupKind {
        switch self {
        case .general, .appearance:
            return .settings
        case .conversations:
            return .notInProject
        }
    }

    /// Локализованный заголовок раздела для бокового меню и шапки страницы (переиспользует `AppStrings`).
    @MainActor
    public var title: String {
        switch self {
        case .general:
            return AppStrings.settingsGeneralTitle
        case .appearance:
            return AppStrings.settingsAppearanceTitle
        case .conversations:
            return AppStrings.conversationsSectionTitle
        }
    }

    /// Локализованное описание раздела под главным заголовком страницы.
    @MainActor
    public var subtitle: String {
        switch self {
        case .general:
            return AppStrings.settingsGeneralSubtitle
        case .appearance:
            return AppStrings.settingsAppearanceSubtitle
        case .conversations:
            return AppStrings.settingsConversationsSubtitle
        }
    }

    /// Стабильный Accessibility ID для пункта меню в левой колонке настроек.
    public var navigationAccessibilityID: String {
        switch self {
        case .general:
            return AppAccessibilityIDs.settingsNavGeneral
        case .appearance:
            return AppAccessibilityIDs.settingsNavAppearance
        case .conversations:
            return AppAccessibilityIDs.settingsNavConversations
        }
    }

    /// Стабильный Accessibility ID для главного заголовка выбранной вкладки настроек.
    public var pageTitleAccessibilityID: String {
        switch self {
        case .general:
            return AppAccessibilityIDs.settingsGeneralTitle
        case .appearance:
            return AppAccessibilityIDs.settingsAppearanceTitle
        case .conversations:
            return AppAccessibilityIDs.settingsConversationsTitle
        }
    }
}
