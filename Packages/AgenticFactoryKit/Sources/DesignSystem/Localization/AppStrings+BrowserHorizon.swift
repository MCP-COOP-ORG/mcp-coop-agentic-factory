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
        static let modeObserveKey = "browser.mode.observe"
        static let modeTakeoverKey = "browser.mode.takeover"
        static let modeObserveDescKey = "browser.mode.observe.description"
        static let modeTakeoverDescKey = "browser.mode.takeover.description"
        static let viewportDesktopKey = "browser.viewport.desktop"
        static let viewportTabletKey = "browser.viewport.tablet"
        static let viewportMobileKey = "browser.viewport.mobile"
        static let navBackTooltipKey = "browser.nav.backTooltip"
        static let navForwardTooltipKey = "browser.nav.forwardTooltip"
        static let navReloadTooltipKey = "browser.nav.reloadTooltip"
        static let navStopTooltipKey = "browser.nav.stopTooltip"
        static let footerScreenshotKey = "browser.footer.screenshot"
        static let footerScreenshotSavedKey = "browser.footer.screenshotSaved"
        static let footerOpenExternalKey = "browser.footer.openExternal"
        static let footerResumeAgentKey = "browser.footer.resumeAgent"
        static let auditTitleKey = "browser.audit.title"
        static let auditShieldTooltipKey = "browser.audit.shieldTooltip"
        static let auditVisitedTitleKey = "browser.audit.visitedTitle"
        static let auditBlockedTitleKey = "browser.audit.blockedTitle"
        static let auditDownloadsTitleKey = "browser.audit.downloadsTitle"
        static let auditInjectionsTitleKey = "browser.audit.injectionsTitle"
        static let auditEmptyValueKey = "browser.audit.emptyValue"
        static let auditResetSessionKey = "browser.audit.resetSession"
        static let headerPerformanceFormatKey = "browser.header.performanceFormat"
        static let headerPerformancePlaceholderKey = "browser.header.performancePlaceholder"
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

    // MARK: - XL Live Browser Controls & Audit

    static func browserInteractionModeTitle(
        _ mode: BrowserInteractionMode,
        manager: LanguageManager? = nil
    ) -> String {
        switch mode {
        case .observe: tr(BrowserHorizonTokens.modeObserveKey, manager: manager)
        case .takeover: tr(BrowserHorizonTokens.modeTakeoverKey, manager: manager)
        }
    }

    static func browserInteractionModeDescription(
        _ mode: BrowserInteractionMode,
        manager: LanguageManager? = nil
    ) -> String {
        switch mode {
        case .observe: tr(BrowserHorizonTokens.modeObserveDescKey, manager: manager)
        case .takeover: tr(BrowserHorizonTokens.modeTakeoverDescKey, manager: manager)
        }
    }

    static func browserViewportPresetTitle(
        _ preset: BrowserViewportPreset,
        manager: LanguageManager? = nil
    ) -> String {
        switch preset {
        case .desktop: tr(BrowserHorizonTokens.viewportDesktopKey, manager: manager)
        case .tablet: tr(BrowserHorizonTokens.viewportTabletKey, manager: manager)
        case .mobile: tr(BrowserHorizonTokens.viewportMobileKey, manager: manager)
        }
    }

    static func browserBackTooltip(manager: LanguageManager? = nil) -> String {
        tr(BrowserHorizonTokens.navBackTooltipKey, manager: manager)
    }

    static func browserForwardTooltip(manager: LanguageManager? = nil) -> String {
        tr(BrowserHorizonTokens.navForwardTooltipKey, manager: manager)
    }

    static func browserReloadTooltip(manager: LanguageManager? = nil) -> String {
        tr(BrowserHorizonTokens.navReloadTooltipKey, manager: manager)
    }

    static func browserStopTooltip(manager: LanguageManager? = nil) -> String {
        tr(BrowserHorizonTokens.navStopTooltipKey, manager: manager)
    }

    static func browserScreenshotButton(manager: LanguageManager? = nil) -> String {
        tr(BrowserHorizonTokens.footerScreenshotKey, manager: manager)
    }

    static func browserScreenshotSavedBanner(manager: LanguageManager? = nil) -> String {
        tr(BrowserHorizonTokens.footerScreenshotSavedKey, manager: manager)
    }

    static func browserOpenExternalButton(manager: LanguageManager? = nil) -> String {
        tr(BrowserHorizonTokens.footerOpenExternalKey, manager: manager)
    }

    static func browserResumeAgentButton(manager: LanguageManager? = nil) -> String {
        tr(BrowserHorizonTokens.footerResumeAgentKey, manager: manager)
    }

    static func browserAuditTitle(manager: LanguageManager? = nil) -> String {
        tr(BrowserHorizonTokens.auditTitleKey, manager: manager)
    }

    static func browserAuditShieldTooltip(manager: LanguageManager? = nil) -> String {
        tr(BrowserHorizonTokens.auditShieldTooltipKey, manager: manager)
    }

    static func browserAuditVisitedTitle(manager: LanguageManager? = nil) -> String {
        tr(BrowserHorizonTokens.auditVisitedTitleKey, manager: manager)
    }

    static func browserAuditBlockedTitle(manager: LanguageManager? = nil) -> String {
        tr(BrowserHorizonTokens.auditBlockedTitleKey, manager: manager)
    }

    static func browserAuditDownloadsTitle(manager: LanguageManager? = nil) -> String {
        tr(BrowserHorizonTokens.auditDownloadsTitleKey, manager: manager)
    }

    static func browserAuditInjectionsTitle(manager: LanguageManager? = nil) -> String {
        tr(BrowserHorizonTokens.auditInjectionsTitleKey, manager: manager)
    }

    static func browserAuditEmptyValue(manager: LanguageManager? = nil) -> String {
        tr(BrowserHorizonTokens.auditEmptyValueKey, manager: manager)
    }

    static func browserAuditResetButton(manager: LanguageManager? = nil) -> String {
        tr(BrowserHorizonTokens.auditResetSessionKey, manager: manager)
    }

    static func browserPerformancePill(
        statusCode: Int,
        durationMs: Int,
        manager: LanguageManager? = nil
    ) -> String {
        trFormat(BrowserHorizonTokens.headerPerformanceFormatKey, manager: manager, statusCode, durationMs)
    }

    static func browserPerformancePlaceholder(manager: LanguageManager? = nil) -> String {
        tr(BrowserHorizonTokens.headerPerformancePlaceholderKey, manager: manager)
    }
}
