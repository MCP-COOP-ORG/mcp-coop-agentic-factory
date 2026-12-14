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
        static let connectorsAddButton = "settings.connectors.addButton"
        static let connectorsAddOrUpdateTitle = "settings.connectors.add.title"
        static let connectorsEditTitle = "settings.connectors.edit.title"
        static let connectorsReconnectTooltip = "settings.connectors.healthCheckTooltip"
        static let connectorsDeleteTooltip = "settings.connectors.deleteTooltip"
        static let connectorsToolsCountFormat = "settings.connectors.toolsCountFormat"
        static let modelsInlineAddTitle = "settings.models.section.add"
        static let modelsAddButton = "settings.models.addButton"
        static let modelAdvancedSectionTitle = "settings.models.advanced.sectionTitle"
        static let modelQuotasLabel = "settings.models.advanced.quotasLabel"
        static let modelPricingLabel = "settings.models.advanced.pricingLabel"
        static let modelMetadataValidationError = "settings.models.advanced.validationError"
        static let modelFieldRPM = "settings.models.field.rpm"
        static let modelFieldRPMPlaceholder = "settings.models.field.rpmPlaceholder"
        static let modelFieldTPM = "settings.models.field.tpm"
        static let modelFieldTPMPlaceholder = "settings.models.field.tpmPlaceholder"
        static let modelFieldRPD = "settings.models.field.rpd"
        static let modelFieldRPDPlaceholder = "settings.models.field.rpdPlaceholder"
        static let modelFieldContextWindow = "settings.models.field.contextWindow"
        static let modelFieldContextWindowPlaceholder = "settings.models.field.contextWindowPlaceholder"
        static let modelFieldPriceInput = "settings.models.field.priceInput"
        static let modelFieldPriceOutput = "settings.models.field.priceOutput"
        static let modelFieldPriceCacheRead = "settings.models.field.priceCacheRead"
        static let modelFieldPriceCacheWrite = "settings.models.field.priceCacheWrite"
        static let modelFieldPricePlaceholder = "settings.models.field.pricePlaceholder"
        static let projectMCPSectionTitle = "settings.project.mcp.sectionTitle"
        static let projectMCPSubtitle = "settings.project.mcp.subtitle"
        static let projectMCPEmpty = "settings.project.mcp.empty"
        static let projectMCPInheritedTitle = "settings.project.mcp.inheritedTitle"
        static let projectMCPOverrideButton = "settings.project.mcp.overrideButton"
        static let projectMCPOverriddenByProjectBadge = "settings.project.mcp.overriddenByProjectBadge"
        static let projectMCPOverridesGlobalBadge = "settings.project.mcp.overridesGlobalBadge"
        static let projectMCPUntrustedWarningTitle = "settings.project.mcp.untrustedWarningTitle"
        static let projectMCPUntrustedWarningBody = "settings.project.mcp.untrustedWarningBody"
        static let projectMCPAddTitle = "settings.project.mcp.addTitle"
        static let projectMCPEditTitle = "settings.project.mcp.editTitle"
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

    static func connectorsAddButton(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.connectorsAddButton, manager: manager)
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

    static func modelsAddButton(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.modelsAddButton, manager: manager)
    }

    static func modelAdvancedSectionTitle(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.modelAdvancedSectionTitle, manager: manager)
    }

    static func modelQuotasLabel(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.modelQuotasLabel, manager: manager)
    }

    static func modelPricingLabel(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.modelPricingLabel, manager: manager)
    }

    static func modelMetadataValidationError(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.modelMetadataValidationError, manager: manager)
    }

    static func modelFieldRPM(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.modelFieldRPM, manager: manager)
    }

    static func modelFieldRPMPlaceholder(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.modelFieldRPMPlaceholder, manager: manager)
    }

    static func modelFieldTPM(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.modelFieldTPM, manager: manager)
    }

    static func modelFieldTPMPlaceholder(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.modelFieldTPMPlaceholder, manager: manager)
    }

    static func modelFieldRPD(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.modelFieldRPD, manager: manager)
    }

    static func modelFieldRPDPlaceholder(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.modelFieldRPDPlaceholder, manager: manager)
    }

    static func modelFieldContextWindow(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.modelFieldContextWindow, manager: manager)
    }

    static func modelFieldContextWindowPlaceholder(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.modelFieldContextWindowPlaceholder, manager: manager)
    }

    static func modelFieldPriceInput(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.modelFieldPriceInput, manager: manager)
    }

    static func modelFieldPriceOutput(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.modelFieldPriceOutput, manager: manager)
    }

    static func modelFieldPriceCacheRead(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.modelFieldPriceCacheRead, manager: manager)
    }

    static func modelFieldPriceCacheWrite(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.modelFieldPriceCacheWrite, manager: manager)
    }

    static func modelFieldPricePlaceholder(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.modelFieldPricePlaceholder, manager: manager)
    }

    static func projectMCPSectionTitle(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.projectMCPSectionTitle, manager: manager)
    }

    static func projectMCPSubtitle(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.projectMCPSubtitle, manager: manager)
    }

    static func projectMCPEmpty(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.projectMCPEmpty, manager: manager)
    }

    static func projectMCPInheritedTitle(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.projectMCPInheritedTitle, manager: manager)
    }

    static func projectMCPOverrideButton(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.projectMCPOverrideButton, manager: manager)
    }

    static func projectMCPOverriddenByProjectBadge(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.projectMCPOverriddenByProjectBadge, manager: manager)
    }

    static func projectMCPOverridesGlobalBadge(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.projectMCPOverridesGlobalBadge, manager: manager)
    }

    static func projectMCPUntrustedWarningTitle(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.projectMCPUntrustedWarningTitle, manager: manager)
    }

    static func projectMCPUntrustedWarningBody(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.projectMCPUntrustedWarningBody, manager: manager)
    }

    static func projectMCPAddTitle(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.projectMCPAddTitle, manager: manager)
    }

    static func projectMCPEditTitle(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(UnifiedKeys.projectMCPEditTitle, manager: manager)
    }
}
