// ABOUTME: DesignSystem/Accessibility/AppAccessibilityIDs+Settings.swift
// ROLE: Детерминированные accessibility-идентификаторы для разделов настроек, редактора моделей и модальных окон MCP.
// BOUNDARIES: Чистые строковые константы, формируемые строго через AppAccessibilityIDs.Settings.scopedID.
// CONTEXT: Предоставляет стабильные UI-селекторы для форм настроек профиля, провайдеров и параметров песочницы FeatureSettings.

package import Domain
package import Foundation

package extension AppAccessibilityIDs {
    enum Settings {
        package static let modal = scopedID("settings", "modal")
        package static let closeButton = scopedID("settings", "closeButton")
        package static let sidebar = scopedID("settings", "sidebar")
        package static let generalTab = scopedID("settings", "tabGeneral")
        package static let appearanceTab = scopedID("settings", "tabAppearance")
        package static let shortcutsTab = scopedID("settings", "tabShortcuts")
        package static let modelsTab = scopedID("settings", "tabModels")
        package static let connectorsTab = scopedID("settings", "tabConnectors")
        package static let evalCasesTab = scopedID("settings", "tabEvalCases")
        package static let conversationsTab = scopedID("settings", "tabConversations")
        package static let errorBanner = scopedID("settings", "errorBanner")

        package static let themeControl = scopedID("settings", "themeControl")
        package static let languageControl = scopedID("settings", "languageControl")

        package static func lightThemeVariantButton(_ variant: AppLightThemeVariant) -> String {
            scopedID("settings", "lightThemeVariant.\(variant.rawValue)")
        }

        package static func darkThemeVariantButton(_ variant: AppDarkThemeVariant) -> String {
            scopedID("settings", "darkThemeVariant.\(variant.rawValue)")
        }

        package static let externalIDEPopoverButton = scopedID("settings", "externalIDEPopoverButton")
        package static let externalIDEPopover = scopedID("settings", "externalIDEPopover")
        package static let refreshIDEsButton = scopedID("settings", "refreshIDEsButton")
        package static let refreshConnectorsButton = scopedID("settings", "refreshConnectorsButton")
        package static let chooseCustomIDEButton = scopedID("settings", "chooseCustomIDEButton")
        package static let clearIDEButton = scopedID("settings", "clearIDEButton")
        package static let autoCleanScratchToggle = scopedID("settings", "autoCleanScratchToggle")
        package static let updatesChannelControl = scopedID("settings", "updates.channelControl")
        package static let updatesAutoCheckToggle = scopedID("settings", "updates.autoCheckToggle")
        package static let updatesAutoDownloadToggle = scopedID("settings", "updates.autoDownloadToggle")
        package static let updatesCheckNowButton = scopedID("settings", "updates.checkNowButton")
        package static let updatesChangelogButton = scopedID("settings", "updates.changelogButton")

        package static let shortcutsSearchField = scopedID("settings", "shortcuts.searchField")
        package static let shortcutsResetAllButton = scopedID("settings", "shortcuts.resetAllButton")

        package static func shortcutRow(_ command: AppShortcutCommandID) -> String {
            scopedID("settings", "shortcuts.row.\(command.rawValue)")
        }

        package static func shortcutRecorder(_ command: AppShortcutCommandID, index: Int) -> String {
            scopedID("settings", "shortcuts.recorder.\(command.rawValue).\(index)")
        }

        package static func shortcutAddButton(_ command: AppShortcutCommandID) -> String {
            scopedID("settings", "shortcuts.add.\(command.rawValue)")
        }

        package static func shortcutDeleteButton(_ command: AppShortcutCommandID, index: Int) -> String {
            scopedID("settings", "shortcuts.delete.\(command.rawValue).\(index)")
        }

        package static func shortcutResetButton(_ command: AppShortcutCommandID) -> String {
            scopedID("settings", "shortcuts.reset.\(command.rawValue)")
        }

        package static let engineeringModeControl = scopedID("settings", "engineeringModeControl")
        package static let contextGraphModeControl = scopedID("settings", "contextGraphModeControl")
        package static let rateLimitModeControl = scopedID("settings", "rateLimitModeControl")
        package static let sandboxRoutingPolicyControl = scopedID("settings", "sandboxRoutingPolicyControl")
        package static let ociStatusBadge = scopedID("settings", "ociStatusBadge")
        package static let ociPullImageButton = scopedID("settings", "ociPullImageButton")
        package static let ociRemoveImageButton = scopedID("settings", "ociRemoveImageButton")
        package static let quotaCPUStepper = scopedID("settings", "quotaCPUStepper")
        package static let quotaMemoryStepper = scopedID("settings", "quotaMemoryStepper")
        package static let quotaTimeoutStepper = scopedID("settings", "quotaTimeoutStepper")
        package static let quotaOutputStepper = scopedID("settings", "quotaOutputStepper")
        package static let quotaConcurrentStepper = scopedID("settings", "quotaConcurrentStepper")
        package static let zeroSecretSection = scopedID("settings", "zeroSecretSection")
        package static let browserAllowedDomainField = scopedID("settings", "browserAllowedDomainField")
        package static let browserAddAllowedDomainButton = scopedID("settings", "browserAddAllowedDomainButton")
        package static let browserBlockedDomainField = scopedID("settings", "browserBlockedDomainField")
        package static let browserAddBlockedDomainButton = scopedID("settings", "browserAddBlockedDomainButton")
        package static let browserDownloadPolicyControl = scopedID("settings", "browserDownloadPolicyControl")

        package static let addModelButton = scopedID("settings", "addModelButton")
        package static let addModelInlineCard = scopedID("settings", "addModelInlineCard")
        package static let modelTitleField = scopedID("settings", "modelTitleField")
        package static let modelProviderField = scopedID("settings", "modelProviderField")
        package static let modelIdentifierField = scopedID("settings", "modelIdentifierField")
        package static let modelTagControl = scopedID("settings", "modelTagControl")
        package static let modelDefaultToggle = scopedID("settings", "modelDefaultToggle")
        package static let modelAPIKeyField = scopedID("settings", "modelAPIKeyField")
        package static let modelAdvancedSectionToggle = scopedID("settings", "modelAdvancedSectionToggle")
        package static let modelRPMField = scopedID("settings", "modelRPMField")
        package static let modelTPMField = scopedID("settings", "modelTPMField")
        package static let modelRPDField = scopedID("settings", "modelRPDField")
        package static let modelContextWindowField = scopedID("settings", "modelContextWindowField")
        package static let modelPriceInputField = scopedID("settings", "modelPriceInputField")
        package static let modelPriceOutputField = scopedID("settings", "modelPriceOutputField")
        package static let modelPriceCacheReadField = scopedID("settings", "modelPriceCacheReadField")
        package static let modelPriceCacheWriteField = scopedID("settings", "modelPriceCacheWriteField")
        package static let modelSaveButton = scopedID("settings", "modelSaveButton")
        package static let modelVerifyButton = scopedID("settings", "modelVerifyButton")
        package static let modelDeleteKeyButton = scopedID("settings", "modelDeleteKeyButton")
        package static let modelReadinessProbePanel = scopedID("settings", "modelReadinessProbePanel")
        package static let modelReadinessApplyButton = scopedID("settings", "modelReadinessApplyButton")
        package static let modelReadinessApplyAnywayButton = scopedID("settings", "modelReadinessApplyAnywayButton")
        package static let modelReadinessRetryButton = scopedID("settings", "modelReadinessRetryButton")
        package static let modelReadinessCancelButton = scopedID("settings", "modelReadinessCancelButton")
        package static let evalCasesSection = scopedID("settings", "evalCasesSection")
        package static let evalCasesAutoCaptureToggle = scopedID("settings", "evalCasesAutoCaptureToggle")
        package static let evalCasesExportButton = scopedID("settings", "evalCasesExportButton")
        package static let evalCasesClearButton = scopedID("settings", "evalCasesClearButton")
        package static let evalCasesExportBanner = scopedID("settings", "evalCasesExportBanner")
        package static let evalCasesABGuardRunButton = scopedID("settings", "evalCasesABGuardRunButton")
        package static let evalCasesABGuardBaselineButton = scopedID("settings", "evalCasesABGuardBaselineButton")
        package static let evalCasesABGuardResultCard = scopedID("settings", "evalCasesABGuardResultCard")

        package static let addConnectorButton = scopedID("settings", "addConnectorButton")
        package static let addProjectMCPButton = scopedID("settings", "addProjectMCPButton")
        package static let mcpServerKeyField = scopedID("settings", "mcpServerKeyField")
        package static let mcpScopeControl = scopedID("settings", "mcpScopeControl")
        package static let mcpTransportControl = scopedID("settings", "mcpTransportControl")
        package static let mcpEndpointField = scopedID("settings", "mcpEndpointField")
        package static let mcpArgsField = scopedID("settings", "mcpArgsField")
        package static let mcpSaveButton = scopedID("settings", "mcpSaveButton")

        package static let projectTrustToggle = scopedID("settings", "projectTrustToggle")
        package static let projectMaxDelegationDepthControl = scopedID("settings", "projectMaxDelegationDepthControl")
        package static let projectAmbientRoutineToggle = scopedID("settings", "projectAmbientRoutineToggle")
        package static let projectAmbientCooldownControl = scopedID("settings", "projectAmbientCooldownControl")
        package static let projectAllowedDomainField = scopedID("settings", "projectAllowedDomainField")
        package static let projectAddAllowedDomainButton = scopedID("settings", "projectAddAllowedDomainButton")

        package static func projectRemoveAllowedDomainButton(_ domain: String) -> String {
            scopedID("settings", "projectRemoveAllowedDomain", item: domain)
        }

        package static func zeroSecretServiceRow(_ serviceID: String) -> String {
            scopedID("settings", "zeroSecretServiceRow", item: serviceID)
        }

        package static func browserRemoveAllowedDomainButton(_ domain: String) -> String {
            scopedID("settings", "browserRemoveAllowedDomain", item: domain)
        }

        package static func browserRemoveBlockedDomainButton(_ domain: String) -> String {
            scopedID("settings", "browserRemoveBlockedDomain", item: domain)
        }

        package static func ideOption(_ id: String) -> String {
            scopedID("settings", "ideOption", item: id)
        }

        package static func modelRow(_ id: UUID) -> String {
            scopedID("settings", "modelRow", item: id.uuidString)
        }

        package static func verifyModelButton(_ id: UUID) -> String {
            scopedID("settings", "verifyModelButton", item: id.uuidString)
        }

        package static func editModelButton(_ id: UUID) -> String {
            scopedID("settings", "editModelButton", item: id.uuidString)
        }

        package static func setDefaultModelButton(_ id: UUID) -> String {
            scopedID("settings", "setDefaultModelButton", item: id.uuidString)
        }

        package static func deleteModelButton(_ id: UUID) -> String {
            scopedID("settings", "deleteModelButton", item: id.uuidString)
        }

        package static func modelReadinessBadge(_ id: UUID) -> String {
            scopedID("settings", "modelReadinessBadge", item: id.uuidString)
        }

        package static func modelReadinessStepRow(_ kind: ModelReadinessProbeStepKind) -> String {
            scopedID("settings", "modelReadinessStep", item: kind.rawValue)
        }

        package static func evalCasesFilterChip(_ key: String) -> String {
            scopedID("settings", "evalCasesFilter", item: key)
        }

        package static func evalCaseRow(_ id: UUID) -> String {
            scopedID("settings", "evalCaseRow", item: id.uuidString)
        }

        package static func evalCaseDeleteButton(_ id: UUID) -> String {
            scopedID("settings", "evalCaseDeleteButton", item: id.uuidString)
        }

        package static func diagnosticsFlagEvalButton(_ id: UUID) -> String {
            scopedID("diagnostics", "flagEvalButton", item: id.uuidString)
        }

        package static func projectTab(_ id: UUID) -> String {
            scopedID("settings", "tabProject", item: id.uuidString)
        }

        package static func connectorRow(_ serverID: String) -> String {
            scopedID("settings", "connectorRow", item: serverID)
        }

        package static func editConnectorButton(_ serverID: String) -> String {
            scopedID("settings", "editConnectorButton", item: serverID)
        }

        package static func reconnectConnectorButton(_ serverID: String) -> String {
            scopedID("settings", "reconnectConnectorButton", item: serverID)
        }

        package static func deleteConnectorButton(_ serverID: String) -> String {
            scopedID("settings", "deleteConnectorButton", item: serverID)
        }

        package static func connectorPresetCard(_ presetID: String) -> String {
            scopedID("settings", "connectorPresetCard", item: presetID)
        }
    }
}
