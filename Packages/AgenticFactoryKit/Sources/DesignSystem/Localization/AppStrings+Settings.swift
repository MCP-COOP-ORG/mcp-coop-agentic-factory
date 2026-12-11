// ABOUTME: DesignSystem/Localization/AppStrings+Settings.swift
// ROLE: Типизированные аксессоры локализации разделов настроек, аккаунтов провайдеров и параметров песочницы.
// BOUNDARIES: Чистый слой локализации над Localizable.xcstrings через AppStrings.tr / trFormat; без бизнес-логики.
// CONTEXT: Обеспечивает двуязычные строки для форм конфигурации LLM-провайдеров, тем и политик песочниц в FeatureSettings.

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
            static let lightPaletteLabel = "settings.appearance.lightPaletteLabel"
            static let darkPaletteLabel = "settings.appearance.darkPaletteLabel"
            static let languageLabel = "settings.appearance.languageLabel"
            static let externalIDELabel = "settings.appearance.externalIDE.label"
            static let externalIDENone = "settings.appearance.externalIDE.none"
            static let externalIDEChooseApp = "settings.appearance.externalIDE.chooseApp"
            static let conversationsSubtitle = "settings.conversations.subtitle"
            static let modelsTitle = "settings.models.title"
            static let modelsSubtitle = "settings.models.subtitle"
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
            static let connectorSaveButton = "settings.connectors.saveButton"
            static let connectorFieldName = "settings.connectors.field.name.label"
            static let connectorFieldNamePlaceholder = "settings.connectors.field.name.placeholder"
            static let connectorFieldScope = "settings.connectors.field.scope.label"
            static let connectorFieldTransport = "settings.connectors.field.transport.label"
            static let connectorFieldEndpoint = "settings.connectors.field.endpoint.label"
            static let connectorFieldEndpointPlaceholder = "settings.connectors.field.endpoint.placeholder"
            static let connectorFieldArgs = "settings.connectors.field.args.label"
            static let connectorFieldArgsPlaceholder = "settings.connectors.field.args.placeholder"
            static let projectSettingsTrustSectionTitle = "settings.project.trustSectionTitle"
            static let projectSettingsTrustSubtitle = "settings.project.trustSubtitle"
            static let projectSettingsDelegationDepthSectionTitle = "settings.project.delegationDepthSectionTitle"
            static let projectSettingsDelegationDepthSubtitle = "settings.project.delegationDepthSubtitle"
            static let projectSettingsNetworkSectionTitle = "settings.project.networkSectionTitle"
            static let projectSettingsNetworkSubtitle = "settings.project.networkSubtitle"
            static let projectSettingsDomainPlaceholder = "settings.project.domainPlaceholder"
            static let projectSettingsAddDomain = "settings.project.addDomain"
            static let projectSettingsNoDomains = "settings.project.noDomains"
            static let projectSettingsAmbientTitle = "settings.project.ambientRoutine.title"
            static let projectSettingsAmbientToggleTitle = "settings.project.ambientRoutine.toggleTitle"
            static let projectSettingsAmbientToggleSubtitle = "settings.project.ambientRoutine.toggleSubtitle"
            static let projectSettingsAmbientCooldownLabel = "settings.project.ambientRoutine.cooldownLabel"
            static let projectSettingsAmbientCooldownOptionFormat =
                "settings.project.ambientRoutine.cooldownOptionFormat"
        }

        package static func modalTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.modalTitle, manager: manager)
        }

        package static func closeTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.closeTooltip, manager: manager)
        }

        package static func modelsTabTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.modelsTitle, manager: manager)
        }

        package static func generalTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.generalTitle, manager: manager)
        }

        package static func generalSubtitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                Keys.generalSubtitle,
                manager: manager
            )
        }

        package static func appearanceTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.appearanceTitle, manager: manager)
        }

        package static func appearanceSubtitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                Keys.appearanceSubtitle,
                manager: manager
            )
        }

        package static func themeLabel(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.themeLabel, manager: manager)
        }

        package static func lightPaletteLabel(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.lightPaletteLabel, manager: manager)
        }

        package static func darkPaletteLabel(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.darkPaletteLabel, manager: manager)
        }

        package static func languageLabel(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.languageLabel, manager: manager)
        }

        package static func externalIDELabel(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.externalIDELabel, manager: manager)
        }

        package static func externalIDENone(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.externalIDENone, manager: manager)
        }

        package static func externalIDEChooseApp(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.externalIDEChooseApp, manager: manager)
        }

        package static func refreshIDEsButton(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("settings.appearance.externalIDE.refresh", manager: manager)
        }

        package static func autoCleanScratchTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                "settings.conversations.autoCleanTitle",
                manager: manager
            )
        }

        package static func conversationsSubtitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                Keys.conversationsSubtitle,
                manager: manager
            )
        }

        package static func engineeringSectionTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.engineeringSectionTitle, manager: manager)
        }

        package static func engineeringFieldLabel(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.engineeringFieldLabel, manager: manager)
        }

        package static func contextGraphFieldLabel(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.contextGraphFieldLabel, manager: manager)
        }

        package static func contextGraphEnabled(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.contextGraphEnabled, manager: manager)
        }

        package static func contextGraphDisabled(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.contextGraphDisabled, manager: manager)
        }

        package static func rateLimitFieldLabel(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("settings.models.rateLimitMode.fieldLabel", manager: manager)
        }

        package static func sandboxCardTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.sandboxCardTitle, manager: manager)
        }

        package static func sandboxCardSubtitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                Keys.sandboxCardSubtitle,
                manager: manager
            )
        }

        package static func sandboxRoutingLabel(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.sandboxRoutingLabel, manager: manager)
        }

        package static func modelsSubtitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                Keys.modelsSubtitle,
                manager: manager
            )
        }

        package static func modelsSectionCatalog(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.modelsSectionCatalog, manager: manager)
        }

        package static func modelsEmpty(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                Keys.modelsEmpty,
                manager: manager
            )
        }

        package static func modelsDefaultBadge(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.modelsDefaultBadge, manager: manager)
        }

        package static func modelsSetDefaultTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.modelsSetDefaultTooltip, manager: manager)
        }

        package static func modelsDeleteTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.modelsDeleteTooltip, manager: manager)
        }

        package static func modelsSaveButton(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.modelsSaveButton, manager: manager)
        }

        package static func modelEditButton(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("settings.models.editButton", manager: manager)
        }

        package static func keychainConfiguredBadge(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("settings.models.keychainConfigured", manager: manager)
        }

        package static func keychainMissingBadge(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("settings.models.keychainMissing", manager: manager)
        }

        package static func removeAPIKeyButton(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("settings.models.removeAPIKey", manager: manager)
        }

        package static func modelFieldTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.modelFieldTitle, manager: manager)
        }

        package static func modelFieldTitlePlaceholder(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.modelFieldTitlePlaceholder, manager: manager)
        }

        package static func modelFieldProvider(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.modelFieldProvider, manager: manager)
        }

        package static func modelFieldProviderPlaceholder(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                Keys.modelFieldProviderPlaceholder,
                manager: manager
            )
        }

        package static func modelFieldModelID(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.modelFieldModelID, manager: manager)
        }

        package static func modelFieldModelIDPlaceholder(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                Keys.modelFieldModelIDPlaceholder,
                manager: manager
            )
        }

        package static func modelFieldTag(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.modelFieldTag, manager: manager)
        }

        package static func modelFieldAPIKey(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.modelFieldAPIKey, manager: manager)
        }

        package static func modelFieldAPIKeyPlaceholder(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.modelFieldAPIKeyPlaceholder, manager: manager)
        }

        package static func modelFieldDefault(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.modelFieldDefault, manager: manager)
        }

        package static func connectorSaveButton(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.connectorSaveButton, manager: manager)
        }

        package static func connectorFieldName(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.connectorFieldName, manager: manager)
        }

        package static func connectorFieldNamePlaceholder(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.connectorFieldNamePlaceholder, manager: manager)
        }

        package static func connectorFieldScope(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.connectorFieldScope, manager: manager)
        }

        package static func connectorFieldTransport(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.connectorFieldTransport, manager: manager)
        }

        package static func connectorFieldEndpoint(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.connectorFieldEndpoint, manager: manager)
        }

        package static func connectorFieldEndpointPlaceholder(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                Keys.connectorFieldEndpointPlaceholder,
                manager: manager
            )
        }

        package static func connectorFieldArgs(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.connectorFieldArgs, manager: manager)
        }

        package static func connectorFieldArgsPlaceholder(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                Keys.connectorFieldArgsPlaceholder,
                manager: manager
            )
        }

        package static func cancelButton(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("settings.common.cancel", manager: manager)
        }

        package static func errorBannerTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("settings.error.title", manager: manager)
        }

        package static func projectSettingsTrustSectionTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.projectSettingsTrustSectionTitle, manager: manager)
        }

        package static func projectSettingsTrustSubtitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                Keys.projectSettingsTrustSubtitle,
                manager: manager
            )
        }

        package static func projectSettingsDelegationDepthSectionTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.projectSettingsDelegationDepthSectionTitle, manager: manager)
        }

        package static func projectSettingsDelegationDepthSubtitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.projectSettingsDelegationDepthSubtitle, manager: manager)
        }

        package static func projectSettingsNetworkSectionTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.projectSettingsNetworkSectionTitle, manager: manager)
        }

        package static func projectSettingsNetworkSubtitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                Keys.projectSettingsNetworkSubtitle,
                manager: manager
            )
        }

        package static func projectSettingsDomainPlaceholder(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.projectSettingsDomainPlaceholder, manager: manager)
        }

        package static func projectSettingsAddDomain(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.projectSettingsAddDomain, manager: manager)
        }

        package static func projectSettingsNoDomains(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.projectSettingsNoDomains, manager: manager)
        }

        package static func projectSettingsAmbientTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.projectSettingsAmbientTitle, manager: manager)
        }

        package static func projectSettingsAmbientToggleTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.projectSettingsAmbientToggleTitle, manager: manager)
        }

        package static func projectSettingsAmbientToggleSubtitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.projectSettingsAmbientToggleSubtitle, manager: manager)
        }

        package static func projectSettingsAmbientCooldownLabel(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.projectSettingsAmbientCooldownLabel, manager: manager)
        }

        package static func projectSettingsAmbientCooldownOption(
            seconds: Int,
            manager: LanguageManager? = nil
        ) -> String {
            AppStrings.trFormat(Keys.projectSettingsAmbientCooldownOptionFormat, manager: manager, seconds)
        }
    }
}
