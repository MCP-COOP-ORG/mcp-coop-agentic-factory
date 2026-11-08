//
//  AppStrings+MCPConnectors.swift
//  MCP Coop: Agentic Factory
//  Core/Localization/Models
//  Типизированные локализованные строки для вкладки Settings -> Connectors, поповера плитки MCP, пикера ресурсов + Add Context -> Connectors и эскалации (SDD AC-9..AC-12 / Zero Magic Strings / SRP)
//

import Foundation

@MainActor
public extension AppStrings {
    // MARK: - Раздел настроек «Connectors» (Settings -> Connectors — AC-10)
    static var settingsConnectorsTitle: String {
        LanguageManager.shared.localized(
            "settings.connectors.title",
            defaultValue: "Connectors",
            comment: "Title for the Connectors (MCP) section in settings sidebar and page header"
        )
    }

    static var settingsConnectorsSubtitle: String {
        LanguageManager.shared.localized(
            "settings.connectors.subtitle",
            defaultValue: "Connect MCP servers, configure OAuth 2.1 or Keychain secrets, and manage external tools and resources.",
            comment: "Subtitle description on the Connectors settings page"
        )
    }

    static var settingsConnectorsPresetsSectionTitle: String {
        LanguageManager.shared.localized(
            "settings.connectors.presets.title",
            defaultValue: "Popular Connectors Catalog",
            comment: "Section header for the preset connectors catalog in Settings -> Connectors"
        )
    }

    static var settingsConnectorsConnectedSectionTitle: String {
        LanguageManager.shared.localized(
            "settings.connectors.connected.title",
            defaultValue: "Configured MCP Servers & Connectors",
            comment: "Section header for the table of configured MCP servers in Settings -> Connectors"
        )
    }

    static var settingsConnectorsEmptyPlaceholder: String {
        LanguageManager.shared.localized(
            "settings.connectors.connected.empty",
            defaultValue: "No MCP connectors configured yet. Pick a preset above or add a custom server below.",
            comment: "Empty placeholder shown when no MCP servers are configured"
        )
    }

    static var settingsConnectorsAddSectionTitle: String {
        LanguageManager.shared.localized(
            "settings.connectors.add.title",
            defaultValue: "Add or Update MCP Connector",
            comment: "Section header for the form to add a custom MCP server or preset"
        )
    }

    static var settingsConnectorsFieldNameLabel: String {
        LanguageManager.shared.localized(
            "settings.connectors.field.name.label",
            defaultValue: "Server Key",
            comment: "Label for the server key field in Connectors settings"
        )
    }

    static var settingsConnectorsFieldNamePlaceholder: String {
        LanguageManager.shared.localized(
            "settings.connectors.field.name.placeholder",
            defaultValue: "e.g. github or postgres-prod",
            comment: "Placeholder for the server key field in Connectors settings"
        )
    }

    static var settingsConnectorsFieldScopeLabel: String {
        LanguageManager.shared.localized(
            "settings.connectors.field.scope.label",
            defaultValue: "Configuration Scope",
            comment: "Label for the Global vs Local scope picker in Connectors settings"
        )
    }

    static var settingsConnectorsFieldTransportLabel: String {
        LanguageManager.shared.localized(
            "settings.connectors.field.transport.label",
            defaultValue: "Transport Protocol",
            comment: "Label for the Stdio vs HTTP transport picker in Connectors settings"
        )
    }

    static var settingsConnectorsFieldCommandOrURLLabel: String {
        LanguageManager.shared.localized(
            "settings.connectors.field.endpoint.label",
            defaultValue: "Command or HTTP URL",
            comment: "Label for the binary command or Streamable HTTP URL field"
        )
    }

    static var settingsConnectorsFieldCommandOrURLPlaceholder: String {
        LanguageManager.shared.localized(
            "settings.connectors.field.endpoint.placeholder",
            defaultValue: "npx or https://mcp.example.com/mcp",
            comment: "Placeholder for the binary command or Streamable HTTP URL field"
        )
    }

    static var settingsConnectorsFieldArgsLabel: String {
        LanguageManager.shared.localized(
            "settings.connectors.field.args.label",
            defaultValue: "Arguments (space-separated)",
            comment: "Label for the stdio arguments field"
        )
    }

    static var settingsConnectorsFieldArgsPlaceholder: String {
        LanguageManager.shared.localized(
            "settings.connectors.field.args.placeholder",
            defaultValue: "-y @modelcontextprotocol/server-github",
            comment: "Placeholder for the stdio arguments field"
        )
    }

    static var settingsConnectorsFieldEnvKeysLabel: String {
        LanguageManager.shared.localized(
            "settings.connectors.field.envKeys.label",
            defaultValue: "Required Secret Keys (Keychain)",
            comment: "Label for the comma-separated secret environment variable names"
        )
    }

    static var settingsConnectorsFieldEnvKeysPlaceholder: String {
        LanguageManager.shared.localized(
            "settings.connectors.field.envKeys.placeholder",
            defaultValue: "GITHUB_PERSONAL_ACCESS_TOKEN",
            comment: "Placeholder for the secret environment variable names"
        )
    }

    static var settingsConnectorsFieldSecretValueLabel: String {
        LanguageManager.shared.localized(
            "settings.connectors.field.secretValue.label",
            defaultValue: "Secret / API Token (Saved in Keychain)",
            comment: "Label for the primary secret value SecureField"
        )
    }

    static var settingsConnectorsFieldSecretValuePlaceholder: String {
        LanguageManager.shared.localized(
            "settings.connectors.field.secretValue.placeholder",
            defaultValue: "Stored securely in macOS Keychain (never written to disk)",
            comment: "Placeholder for the primary secret value SecureField"
        )
    }

    static var settingsConnectorsSaveButton: String {
        LanguageManager.shared.localized(
            "settings.connectors.saveButton",
            defaultValue: "Save Connector",
            comment: "Button title to save the MCP connector configuration"
        )
    }

    static var settingsConnectorsHealthCheckTooltip: String {
        LanguageManager.shared.localized(
            "settings.connectors.healthCheckTooltip",
            defaultValue: "Run Connection Health Check",
            comment: "Tooltip for the Health Check button on an MCP server row"
        )
    }

    static var settingsConnectorsOAuthSignInButton: String {
        LanguageManager.shared.localized(
            "settings.connectors.oauthSignInButton",
            defaultValue: "Sign In (OAuth 2.1)",
            comment: "Button title to start OAuth 2.1 + PKCE sign-in for a connector"
        )
    }

    static var settingsConnectorsDeleteTooltip: String {
        LanguageManager.shared.localized(
            "settings.connectors.deleteTooltip",
            defaultValue: "Remove Connector",
            comment: "Tooltip for the delete button on an MCP server row"
        )
    }

    // MARK: - Поповер плитки MCP в Workspace (AC-11)
    static var workspaceMCPPopoverSubtitle: String {
        LanguageManager.shared.localized(
            "workspace.mcpPopover.subtitle",
            defaultValue: "Live MCP session telemetry, Keychain credentials, and discovered capabilities.",
            comment: "Subtitle inside the Workspace MCP tile popover"
        )
    }

    static var workspaceMCPPopoverSaveSecretsButton: String {
        LanguageManager.shared.localized(
            "workspace.mcpPopover.saveSecrets",
            defaultValue: "Save to Keychain & Reconnect",
            comment: "Button to save entered secrets into Keychain and reconnect the MCP server"
        )
    }

    static var workspaceMCPPopoverOpenSettingsButton: String {
        LanguageManager.shared.localized(
            "workspace.mcpPopover.openSettings",
            defaultValue: "Manage Connectors in Settings…",
            comment: "Button in the MCP popover to open Settings -> Connectors"
        )
    }

    // MARK: - Меню + Add Context -> Connectors и пикер ресурсов (AC-12)
    static var workspacePromptAddContextConnectorsTitle: String {
        LanguageManager.shared.localized(
            "workspace.prompt.addContext.connectors",
            defaultValue: "Connectors",
            comment: "Menu option in + Add Context to attach resources from connected MCP servers"
        )
    }

    static var workspacePromptConnectorsPickerTitle: String {
        LanguageManager.shared.localized(
            "workspace.prompt.connectorsPicker.title",
            defaultValue: "Attach Resource from MCP Connectors",
            comment: "Header title for the MCP Connectors resource picker sheet"
        )
    }

    static var workspacePromptConnectorsPickerSearchPlaceholder: String {
        LanguageManager.shared.localized(
            "workspace.prompt.connectorsPicker.searchPlaceholder",
            defaultValue: "Filter resources by name, URI, or server…",
            comment: "Search field placeholder inside the MCP Connectors resource picker"
        )
    }

    static var workspacePromptConnectorsPickerEmptyState: String {
        LanguageManager.shared.localized(
            "workspace.prompt.connectorsPicker.empty",
            defaultValue: "No MCP resources discovered. Connect an MCP server with resources or check Settings -> Connectors.",
            comment: "Empty state text when no MCP resources are available to attach"
        )
    }

    // MARK: - Баннер эскалации MCP (AC-9)
    static var workspaceMCPEscalationApproveOnce: String {
        LanguageManager.shared.localized(
            "workspace.mcpEscalation.approveOnce",
            defaultValue: "Allow Once",
            comment: "Button to approve a destructive MCP tool or URL elicitation once"
        )
    }

    static var workspaceMCPEscalationDeny: String {
        LanguageManager.shared.localized(
            "workspace.mcpEscalation.deny",
            defaultValue: "Deny",
            comment: "Button to deny an MCP escalation request"
        )
    }

    static var workspaceMCPEscalationConfigureAuth: String {
        LanguageManager.shared.localized(
            "workspace.mcpEscalation.configureAuth",
            defaultValue: "Configure Credentials",
            comment: "Button to open credential setup when an MCP server requires authentication"
        )
    }

    // MARK: - Локализованные статусы сессии, бейджи инструментов и описания пресетов (AC-10, AC-11)
    static var mcpToolsTagLabel: String {
        LanguageManager.shared.localized(
            "workspace.mcp.toolsTag",
            defaultValue: MCPDomainTokens.toolsTagLabel,
            comment: "Label for discovered MCP tools section and badge"
        )
    }

    static var mcpReadOnlyBadge: String {
        LanguageManager.shared.localized(
            "workspace.mcp.readOnlyBadge",
            defaultValue: MCPDomainTokens.readOnlyBadge,
            comment: "Badge for read-only MCP tools"
        )
    }

    static var mcpDestructiveBadge: String {
        LanguageManager.shared.localized(
            "workspace.mcp.destructiveBadge",
            defaultValue: MCPDomainTokens.destructiveBadge,
            comment: "Badge for destructive MCP tools"
        )
    }

    /// Возвращает локализованный бейдж статуса рантайм-сессии MCP-сервера для UI (`en` / `ru`).
    static func mcpStatusBadge(for status: MCPServerRuntimeStatus) -> String {
        switch status {
        case .disconnected:
            return LanguageManager.shared.localized(
                "workspace.mcp.status.disconnected",
                defaultValue: MCPDomainTokens.statusDisconnectedBadge,
                comment: "Idle or disconnected MCP server status badge"
            )
        case .connecting:
            return LanguageManager.shared.localized(
                "workspace.mcp.status.connecting",
                defaultValue: MCPDomainTokens.statusConnectingBadge,
                comment: "Connecting MCP server status badge"
            )
        case .connected:
            return LanguageManager.shared.localized(
                "workspace.mcp.status.connected",
                defaultValue: MCPDomainTokens.statusConnectedBadge,
                comment: "Connected MCP server status badge"
            )
        case .authRequired:
            return LanguageManager.shared.localized(
                "workspace.mcp.status.authRequired",
                defaultValue: MCPDomainTokens.statusAuthRequiredBadge,
                comment: "Authentication required MCP server status badge"
            )
        case .error:
            return LanguageManager.shared.localized(
                "workspace.mcp.status.error",
                defaultValue: MCPDomainTokens.statusErrorBadge,
                comment: "Error MCP server status badge"
            )
        }
    }

    /// Возвращает локализованное описание пресета коннектора из каталога `MCPConnectorPresetCatalog` (`en` / `ru`).
    static func settingsConnectorPresetSummary(for preset: MCPConnectorPresetDescriptor) -> String {
        LanguageManager.shared.localized(
            "settings.connectors.preset.\(preset.id).summary",
            defaultValue: preset.summary,
            comment: "Localized summary description for MCP connector preset \(preset.id)"
        )
    }
}
