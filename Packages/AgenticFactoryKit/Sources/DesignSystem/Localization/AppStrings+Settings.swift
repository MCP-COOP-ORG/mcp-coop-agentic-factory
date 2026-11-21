// ABOUTME: DesignSystem/Localization/AppStrings+Settings.swift
// ROLE: Typed localization wrappers for settings modal, model editor, and MCP connector editor.
// BOUNDARIES: Wraps catalog keys via AppStrings.tr without business logic or store dependencies.
// CONTEXT: Модуль DesignSystem (Localization) пакета AgenticFactoryKit.

package extension AppStrings {
    enum Settings {
        private enum Keys {
            static let modalTitle = "settings.title"
            static let closeTooltip = "settings.closeTooltip"
            static let generalTitle = "settings.general.title"
            static let generalSubtitle = "settings.general.subtitle"
            static let appearanceTitle = "settings.appearance.title"
            static let appearanceSubtitle = "settings.appearance.subtitle"
            static let themeLabel = "settings.appearance.themeLabel"
            static let languageLabel = "settings.appearance.languageLabel"
            static let externalIDELabel = "settings.appearance.externalIDE.label"
            static let externalIDENone = "settings.appearance.externalIDE.none"
            static let externalIDEChooseApp = "settings.appearance.externalIDE.chooseApp"
            static let conversationsSubtitle = "settings.conversations.subtitle"
            static let modelsTitle = "settings.models.title"
            static let modelsSubtitle = "settings.models.subtitle"
            static let modelsSectionAdd = "settings.models.section.add"
            static let modelsSectionCatalog = "settings.models.section.catalog"
            static let modelsEmpty = "settings.models.emptyPlaceholder"
            static let modelsDefaultBadge = "settings.models.defaultBadge"
            static let modelsSetDefaultTooltip = "settings.models.setDefaultTooltip"
            static let modelsDeleteTooltip = "settings.models.deleteTooltip"
            static let modelsSaveButton = "settings.models.saveButton"
            static let modelFieldTitle = "settings.models.field.title"
            static let modelFieldTitlePlaceholder = "settings.models.field.titlePlaceholder"
            static let modelFieldProvider = "settings.models.field.provider"
            static let modelFieldProviderPlaceholder = "settings.models.field.providerPlaceholder"
            static let modelFieldModelID = "settings.models.field.modelID"
            static let modelFieldModelIDPlaceholder = "settings.models.field.modelIDPlaceholder"
            static let modelFieldTag = "settings.models.field.tag"
            static let modelFieldAPIKey = "settings.models.field.apiKey"
            static let modelFieldAPIKeyPlaceholder = "settings.models.field.apiKeyPlaceholder"
            static let modelFieldDefault = "settings.models.field.default"
            static let engineeringSectionTitle = "settings.models.engineeringMode.sectionTitle"
            static let engineeringFieldLabel = "settings.models.engineeringMode.fieldLabel"
            static let contextGraphFieldLabel = "settings.models.contextGraphMode.fieldLabel"
            static let contextGraphEnabled = "settings.models.contextGraphMode.enabled"
            static let contextGraphDisabled = "settings.models.contextGraphMode.disabled"
            static let sandboxCardTitle = "settings.sandbox.cardTitle"
            static let sandboxCardSubtitle = "settings.sandbox.cardSubtitle"
            static let sandboxRoutingLabel = "settings.sandbox.routingPolicy.label"
            static let connectorEditorTitle = "settings.connectors.add.title"
            static let connectorSaveButton = "settings.connectors.saveButton"
            static let connectorFieldName = "settings.connectors.field.name.label"
            static let connectorFieldNamePlaceholder = "settings.connectors.field.name.placeholder"
            static let connectorFieldScope = "settings.connectors.field.scope.label"
            static let connectorFieldTransport = "settings.connectors.field.transport.label"
            static let connectorFieldEndpoint = "settings.connectors.field.endpoint.label"
            static let connectorFieldEndpointPlaceholder = "settings.connectors.field.endpoint.placeholder"
            static let connectorFieldArgs = "settings.connectors.field.args.label"
            static let connectorFieldArgsPlaceholder = "settings.connectors.field.args.placeholder"
            static let connectorFieldEnvKeys = "settings.connectors.field.envKeys.label"
            static let connectorFieldEnvKeysPlaceholder = "settings.connectors.field.envKeys.placeholder"
            static let connectorFieldSecretValue = "settings.connectors.field.secretValue.label"
            static let connectorFieldSecretPlaceholder = "settings.connectors.field.secretValue.placeholder"
            static let projectSettingsTitle = "settings.project.modalTitle"
            static let projectSettingsTrustSectionTitle = "settings.project.trustSectionTitle"
            static let projectSettingsTrustSubtitle = "settings.project.trustSubtitle"
            static let projectSettingsNetworkSectionTitle = "settings.project.networkSectionTitle"
            static let projectSettingsNetworkSubtitle = "settings.project.networkSubtitle"
            static let projectSettingsDomainPlaceholder = "settings.project.domainPlaceholder"
            static let projectSettingsAddDomain = "settings.project.addDomain"
            static let projectSettingsNoDomains = "settings.project.noDomains"
        }

        package static func modalTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.modalTitle, default: "Settings", manager: manager)
        }

        package static func closeTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.closeTooltip, default: "Close Esc", manager: manager)
        }

        package static func generalTabTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("settings.tab.generalAndAppearance", default: "General & Appearance", manager: manager)
        }

        package static func runtimeTabTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("settings.tab.runtimeAndSandbox", default: "Runtime & Sandbox", manager: manager)
        }

        package static func modelsTabTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.modelsTitle, default: "Models", manager: manager)
        }

        package static func generalTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.generalTitle, default: "General", manager: manager)
        }

        package static func generalSubtitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                Keys.generalSubtitle,
                default: "Configure agent execution, queued message delivery, and permissions.",
                manager: manager
            )
        }

        package static func appearanceTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.appearanceTitle, default: "Appearance", manager: manager)
        }

        package static func appearanceSubtitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                Keys.appearanceSubtitle,
                default: "Configure the agent's visual theme and display preferences.",
                manager: manager
            )
        }

        package static func themeLabel(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.themeLabel, default: "Theme", manager: manager)
        }

        package static func languageLabel(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.languageLabel, default: "Language", manager: manager)
        }

        package static func externalIDELabel(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.externalIDELabel, default: "External IDE", manager: manager)
        }

        package static func externalIDENone(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.externalIDENone, default: "None", manager: manager)
        }

        package static func externalIDEChooseApp(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.externalIDEChooseApp, default: "Choose Application…", manager: manager)
        }

        package static func refreshIDEsButton(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("settings.appearance.externalIDE.refresh", default: "Refresh", manager: manager)
        }

        package static func autoCleanScratchTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                "settings.conversations.autoCleanTitle",
                default: "Auto-clean empty scratch conversations",
                manager: manager
            )
        }

        package static func conversationsSubtitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                Keys.conversationsSubtitle,
                default: "Configure standalone conversation defaults and history retention.",
                manager: manager
            )
        }

        package static func engineeringSectionTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.engineeringSectionTitle, default: "Engineering Mode", manager: manager)
        }

        package static func engineeringFieldLabel(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.engineeringFieldLabel, default: "Runtime Architecture", manager: manager)
        }

        package static func contextGraphFieldLabel(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.contextGraphFieldLabel, default: "Context Graph (.context/)", manager: manager)
        }

        package static func contextGraphEnabled(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.contextGraphEnabled, default: "Enabled", manager: manager)
        }

        package static func contextGraphDisabled(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.contextGraphDisabled, default: "Disabled", manager: manager)
        }

        package static func rateLimitFieldLabel(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("settings.models.rateLimitMode.fieldLabel", default: "API Rate Limiting", manager: manager)
        }

        package static func sandboxCardTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.sandboxCardTitle, default: "Sandbox & Micro-VM Runtime", manager: manager)
        }

        package static func sandboxCardSubtitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                Keys.sandboxCardSubtitle,
                default: "Hybrid command isolation across native macOS Seatbelt and hardware-isolated Linux Micro-VM with APFS Copy-on-Write shadow dry-runs.",
                manager: manager
            )
        }

        package static func sandboxRoutingLabel(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.sandboxRoutingLabel, default: "Routing Policy", manager: manager)
        }

        package static func modelsSubtitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                Keys.modelsSubtitle,
                default: "Manage LLM providers, API keys, default model, and module recommendations.",
                manager: manager
            )
        }

        package static func modelsSectionAdd(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.modelsSectionAdd, default: "Add New Model", manager: manager)
        }

        package static func modelsSectionCatalog(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.modelsSectionCatalog, default: "Connected Models", manager: manager)
        }

        package static func modelsEmpty(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                Keys.modelsEmpty,
                default: "No models added yet. Add a model below to connect live chat.",
                manager: manager
            )
        }

        package static func modelsDefaultBadge(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.modelsDefaultBadge, default: "Default", manager: manager)
        }

        package static func modelsSetDefaultTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.modelsSetDefaultTooltip, default: "Set as Default Model", manager: manager)
        }

        package static func modelsDeleteTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.modelsDeleteTooltip, default: "Delete Model", manager: manager)
        }

        package static func modelsSaveButton(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.modelsSaveButton, default: "Save Model", manager: manager)
        }

        package static func modelEditButton(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("settings.models.editButton", default: "Edit", manager: manager)
        }

        package static func modelEditModalTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("settings.models.editTitle", default: "Edit Model", manager: manager)
        }

        package static func keychainConfiguredBadge(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("settings.models.keychainConfigured", default: "Keychain", manager: manager)
        }

        package static func keychainMissingBadge(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("settings.models.keychainMissing", default: "No Key", manager: manager)
        }

        package static func removeAPIKeyButton(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("settings.models.removeAPIKey", default: "Remove Key", manager: manager)
        }

        package static func modelFieldTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.modelFieldTitle, default: "Title", manager: manager)
        }

        package static func modelFieldTitlePlaceholder(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.modelFieldTitlePlaceholder, default: "e.g. Claude Sonnet 4.5", manager: manager)
        }

        package static func modelFieldProvider(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.modelFieldProvider, default: "Provider", manager: manager)
        }

        package static func modelFieldProviderPlaceholder(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                Keys.modelFieldProviderPlaceholder,
                default: "OpenRouter, OpenAI, Anthropic, Google Gemini, DeepSeek or URL",
                manager: manager
            )
        }

        package static func modelFieldModelID(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.modelFieldModelID, default: "Model", manager: manager)
        }

        package static func modelFieldModelIDPlaceholder(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                Keys.modelFieldModelIDPlaceholder,
                default: "e.g. anthropic/claude-sonnet-4.5 or gpt-4o",
                manager: manager
            )
        }

        package static func modelFieldTag(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.modelFieldTag, default: "Recommended Module Tag", manager: manager)
        }

        package static func modelFieldAPIKey(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.modelFieldAPIKey, default: "API Key", manager: manager)
        }

        package static func modelFieldAPIKeyPlaceholder(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.modelFieldAPIKeyPlaceholder, default: "sk-...", manager: manager)
        }

        package static func modelFieldDefault(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.modelFieldDefault, default: "Set as Default Model", manager: manager)
        }

        package static func connectorEditorTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.connectorEditorTitle, default: "Add or Update MCP Connector", manager: manager)
        }

        package static func connectorSaveButton(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.connectorSaveButton, default: "Save Connector", manager: manager)
        }

        package static func connectorFieldName(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.connectorFieldName, default: "Server Key", manager: manager)
        }

        package static func connectorFieldNamePlaceholder(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.connectorFieldNamePlaceholder, default: "e.g. github or postgres-prod", manager: manager)
        }

        package static func connectorFieldScope(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.connectorFieldScope, default: "Configuration Scope", manager: manager)
        }

        package static func connectorFieldTransport(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.connectorFieldTransport, default: "Transport Protocol", manager: manager)
        }

        package static func connectorFieldEndpoint(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.connectorFieldEndpoint, default: "Command or HTTP URL", manager: manager)
        }

        package static func connectorFieldEndpointPlaceholder(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                Keys.connectorFieldEndpointPlaceholder,
                default: "npx or https://mcp.example.com/mcp",
                manager: manager
            )
        }

        package static func connectorFieldArgs(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.connectorFieldArgs, default: "Arguments (space-separated)", manager: manager)
        }

        package static func connectorFieldArgsPlaceholder(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                Keys.connectorFieldArgsPlaceholder,
                default: "-y @modelcontextprotocol/server-github",
                manager: manager
            )
        }

        package static func connectorFieldEnvKeys(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.connectorFieldEnvKeys, default: "Required Secret Keys (Keychain)", manager: manager)
        }

        package static func connectorFieldEnvKeysPlaceholder(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                Keys.connectorFieldEnvKeysPlaceholder,
                default: "GITHUB_PERSONAL_ACCESS_TOKEN",
                manager: manager
            )
        }

        package static func connectorFieldSecretValue(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                Keys.connectorFieldSecretValue,
                default: "Secret / API Token (Saved in Keychain)",
                manager: manager
            )
        }

        package static func connectorFieldSecretPlaceholder(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                Keys.connectorFieldSecretPlaceholder,
                default: "Stored securely in macOS Keychain (never written to disk)",
                manager: manager
            )
        }

        package static func cancelButton(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("settings.common.cancel", default: "Cancel", manager: manager)
        }

        package static func errorBannerTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("settings.error.title", default: "Settings Error", manager: manager)
        }

        package static func projectSettingsTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.projectSettingsTitle, default: "Project Settings", manager: manager)
        }

        package static func projectSettingsTrustSectionTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.projectSettingsTrustSectionTitle, default: "Security & Trust", manager: manager)
        }

        package static func projectSettingsTrustSubtitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                Keys.projectSettingsTrustSubtitle,
                default: "Allow project tool execution without extra confirmation prompts.",
                manager: manager
            )
        }

        package static func projectSettingsNetworkSectionTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.projectSettingsNetworkSectionTitle, default: "Allowed Network Domains", manager: manager)
        }

        package static func projectSettingsNetworkSubtitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                Keys.projectSettingsNetworkSubtitle,
                default: "Domains whitelisted for outbound requests in this project sandbox.",
                manager: manager
            )
        }

        package static func projectSettingsDomainPlaceholder(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.projectSettingsDomainPlaceholder, default: "api.example.com", manager: manager)
        }

        package static func projectSettingsAddDomain(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.projectSettingsAddDomain, default: "Add", manager: manager)
        }

        package static func projectSettingsNoDomains(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.projectSettingsNoDomains, default: "No custom domains whitelisted", manager: manager)
        }
    }
}
