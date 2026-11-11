//
//  AppAccessibilityIDs+LocalPermissions.swift
//  MCP Coop: Agentic Factory
//  Core/Accessibility
//  Идентификаторы доступности для селектора локальных разрешений PromptPermissionModeSelectorView, баннера подтверждения команд/доменов и карточки Allowed Network Domains в ProjectSettingsView (SDD con-runtime-local-permissions AC-1, AC-8 / Zero Magic Strings)
//

import Foundation

nonisolated public extension AppAccessibilityIDs {
    // MARK: - Селектор режима локальных разрешений в PromptComposer (AC-1, AC-8)

    static let promptPermissionModeButton = "workspace.prompt.permissionMode.button"
    static let promptPermissionModePopover = "workspace.prompt.permissionMode.popover"
    static let promptPermissionModeHeader = "workspace.prompt.permissionMode.header"
    private static let promptPermissionModeOptionPrefix = "workspace.prompt.permissionMode.option."

    static func promptPermissionModeOption(mode: AgentLocalPermissionMode) -> String {
        "\(promptPermissionModeOptionPrefix)\(mode.rawValue)"
    }

    // MARK: - Баннер эскалации команд и сетевых доменов в Workspace (AC-4, AC-7, AC-8)

    static let workspaceEscalationAllowProjectButton = "workspace.mcpEscalation.allowProjectButton"
    static let workspaceEscalationCommandPreview = "workspace.mcpEscalation.commandPreview"

    // MARK: - Карточка Allowed Network Domains в ProjectSettingsView (AC-8)

    static let settingsProjectAllowedDomainsCard = "settings.project.allowedDomainsCard"
    static let settingsProjectAllowedDomainsEmptyPlaceholder = "settings.project.allowedDomains.empty"
    static let settingsProjectDomainInputField = "settings.project.allowedDomains.inputField"
    static let settingsProjectDomainAddButton = "settings.project.allowedDomains.addButton"
    private static let settingsProjectDomainRowPrefix = "settings.project.allowedDomains.row."
    private static let settingsProjectDomainDeletePrefix = "settings.project.allowedDomains.delete."

    static func settingsProjectDomainRow(domain: String) -> String {
        "\(settingsProjectDomainRowPrefix)\(domain)"
    }

    static func settingsProjectDomainDeleteButton(domain: String) -> String {
        "\(settingsProjectDomainDeletePrefix)\(domain)"
    }
}
