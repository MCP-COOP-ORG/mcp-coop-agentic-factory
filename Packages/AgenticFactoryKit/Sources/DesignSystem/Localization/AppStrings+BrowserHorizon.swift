// ABOUTME: DesignSystem/Localization/AppStrings+BrowserHorizon.swift
// ROLE: Локализация режимов сетевого горизонта Split-Horizon и причин передачи управления человеку (Browser Handoff).
// BOUNDARIES: Запрещены зависимости от Engine/PlatformServices и нелокализованные технические строки.
// CONTEXT: Вынесенное расширение локализации браузерных политик для AppStrings+SubagentsAndSandbox (DesignSystem/Localization).

package import Domain
import Foundation

package extension AppStrings {
    private enum BrowserHorizonTokens {
        static let horizonExternalBadgeKey = "browser.viewer.horizon.externalWeb"
        static let horizonExternalBadgeDefault = "External Web Shield"
        static let horizonLocalBadgeFormatKey = "browser.viewer.horizon.localDevPreviewFormat"
        static let horizonLocalBadgeFormatDefault = "Local Preview :%d"
        static let horizonExternalDescKey = "browser.horizon.externalWeb.description"
        static let horizonExternalDescDefault = "Routes external traffic through domain proxy and blocks localhost/LAN access."
        static let horizonLocalDescFormatKey = "browser.horizon.localDevPreview.descriptionFormat"
        static let horizonLocalDescFormatDefault = "Restricts navigation strictly to localhost:%d and blocks external internet origins."

        static let handoffBotTitleKey = "workspace.browserHandoff.reason.antiBotChallenge"
        static let handoffBotTitleDefault = "Anti-Bot / CAPTCHA Challenge"
        static let handoffAuthTitleKey = "workspace.browserHandoff.reason.authenticationOrSSO"
        static let handoffAuthTitleDefault = "Authentication / SSO / 2FA"
        static let handoffFinancialTitleKey = "workspace.browserHandoff.reason.paymentRequired"
        static let handoffFinancialTitleDefault = "Payment / Checkout Gate"
        static let handoffAgentTitleKey = "workspace.browserHandoff.reason.agentRequested"
        static let handoffAgentTitleDefault = "Agent Requested Human Review"

        static let handoffBotDescKey = "browser.handoff.reason.botDetection.description"
        static let handoffBotDescDefault = "Page presented a CAPTCHA or anti-bot verification challenge that only a human may complete."
        static let handoffAuthDescKey = "browser.handoff.reason.auth.description"
        static let handoffAuthDescDefault = "Page requires interactive user sign-in, SSO, or two-factor authentication."
        static let handoffFinancialDescKey = "browser.handoff.reason.financial.description"
        static let handoffFinancialDescDefault = "Page contains payment, checkout, or sensitive billing controls guarded against automated clicks."
        static let handoffAgentDescKey = "browser.handoff.reason.agentRequested.description"
        static let handoffAgentDescDefault = "The browser subagent explicitly paused execution to request human inspection or confirmation."
    }

    // MARK: - BrowserNetworkHorizonMode & BrowserHumanHandoffReason

    static func browserHorizonBadge(_ mode: BrowserNetworkHorizonMode, manager: LanguageManager? = nil) -> String {
        switch mode {
        case .externalWeb:
            tr(
                BrowserHorizonTokens.horizonExternalBadgeKey,
                default: BrowserHorizonTokens.horizonExternalBadgeDefault,
                manager: manager
            )
        case let .localDevPreview(port):
            trFormat(
                BrowserHorizonTokens.horizonLocalBadgeFormatKey,
                default: BrowserHorizonTokens.horizonLocalBadgeFormatDefault,
                manager: manager,
                Int(port)
            )
        }
    }

    static func browserHorizonDescription(
        _ mode: BrowserNetworkHorizonMode,
        manager: LanguageManager? = nil
    ) -> String {
        switch mode {
        case .externalWeb:
            tr(
                BrowserHorizonTokens.horizonExternalDescKey,
                default: BrowserHorizonTokens.horizonExternalDescDefault,
                manager: manager
            )
        case let .localDevPreview(port):
            trFormat(
                BrowserHorizonTokens.horizonLocalDescFormatKey,
                default: BrowserHorizonTokens.horizonLocalDescFormatDefault,
                manager: manager,
                Int(port)
            )
        }
    }

    static func browserHandoffReasonTitle(
        _ reason: BrowserHumanHandoffReason,
        manager: LanguageManager? = nil
    ) -> String {
        switch reason {
        case .botDetectionOrCaptcha:
            tr(
                BrowserHorizonTokens.handoffBotTitleKey,
                default: BrowserHorizonTokens.handoffBotTitleDefault,
                manager: manager
            )
        case .authenticationOrSSO:
            tr(
                BrowserHorizonTokens.handoffAuthTitleKey,
                default: BrowserHorizonTokens.handoffAuthTitleDefault,
                manager: manager
            )
        case .sensitiveFinancialOrPayment:
            tr(
                BrowserHorizonTokens.handoffFinancialTitleKey,
                default: BrowserHorizonTokens.handoffFinancialTitleDefault,
                manager: manager
            )
        case .explicitlyRequestedByAgent:
            tr(
                BrowserHorizonTokens.handoffAgentTitleKey,
                default: BrowserHorizonTokens.handoffAgentTitleDefault,
                manager: manager
            )
        }
    }

    static func browserHandoffReasonDescription(
        _ reason: BrowserHumanHandoffReason,
        manager: LanguageManager? = nil
    ) -> String {
        switch reason {
        case .botDetectionOrCaptcha:
            tr(
                BrowserHorizonTokens.handoffBotDescKey,
                default: BrowserHorizonTokens.handoffBotDescDefault,
                manager: manager
            )
        case .authenticationOrSSO:
            tr(
                BrowserHorizonTokens.handoffAuthDescKey,
                default: BrowserHorizonTokens.handoffAuthDescDefault,
                manager: manager
            )
        case .sensitiveFinancialOrPayment:
            tr(
                BrowserHorizonTokens.handoffFinancialDescKey,
                default: BrowserHorizonTokens.handoffFinancialDescDefault,
                manager: manager
            )
        case .explicitlyRequestedByAgent:
            tr(
                BrowserHorizonTokens.handoffAgentDescKey,
                default: BrowserHorizonTokens.handoffAgentDescDefault,
                manager: manager
            )
        }
    }
}
