//
//  AppStrings+BrowserSandbox.swift
//  MCP Coop: Agentic Factory
//  Core/Localization/Models
//  Локализуемые строки (`en`/`ru` 100% паритет) для живого модального окна AgentBrowserModalView, баннера паузы WorkspaceBrowserHandoffBannerView и кнопок быстрого открытия браузера [SA-4] (con-runtime-hardened-browser AC-7, AC-8 / Zero Magic Strings)
//

import Foundation

public extension AppStrings {
    // MARK: - Модальное окно защищённого браузера AgentBrowserModalView (AC-8)

    static var browserViewerModalTitle: String {
        LanguageManager.shared.localized(
            "browser.viewer.modalTitle",
            defaultValue: "[SA-4] Hardened Browser",
            comment: "Window header title for the live [SA-4] Hardened Browser modal viewer"
        )
    }

    static var browserViewerCloseTooltip: String {
        LanguageManager.shared.localized(
            "browser.viewer.closeTooltip",
            defaultValue: "Close Browser Viewer (Esc)",
            comment: "Tooltip for the close button in AgentBrowserModalView"
        )
    }

    static var browserViewerAddressPlaceholder: String {
        LanguageManager.shared.localized(
            "browser.viewer.addressPlaceholder",
            defaultValue: "about:blank — Waiting for [SA-4] navigation",
            comment: "Read-only address bar placeholder before [SA-4] navigates to a page"
        )
    }

    static var browserViewerReadOnlyShieldLabel: String {
        LanguageManager.shared.localized(
            "browser.viewer.readOnlyShieldLabel",
            defaultValue: "Read-Only Viewport",
            comment: "Status pill indicating that user clicks are disabled while [SA-4] controls the browser"
        )
    }

    static var browserViewerInteractiveActiveLabel: String {
        LanguageManager.shared.localized(
            "browser.viewer.interactiveActiveLabel",
            defaultValue: "User Control Active",
            comment: "Status pill indicating that Interactive Takeover is enabled for user input"
        )
    }

    static func browserViewerHorizonBadgeText(for mode: BrowserNetworkHorizonMode) -> String {
        switch mode {
        case .externalWeb:
            return LanguageManager.shared.localized(
                "browser.viewer.horizon.externalWeb",
                defaultValue: "External Web Shield",
                comment: "Badge label when browser Split-Horizon policy is in External Web mode"
            )
        case let .localDevPreview(port):
            let format = LanguageManager.shared.localized(
                "browser.viewer.horizon.localDevPreviewFormat",
                defaultValue: "Local Preview :%d",
                comment: "Badge label when browser Split-Horizon policy restricts traffic to localhost:<port>"
            )
            return String(format: format, Int(port))
        }
    }

    static var browserViewerTakeScreenshotButton: String {
        LanguageManager.shared.localized(
            "browser.viewer.takeScreenshotButton",
            defaultValue: "Take Screenshot to Artifacts",
            comment: "Toolbar button capturing a PNG screenshot of the browser viewport into SessionArtifactStore"
        )
    }

    static var browserViewerScreenshotSavedLabel: String {
        LanguageManager.shared.localized(
            "browser.viewer.takeScreenshotSavedBadge",
            defaultValue: "Saved to Artifacts",
            comment: "Transient confirmation label after saving a browser screenshot to SessionArtifactStore"
        )
    }

    static var browserViewerInteractiveTakeoverToggle: String {
        LanguageManager.shared.localized(
            "browser.viewer.interactiveTakeoverToggle",
            defaultValue: "Interactive Takeover",
            comment: "Toggle label enabling direct user mouse and keyboard input in the hardened WKWebView"
        )
    }

    static var browserViewerInteractiveTakeoverHint: String {
        LanguageManager.shared.localized(
            "browser.viewer.interactiveTakeoverHint",
            defaultValue: "Enable mouse and keyboard input to complete login, payment, or anti-bot verification.",
            comment: "Tooltip explaining Interactive Takeover mode in AgentBrowserModalView"
        )
    }

    static func browserViewerVisitedOriginsCount(_ count: Int) -> String {
        let format = LanguageManager.shared.localized(
            "browser.viewer.hostFactsVisitedFormat",
            defaultValue: "Visited origins: %d",
            comment: "Footer counter showing host-verified visited origins count"
        )
        return String(format: format, count)
    }

    static func browserViewerBlockedOriginsCount(_ count: Int) -> String {
        let format = LanguageManager.shared.localized(
            "browser.viewer.hostFactsBlockedFormat",
            defaultValue: "Blocked: %d",
            comment: "Footer counter showing blocked origins count under Split-Horizon policy"
        )
        return String(format: format, count)
    }

    static func browserViewerQuarantinedDownloadsCount(_ count: Int) -> String {
        let format = LanguageManager.shared.localized(
            "browser.viewer.hostFactsDownloadsFormat",
            defaultValue: "Quarantined downloads: %d",
            comment: "Footer counter showing quarantined web downloads saved with 0o600 permissions"
        )
        return String(format: format, count)
    }

    static func browserViewerInjectionSignalsCount(_ count: Int) -> String {
        let format = LanguageManager.shared.localized(
            "browser.viewer.hostFactsInjectionWarningFormat",
            defaultValue: "Injection signals blocked: %d",
            comment: "Footer warning counter showing detected indirect prompt injection signals"
        )
        return String(format: format, count)
    }

    static var browserViewerEmptySessionTitle: String {
        LanguageManager.shared.localized(
            "browser.viewer.emptySessionTitle",
            defaultValue: "Ephemeral Browser Session Ready",
            comment: "Empty state title inside AgentBrowserModalView before initialization"
        )
    }

    static var browserViewerEmptySessionSubtitle: String {
        LanguageManager.shared.localized(
            "browser.viewer.emptySessionSubtitle",
            defaultValue: "Non-persistent WKWebView sandbox with isolated DOM world and Split-Horizon network shield.",
            comment: "Empty state subtitle inside AgentBrowserModalView"
        )
    }

    // MARK: - Баннер Human Handoff и быстрые действия открытия браузера (AC-7, AC-8)

    static var workspaceBrowserHandoffBannerTitle: String {
        LanguageManager.shared.localized(
            "workspace.browserHandoff.bannerTitle",
            defaultValue: "Browser Paused — Human Takeover Required",
            comment: "Header title for WorkspaceBrowserHandoffBannerView when [SA-4] pauses on login, payment, or CAPTCHA"
        )
    }

    static func workspaceBrowserHandoffReasonTitle(for reason: BrowserHumanHandoffReason) -> String {
        switch reason {
        case .authenticationOrSSO:
            return LanguageManager.shared.localized(
                "workspace.browserHandoff.reason.authenticationOrSSO",
                defaultValue: "Authentication / SSO / 2FA",
                comment: "Human handoff reason label for login, SSO, or 2FA pages"
            )
        case .paymentRequired:
            return LanguageManager.shared.localized(
                "workspace.browserHandoff.reason.paymentRequired",
                defaultValue: "Payment / Checkout Gate",
                comment: "Human handoff reason label for checkout or billing pages"
            )
        case .antiBotChallenge:
            return LanguageManager.shared.localized(
                "workspace.browserHandoff.reason.antiBotChallenge",
                defaultValue: "Anti-Bot / CAPTCHA Challenge",
                comment: "Human handoff reason label for CAPTCHA or anti-bot verification pages"
            )
        }
    }

    static func workspaceBrowserHandoffSubtitle(reason: BrowserHumanHandoffReason, originOrURL: String) -> String {
        let format = LanguageManager.shared.localized(
            "workspace.browserHandoff.subtitleFormat",
            defaultValue: "%@ • %@",
            comment: "Subtitle combining localized handoff reason and origin/URL in WorkspaceBrowserHandoffBannerView"
        )
        return String(format: format, workspaceBrowserHandoffReasonTitle(for: reason), originOrURL)
    }

    static var workspaceBrowserHandoffOpenAndCompleteButton: String {
        LanguageManager.shared.localized(
            "workspace.browserHandoff.openAndCompleteButton",
            defaultValue: "Open Browser & Complete",
            comment: "Action button opening AgentBrowserModalView with Interactive Takeover enabled"
        )
    }

    static var workspaceBrowserHandoffResumeAgentButton: String {
        LanguageManager.shared.localized(
            "workspace.browserHandoff.resumeAgentButton",
            defaultValue: "Resume Agent",
            comment: "Primary button clearing browser handoff pause and resuming the agent turn"
        )
    }

    static var workspaceOpenLiveBrowserButton: String {
        LanguageManager.shared.localized(
            "workspace.browser.openLiveButton",
            defaultValue: "Open Live Browser",
            comment: "Button opening the live [SA-4] hardened browser modal from subagent controls or step rows"
        )
    }

    static var workspaceOpenLiveBrowserTooltip: String {
        LanguageManager.shared.localized(
            "workspace.browser.openLiveTooltip",
            defaultValue: "Open live [SA-4] hardened browser session",
            comment: "Tooltip for the Open Live Browser action button"
        )
    }

    // MARK: - Локализованные глаголы браузерных инструментов в таймлайне AgentOutput

    static var workspaceOutputToolBrowserNavigateVerb: String {
        LanguageManager.shared.localized(
            "workspace.output.tool.browserNavigate",
            defaultValue: "Navigated",
            comment: "Timeline step verb for browser_navigate tool"
        )
    }

    static var workspaceOutputToolBrowserSnapshotVerb: String {
        LanguageManager.shared.localized(
            "workspace.output.tool.browserSnapshot",
            defaultValue: "Captured DOM snapshot",
            comment: "Timeline step verb for browser_snapshot tool"
        )
    }

    static var workspaceOutputToolBrowserActVerb: String {
        LanguageManager.shared.localized(
            "workspace.output.tool.browserAct",
            defaultValue: "Interacted with page",
            comment: "Timeline step verb for browser_act tool"
        )
    }

    static var workspaceOutputToolBrowserScreenshotVerb: String {
        LanguageManager.shared.localized(
            "workspace.output.tool.browserScreenshot",
            defaultValue: "Captured screenshot",
            comment: "Timeline step verb for browser_screenshot tool"
        )
    }
}
