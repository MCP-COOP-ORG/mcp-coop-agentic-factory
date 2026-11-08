//
//  AppAccessibilityIDs+MCPConnectors.swift
//  MCP Coop: Agentic Factory
//  Core/Accessibility
//  Централизованный реестр идентификаторов доступности (Accessibility IDs) для вкладки Settings -> Connectors, поповера плитки MCP, пикера ресурсов + Add Context -> Connectors и баннера эскалации (SDD AC-9..AC-12 / Zero Magic Strings / SRP)
//

import Foundation

nonisolated public extension AppAccessibilityIDs {
    // MARK: - Настройки: Вкладка Connectors (Settings -> Connectors — AC-10)
    static let settingsNavConnectors = "settings.nav.connectors"
    static let settingsConnectorsTitle = "settings.connectors.title"
    static let settingsConnectorsPresetsGrid = "settings.connectors.presetsGrid"
    static let settingsConnectorsCatalogTable = "settings.connectors.catalogTable"
    static let settingsConnectorsEmptyState = "settings.connectors.emptyState"
    static let settingsConnectorsAddForm = "settings.connectors.addForm"
    static let settingsConnectorsNameField = "settings.connectors.nameField"
    static let settingsConnectorsTransportPicker = "settings.connectors.transportPicker"
    static let settingsConnectorsScopePicker = "settings.connectors.scopePicker"
    static let settingsConnectorsEndpointField = "settings.connectors.endpointField"
    static let settingsConnectorsArgsField = "settings.connectors.argsField"
    static let settingsConnectorsEnvKeysField = "settings.connectors.envKeysField"
    static let settingsConnectorsSecretValueField = "settings.connectors.secretValueField"
    static let settingsConnectorsSaveButton = "settings.connectors.saveButton"

    private static let settingsConnectorsPresetCardPrefix = "settings.connectors.preset."
    private static let settingsConnectorsRowPrefix = "settings.connectors.row."
    private static let settingsConnectorsRowHealthCheckPrefix = "settings.connectors.row.health."
    private static let settingsConnectorsRowAuthPrefix = "settings.connectors.row.auth."
    private static let settingsConnectorsRowDeletePrefix = "settings.connectors.row.delete."
    private static let settingsConnectorsSecretInputPrefix = "settings.connectors.secret."

    static func settingsConnectorsPresetCard(id: String) -> String {
        "\(settingsConnectorsPresetCardPrefix)\(id)"
    }

    static func settingsConnectorsRow(id: String) -> String {
        "\(settingsConnectorsRowPrefix)\(id)"
    }

    static func settingsConnectorsRowHealthCheckButton(id: String) -> String {
        "\(settingsConnectorsRowHealthCheckPrefix)\(id)"
    }

    static func settingsConnectorsRowAuthButton(id: String) -> String {
        "\(settingsConnectorsRowAuthPrefix)\(id)"
    }

    static func settingsConnectorsRowDeleteButton(id: String) -> String {
        "\(settingsConnectorsRowDeletePrefix)\(id)"
    }

    static func settingsConnectorsSecretInput(key: String) -> String {
        "\(settingsConnectorsSecretInputPrefix)\(key)"
    }

    // MARK: - Поповер быстрой настройки/авторизации плитки MCP в Workspace (AC-11)
    static let workspaceMCPPopover = "workspace.mcpPopover"
    static let workspaceMCPPopoverHeader = "workspace.mcpPopover.header"
    static let workspaceMCPPopoverStatusBadge = "workspace.mcpPopover.statusBadge"
    static let workspaceMCPPopoverHealthCheckButton = "workspace.mcpPopover.healthCheckButton"
    static let workspaceMCPPopoverOAuthButton = "workspace.mcpPopover.oauthButton"
    static let workspaceMCPPopoverSaveSecretsButton = "workspace.mcpPopover.saveSecretsButton"
    static let workspaceMCPPopoverOpenSettingsButton = "workspace.mcpPopover.openSettingsButton"

    // MARK: - Меню + Add Context -> Connectors и пикер ресурсов (AC-12)
    static let workspacePromptAddContextConnectorsOption = "workspace.prompt.addContext.connectors"
    static let workspacePromptConnectorsResourceSheet = "workspace.prompt.connectorsResourceSheet"
    static let workspacePromptConnectorsResourceSearchField = "workspace.prompt.connectorsResourceSearch"
    static let workspacePromptConnectorsResourceEmptyState = "workspace.prompt.connectorsResourceEmpty"
    static let workspacePromptConnectorsResourceCloseButton = "workspace.prompt.connectorsResourceClose"
    private static let workspacePromptConnectorsResourceRowPrefix = "workspace.prompt.connectorsResource.row."

    static func workspacePromptConnectorsResourceRow(id: String) -> String {
        "\(workspacePromptConnectorsResourceRowPrefix)\(id)"
    }

    // MARK: - Баннер контролируемой эскалации MCP (AC-9)
    static let workspaceMCPEscalationBanner = "workspace.mcpEscalationBanner"
    static let workspaceMCPEscalationApproveButton = "workspace.mcpEscalation.approve"
    static let workspaceMCPEscalationDenyButton = "workspace.mcpEscalation.deny"
    static let workspaceMCPEscalationConfigureButton = "workspace.mcpEscalation.configure"
}
