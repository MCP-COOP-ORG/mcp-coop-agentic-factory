// ABOUTME: DesignSystem/Localization/AppStrings+BrowserHorizon.swift
// ROLE: Локализация режимов сетевого горизонта Split-Horizon и причин передачи управления человеку (Browser Handoff).
// BOUNDARIES: Запрещены зависимости от Engine/PlatformServices и нелокализованные технические строки.
// CONTEXT: Вынесенное расширение локализации браузерных политик для AppStrings+SubagentsAndSandbox (DesignSystem/Localization).

package import Domain
import Foundation

package extension AppStrings {
    private enum BrowserHorizonTokens {
        static let horizonExternalBadgeKey = "browser.viewer.horizon.externalWeb"
        static let horizonLocalBadgeFormatKey = "browser.viewer.horizon.localDevPreviewFormat"
        static let horizonExternalDescKey = "browser.horizon.externalWeb.description"
        static let horizonLocalDescFormatKey = "browser.horizon.localDevPreview.descriptionFormat"
        static let handoffBotTitleKey = "workspace.browserHandoff.reason.antiBotChallenge"
        static let handoffAuthTitleKey = "workspace.browserHandoff.reason.authenticationOrSSO"
        static let handoffFinancialTitleKey = "workspace.browserHandoff.reason.paymentRequired"
        static let handoffAgentTitleKey = "workspace.browserHandoff.reason.agentRequested"
        static let handoffBotDescKey = "browser.handoff.reason.botDetection.description"
        static let handoffAuthDescKey = "browser.handoff.reason.auth.description"
        static let handoffFinancialDescKey = "browser.handoff.reason.financial.description"
        static let handoffAgentDescKey = "browser.handoff.reason.agentRequested.description"
    }

    // MARK: - BrowserNetworkHorizonMode & BrowserHumanHandoffReason

    static func browserHorizonBadge(_ mode: BrowserNetworkHorizonMode, manager: LanguageManager? = nil) -> String {
        switch mode {
        case .externalWeb:
            tr(
                BrowserHorizonTokens.horizonExternalBadgeKey,
                manager: manager
            )
        case let .localDevPreview(port):
            trFormat(
                BrowserHorizonTokens.horizonLocalBadgeFormatKey,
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
                manager: manager
            )
        case let .localDevPreview(port):
            trFormat(
                BrowserHorizonTokens.horizonLocalDescFormatKey,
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
                manager: manager
            )
        case .authenticationOrSSO:
            tr(
                BrowserHorizonTokens.handoffAuthTitleKey,
                manager: manager
            )
        case .sensitiveFinancialOrPayment:
            tr(
                BrowserHorizonTokens.handoffFinancialTitleKey,
                manager: manager
            )
        case .explicitlyRequestedByAgent:
            tr(
                BrowserHorizonTokens.handoffAgentTitleKey,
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
                manager: manager
            )
        case .authenticationOrSSO:
            tr(
                BrowserHorizonTokens.handoffAuthDescKey,
                manager: manager
            )
        case .sensitiveFinancialOrPayment:
            tr(
                BrowserHorizonTokens.handoffFinancialDescKey,
                manager: manager
            )
        case .explicitlyRequestedByAgent:
            tr(
                BrowserHorizonTokens.handoffAgentDescKey,
                manager: manager
            )
        }
    }
}
