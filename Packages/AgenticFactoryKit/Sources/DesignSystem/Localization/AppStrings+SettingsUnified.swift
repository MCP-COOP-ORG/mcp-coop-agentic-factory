// ABOUTME: DesignSystem/Localization/AppStrings+SettingsUnified.swift
// ROLE: Типизированные строки локализации для боковой навигации и инлайн-разделов единого окна настроек.
// BOUNDARIES: Чистые обёртки над AppStrings.tr (Bundle.module); без бизнес-логики и сторов.
// CONTEXT: Дополняет AppStrings.Settings ключами сайдбара, коннекторов MCP, диалогов и инлайн-редакторов моделей.

package extension AppStrings.Settings {
    private enum UnifiedKeys {
        static let sidebarSettingsGroup = "settings.title"
        static let sidebarProjectsGroup = "settings.sidebar.projectsGroup"
        static let sidebarNotInProjectGroup = "settings.group.notInProject.title"
        static let sidebarEmptyProjectsPlaceholder = "settings.sidebar.emptyProjectsPlaceholder"
        static let connectorsTabTitle = "settings.connectors.title"
        static let conversationsTabTitle = "settings.conversations.title"
        static let connectorsSubtitle = "settings.connectors.subtitle"
        static let connectorsConfiguredTitle = "settings.connectors.connected.title"
        static let connectorsEmptyPlaceholder = "settings.connectors.connected.empty"
        static let connectorsPopularTitle = "settings.connectors.presets.title"
        static let connectorsAddOrUpdateTitle = "settings.connectors.add.title"
        static let connectorsEditTitle = "settings.connectors.edit.title"
        static let connectorsReconnectTooltip = "settings.connectors.healthCheckTooltip"
        static let connectorsDeleteTooltip = "settings.connectors.deleteTooltip"
        static let connectorsToolsCountFormat = "settings.connectors.toolsCountFormat"
        static let modelsInlineAddTitle = "settings.models.section.add"
        static let modelsInlineEditTitle = "settings.models.editTitle"
    }

    static func sidebarSettingsGroup(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.sidebarSettingsGroup, manager: manager)
    }

    static func sidebarProjectsGroup(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.sidebarProjectsGroup, manager: manager)
    }

    static func sidebarNotInProjectGroup(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.sidebarNotInProjectGroup, manager: manager)
    }

    static func sidebarEmptyProjectsPlaceholder(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.sidebarEmptyProjectsPlaceholder, manager: manager)
    }

    static func connectorsTabTitle(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.connectorsTabTitle, manager: manager)
    }

    static func conversationsTabTitle(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.conversationsTabTitle, manager: manager)
    }

    static func connectorsSubtitle(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.connectorsSubtitle, manager: manager)
    }

    static func connectorsConfiguredTitle(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.connectorsConfiguredTitle, manager: manager)
    }

    static func connectorsEmptyPlaceholder(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.connectorsEmptyPlaceholder, manager: manager)
    }

    static func connectorsPopularTitle(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.connectorsPopularTitle, manager: manager)
    }

    static func connectorsAddOrUpdateTitle(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.connectorsAddOrUpdateTitle, manager: manager)
    }

    static func connectorsEditTitle(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.connectorsEditTitle, manager: manager)
    }

    static func connectorsReconnectTooltip(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.connectorsReconnectTooltip, manager: manager)
    }

    static func connectorsDeleteTooltip(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.connectorsDeleteTooltip, manager: manager)
    }

    static func connectorsToolsCountBadge(_ count: Int, manager: LanguageManager? = nil) -> String {
        AppStrings.trFormat(UnifiedKeys.connectorsToolsCountFormat, manager: manager, count)
    }

    static func modelsInlineAddTitle(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.modelsInlineAddTitle, manager: manager)
    }

    static func modelsInlineEditTitle(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.modelsInlineEditTitle, manager: manager)
    }
}
