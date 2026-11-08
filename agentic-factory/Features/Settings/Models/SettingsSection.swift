//
//  SettingsSection.swift
//  MCP Coop: Agentic Factory
//  Features/Settings/Models
//  Типизированные модели подгрупп и разделов модального окна настроек с поддержкой динамических проектов (AC-8 / SOLID / Open-Closed / Zero Magic Strings)
//  Навигация для ИИ (Related Files):
//  - Стейт-машина настроек: Features/Settings/ViewModels/SettingsViewModel.swift
//  - Модальное окно настроек: Features/Settings/Views/SettingsModalView.swift
//

import Foundation

/// Типы подгрупп в левой колонке навигации модального окна настроек.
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

/// Разделы навигации в левой колонке модального окна настроек (`AC-8`).
public enum SettingsSection: CaseIterable, Identifiable, Equatable, Hashable, Sendable {
    case general
    case appearance
    case models
    case connectors
    case conversations
    case project(ProjectResourceConfig)

    private static let generalRawValue = "general"
    private static let appearanceRawValue = "appearance"
    private static let modelsRawValue = "models"
    private static let connectorsRawValue = "connectors"
    private static let conversationsRawValue = "conversations"
    private static let projectRawValuePrefix = "project."

    /// Статические разделы по умолчанию (без динамических проектов).
    public static var allCases: [SettingsSection] {
        [.general, .appearance, .models, .connectors, .conversations]
    }

    public var rawValue: String {
        switch self {
        case .general:
            return Self.generalRawValue
        case .appearance:
            return Self.appearanceRawValue
        case .models:
            return Self.modelsRawValue
        case .connectors:
            return Self.connectorsRawValue
        case .conversations:
            return Self.conversationsRawValue
        case let .project(config):
            return "\(Self.projectRawValuePrefix)\(config.id.uuidString)"
        }
    }

    public var id: String { rawValue }

    /// Подгруппа левого меню, к которой принадлежит данный раздел.
    public var group: SettingsSidebarGroupKind {
        switch self {
        case .general, .appearance, .models, .connectors:
            return .settings
        case .project:
            return .projects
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
        case .models:
            return AppStrings.settingsModelsTitle
        case .connectors:
            return AppStrings.settingsConnectorsTitle
        case .conversations:
            return AppStrings.conversationsSectionTitle
        case let .project(config):
            return config.name
        }
    }

    /// Системное имя иконки SF Symbols раздела.
    public var iconName: String {
        switch self {
        case .general: return AppSymbols.settings
        case .appearance: return AppSymbols.themeSystem
        case .models: return AppSymbols.tileTagModels
        case .connectors: return AppSymbols.connectorPlug
        case .conversations: return AppSymbols.conversations
        case .project: return AppSymbols.folder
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
        case .models:
            return AppStrings.settingsModelsSubtitle
        case .connectors:
            return AppStrings.settingsConnectorsSubtitle
        case .conversations:
            return AppStrings.settingsConversationsSubtitle
        case .project:
            return AppStrings.settingsProjectSubtitle
        }
    }

    /// Стабильный Accessibility ID для пункта меню в левой колонке настроек.
    public var navigationAccessibilityID: String {
        switch self {
        case .general:
            return AppAccessibilityIDs.settingsNavGeneral
        case .appearance:
            return AppAccessibilityIDs.settingsNavAppearance
        case .models:
            return AppAccessibilityIDs.settingsNavModels
        case .connectors:
            return AppAccessibilityIDs.settingsNavConnectors
        case .conversations:
            return AppAccessibilityIDs.settingsNavConversations
        case let .project(config):
            return AppAccessibilityIDs.settingsNavProject(id: config.id.uuidString)
        }
    }

    /// Стабильный Accessibility ID для главного заголовка выбранной вкладки настроек.
    public var pageTitleAccessibilityID: String {
        switch self {
        case .general:
            return AppAccessibilityIDs.settingsGeneralTitle
        case .appearance:
            return AppAccessibilityIDs.settingsAppearanceTitle
        case .models:
            return AppAccessibilityIDs.settingsModelsTitle
        case .connectors:
            return AppAccessibilityIDs.settingsConnectorsTitle
        case .conversations:
            return AppAccessibilityIDs.settingsConversationsTitle
        case let .project(config):
            return AppAccessibilityIDs.settingsProjectTitle(id: config.id.uuidString)
        }
    }
}
