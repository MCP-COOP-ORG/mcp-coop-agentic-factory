//
//  AppStrings+LocalPermissions.swift
//  MCP Coop: Agentic Factory
//  Core/Localization/Models
//  Локализуемые строки подсистемы локальных разрешений терминала (PromptPermissionModeSelectorView), баннера эскалации shell-команд и доменов прокси, и секции Allowed Network Domains в Settings -> Projects (SDD con-runtime-local-permissions AC-1, AC-8 / Zero Magic Strings)
//

import Foundation

public extension AppStrings {
    // MARK: - Селектор режима локальных разрешений в PromptAccessoryBarView (AC-1, AC-8)

    static var promptPermissionsPopoverTitle: String {
        LanguageManager.shared.localized(
            "workspace.permissions.popoverTitle",
            defaultValue: "Local Permissions",
            comment: "Header title for the Local Permissions mode selector popover in Prompt Composer"
        )
    }

    static var promptPermissionsSelectorTooltip: String {
        LanguageManager.shared.localized(
            "workspace.permissions.selectorTooltip",
            defaultValue: "Local terminal permission mode",
            comment: "Tooltip for the compact Local Permissions pill button in Prompt Composer"
        )
    }

    static func promptPermissionPillBadge(for mode: AgentLocalPermissionMode) -> String {
        switch mode {
        case .requestReview:
            return LanguageManager.shared.localized(
                "workspace.permissions.badge.requestReview",
                defaultValue: "Review",
                comment: "Short pill badge label for Request Review permission mode"
            )
        case .defaultMode:
            return LanguageManager.shared.localized(
                "workspace.permissions.badge.default",
                defaultValue: "Default",
                comment: "Short pill badge label for Default permission mode"
            )
        case .autoApprove:
            return LanguageManager.shared.localized(
                "workspace.permissions.badge.auto",
                defaultValue: "Auto",
                comment: "Short pill badge label for Auto permission mode"
            )
        case .turbo:
            return LanguageManager.shared.localized(
                "workspace.permissions.badge.turbo",
                defaultValue: "Turbo",
                comment: "Short pill badge label for Turbo permission mode"
            )
        }
    }

    static func promptPermissionTitle(for mode: AgentLocalPermissionMode) -> String {
        switch mode {
        case .requestReview:
            return LanguageManager.shared.localized(
                "workspace.permissions.title.requestReview",
                defaultValue: "Request Review",
                comment: "Option title for Request Review local permission mode"
            )
        case .defaultMode:
            return LanguageManager.shared.localized(
                "workspace.permissions.title.default",
                defaultValue: "Default",
                comment: "Option title for Default local permission mode"
            )
        case .autoApprove:
            return LanguageManager.shared.localized(
                "workspace.permissions.title.auto",
                defaultValue: "Auto",
                comment: "Option title for Auto (AI safety classifier) local permission mode"
            )
        case .turbo:
            return LanguageManager.shared.localized(
                "workspace.permissions.title.turbo",
                defaultValue: "Turbo",
                comment: "Option title for Turbo local permission mode"
            )
        }
    }

    static func promptPermissionDescription(for mode: AgentLocalPermissionMode) -> String {
        switch mode {
        case .requestReview:
            return LanguageManager.shared.localized(
                "workspace.permissions.description.requestReview",
                defaultValue: "Confirm every terminal command before execution",
                comment: "Short description for Request Review local permission mode"
            )
        case .defaultMode:
            return LanguageManager.shared.localized(
                "workspace.permissions.description.default",
                defaultValue: "Allow safe workspace reads; confirm mutations & network",
                comment: "Short description for Default local permission mode"
            )
        case .autoApprove:
            return LanguageManager.shared.localized(
                "workspace.permissions.description.auto",
                defaultValue: "Verify mutations via stateless [DEC] safety audit",
                comment: "Short description for Auto local permission mode"
            )
        case .turbo:
            return LanguageManager.shared.localized(
                "workspace.permissions.description.turbo",
                defaultValue: "Auto-run workspace builds; guard destructive operations",
                comment: "Short description for Turbo local permission mode"
            )
        }
    }

    // MARK: - Баннер эскалации терминальных команд и исходящих сетевых доменов (AC-4, AC-7, AC-8)

    static var workspaceEscalationShellTitle: String {
        LanguageManager.shared.localized(
            "workspace.escalation.shell.title",
            defaultValue: "Command Approval Required",
            comment: "Banner title when a sandboxed shell command awaits user confirmation"
        )
    }

    static var workspaceEscalationShellRunOnce: String {
        LanguageManager.shared.localized(
            "workspace.escalation.shell.runOnce",
            defaultValue: "Run Once",
            comment: "Primary button approving a pending shell command once"
        )
    }

    static var workspaceEscalationDomainTitle: String {
        LanguageManager.shared.localized(
            "workspace.escalation.domain.title",
            defaultValue: "Network Domain Access",
            comment: "Banner title when an outbound domain connection awaits user approval"
        )
    }

    static func workspaceEscalationDomainSubtitle(domain: String, port: UInt16) -> String {
        let format = LanguageManager.shared.localized(
            "workspace.escalation.domain.subtitleFormat",
            defaultValue: "Outbound connection to %@:%d",
            comment: "Banner subtitle formatting target domain and TCP port"
        )
        return String(format: format, domain, Int(port))
    }

    static var workspaceEscalationAllowOnce: String {
        LanguageManager.shared.localized(
            "workspace.escalation.domain.allowOnce",
            defaultValue: "Allow Once",
            comment: "Button approving an outbound network domain for the active session"
        )
    }

    static var workspaceEscalationAllowForProject: String {
        LanguageManager.shared.localized(
            "workspace.escalation.domain.allowForProject",
            defaultValue: "Allow for Project",
            comment: "Primary button approving and saving an outbound domain in the active project allowlist"
        )
    }

    // MARK: - Управление разрешёнными сетевыми доменами в ProjectSettingsView (AC-8)

    static var settingsProjectAllowedDomainsTitle: String {
        LanguageManager.shared.localized(
            "settings.project.allowedDomains.title",
            defaultValue: "Allowed Network Domains",
            comment: "Section header for project allowed outbound network domains in Project Settings"
        )
    }

    static var settingsProjectAllowedDomainsDescription: String {
        LanguageManager.shared.localized(
            "settings.project.allowedDomains.description",
            defaultValue: "Outbound domains approved for sandboxed terminal commands and local MCP servers in this project.",
            comment: "Explanatory description for the Allowed Network Domains card in Project Settings"
        )
    }

    static var settingsProjectAllowedDomainsEmptyPlaceholder: String {
        LanguageManager.shared.localized(
            "settings.project.allowedDomains.emptyPlaceholder",
            defaultValue: "No allowed domains configured yet.",
            comment: "Empty placeholder shown when a project has no saved allowed network domains"
        )
    }

    static var settingsProjectDomainInputPlaceholder: String {
        LanguageManager.shared.localized(
            "settings.project.allowedDomains.inputPlaceholder",
            defaultValue: "example.com or *.example.com",
            comment: "Placeholder inside the add-domain text field in Project Settings"
        )
    }

    static var settingsProjectDomainAddButton: String {
        LanguageManager.shared.localized(
            "settings.project.allowedDomains.addButton",
            defaultValue: "Add",
            comment: "Button adding a normalized domain to the project's allowed network domains list"
        )
    }

    static var settingsProjectDomainDeleteTooltip: String {
        LanguageManager.shared.localized(
            "settings.project.allowedDomains.deleteTooltip",
            defaultValue: "Remove domain",
            comment: "Tooltip on the delete icon button for a saved project network domain"
        )
    }
}
