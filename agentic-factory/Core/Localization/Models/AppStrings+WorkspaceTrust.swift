//
//  AppStrings+WorkspaceTrust.swift
//  MCP Coop: Agentic Factory
//  Core/Localization/Models
//  Локализуемые строки контура доверия к репозиторию (Workspace Trust Gate): баннер ограниченного режима в Workspace и секция доверия в Settings -> Projects (AC-13 / Zero Magic Strings)
//

import Foundation

public extension AppStrings {
    // MARK: - Баннер доверия рабочей области в Workspace (AC-13)

    static var workspaceTrustBannerTitle: String {
        LanguageManager.shared.localized(
            "workspace.trustBanner.title",
            defaultValue: "Untrusted Workspace — Restricted Mode",
            comment: "Title for the untrusted workspace restricted-mode banner in Workspace"
        )
    }

    static var workspaceTrustBannerSubtitle: String {
        LanguageManager.shared.localized(
            "workspace.trustBanner.subtitle",
            defaultValue: "Local .mcp.json, hooks.json, AGENTS.md, and skills from this folder are blocked until you trust this repository.",
            comment: "Subtitle explaining blocked local harness items in the untrusted workspace banner"
        )
    }

    static var workspaceTrustBannerStayRestricted: String {
        LanguageManager.shared.localized(
            "workspace.trustBanner.stayRestricted",
            defaultValue: "Stay Restricted",
            comment: "Button dismissing the workspace trust banner while keeping restricted mode"
        )
    }

    static var workspaceTrustBannerTrustButton: String {
        LanguageManager.shared.localized(
            "workspace.trustBanner.trustButton",
            defaultValue: "Trust Workspace",
            comment: "Primary button approving trust for the active repository workspace"
        )
    }

    // MARK: - Настройки доверия проекта в Settings -> Projects (AC-13)

    static var settingsProjectTrustSectionTitle: String {
        LanguageManager.shared.localized(
            "settings.project.trustSectionTitle",
            defaultValue: "Repository Trust & Local Harness",
            comment: "Section header for repository trust controls in Project Settings"
        )
    }

    static var settingsProjectTrustToggleTitle: String {
        LanguageManager.shared.localized(
            "settings.project.trustToggleTitle",
            defaultValue: "Trusted Repository",
            comment: "Toggle label enabling or revoking repository trust in Project Settings"
        )
    }

    static var settingsProjectTrustDescription: String {
        LanguageManager.shared.localized(
            "settings.project.trustDescription",
            defaultValue: "Allow loading project-local .mcp.json servers, hooks.json scripts, AGENTS.md rules, and SKILL.md files from this folder.",
            comment: "Explanatory description under the Trusted Repository toggle in Project Settings"
        )
    }

    static var settingsProjectPathLabel: String {
        LanguageManager.shared.localized(
            "settings.project.pathLabel",
            defaultValue: "Folder Path",
            comment: "Row label displaying the canonical project folder path in Project Settings"
        )
    }
}
