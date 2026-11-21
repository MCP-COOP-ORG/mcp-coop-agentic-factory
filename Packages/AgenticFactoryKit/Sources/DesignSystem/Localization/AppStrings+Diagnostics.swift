// ABOUTME: DesignSystem/Localization/AppStrings+Diagnostics.swift
// ROLE: Typed localization strings for FeatureDiagnostics widgets (Logs, Artifacts, Browser Takeover Modal).
// BOUNDARIES: Pure DesignSystem localization layer using AppStrings.tr/trFormat; no Domain business logic or WebKit imports.
// CONTEXT: Модуль DesignSystem (Localization) пакета AgenticFactoryKit.

import Foundation

package extension AppStrings {
    /// Localized copy for runtime logs, quarantined artifacts, and the hardened browser takeover modal.
    enum Diagnostics {
        private enum Keys {
            static let allTitle = "inspector.sort.all.title"
            static let allTooltip = "inspector.sort.all.tooltip"
            static let logsTitle = "inspector.logs.title"
            static let logsClearButton = "diagnostics.logs.clearButton"
            static let logsClearConfirmTitle = "diagnostics.logs.clearConfirmTitle"
            static let logsClearConfirmMessage = "diagnostics.logs.clearConfirmMessage"
            static let logsEmptyTitle = "diagnostics.logs.emptyTitle"
            static let logsEmptySubtitle = "diagnostics.logs.emptySubtitle"
            static let logsErrorTitle = "diagnostics.logs.errorTitle"

            static let artifactsTitle = "inspector.artifacts.title"
            static let artifactsEmptyTitle = "diagnostics.artifacts.emptyTitle"
            static let artifactsEmptySubtitle = "diagnostics.artifacts.emptySubtitle"
            static let artifactsRevealTooltip = "diagnostics.artifacts.revealTooltip"
            static let artifactsDeleteTooltip = "diagnostics.artifacts.deleteTooltip"
            static let artifactsDeleteConfirmTitle = "diagnostics.artifacts.deleteConfirmTitle"
            static let artifactsDeleteConfirmMessage = "diagnostics.artifacts.deleteConfirmMessage"
            static let artifactsDeleteConfirmAction = "diagnostics.artifacts.deleteConfirmAction"
            static let artifactsDeleteCancelAction = "diagnostics.artifacts.deleteCancelAction"
            static let artifactsSecurityBadge = "diagnostics.artifacts.securityBadge"
            static let artifactsFilterTooltip = "diagnostics.artifacts.filterTooltip"
            static let artifactsSortNewest = "diagnostics.artifacts.sortNewest"
            static let artifactsSortName = "diagnostics.artifacts.sortName"

            static let browserModalTitle = "browser.viewer.modalTitle"
            static let browserCloseTooltip = "browser.viewer.closeTooltip"
            static let browserAddressPlaceholder = "browser.viewer.addressPlaceholder"
            static let browserEmptyTitle = "browser.viewer.emptySessionTitle"
            static let browserEmptySubtitle = "browser.viewer.emptySessionSubtitle"
            static let browserTakeoverToggle = "browser.viewer.interactiveTakeoverToggle"
            static let browserTakeoverHint = "browser.viewer.interactiveTakeoverHint"
            static let browserInteractiveActiveLabel = "browser.viewer.interactiveActiveLabel"
            static let browserReadOnlyShieldLabel = "browser.viewer.readOnlyShieldLabel"
            static let browserHostFactsVisitedFormat = "browser.viewer.hostFactsVisitedFormat"
            static let browserHostFactsBlockedFormat = "browser.viewer.hostFactsBlockedFormat"
            static let browserHostFactsDownloadsFormat = "browser.viewer.hostFactsDownloadsFormat"
            static let browserHostFactsInjectionFormat = "browser.viewer.hostFactsInjectionWarningFormat"
            static let browserHandoffBannerTitle = "workspace.browserHandoff.bannerTitle"
            static let browserCloseSessionButton = "diagnostics.browser.closeSessionButton"
        }

        package static func allTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.allTitle, default: "All", manager: manager)
        }

        package static func allTooltip(manager: LanguageManager? = nil) -> String {
            tr(Keys.allTooltip, default: "Show All (Reset Sort)", manager: manager)
        }

        package static func logsTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.logsTitle, default: "Logs", manager: manager)
        }

        package static func logsClearButton(manager: LanguageManager? = nil) -> String {
            tr(Keys.logsClearButton, default: "Clear", manager: manager)
        }

        package static func logsClearConfirmTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.logsClearConfirmTitle, default: "Clear Runtime Logs?", manager: manager)
        }

        package static func logsClearConfirmMessage(_ count: Int, manager: LanguageManager? = nil) -> String {
            trFormat(
                Keys.logsClearConfirmMessage,
                default: "Remove %lld log entry(ies) from this session view?",
                manager: manager,
                count
            )
        }

        package static func logsEmptyTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.logsEmptyTitle, default: "No Runtime Logs", manager: manager)
        }

        package static func logsEmptySubtitle(manager: LanguageManager? = nil) -> String {
            tr(
                Keys.logsEmptySubtitle,
                default: "Agent execution, tool calls, and sandbox events will stream here.",
                manager: manager
            )
        }

        package static func logsErrorTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.logsErrorTitle, default: "Diagnostics Error", manager: manager)
        }

        package static func artifactsTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.artifactsTitle, default: "Artifacts", manager: manager)
        }

        package static func artifactsEmptyTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.artifactsEmptyTitle, default: "No Artifacts Yet", manager: manager)
        }

        package static func artifactsEmptySubtitle(manager: LanguageManager? = nil) -> String {
            tr(
                Keys.artifactsEmptySubtitle,
                default: "Generated plans, walkthroughs, screenshots, and attachments appear here.",
                manager: manager
            )
        }

        package static func artifactsRevealTooltip(manager: LanguageManager? = nil) -> String {
            tr(Keys.artifactsRevealTooltip, default: "Reveal in Finder", manager: manager)
        }

        package static func artifactsDeleteTooltip(manager: LanguageManager? = nil) -> String {
            tr(Keys.artifactsDeleteTooltip, default: "Delete Artifact", manager: manager)
        }

        package static func artifactsDeleteConfirmTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.artifactsDeleteConfirmTitle, default: "Delete Artifact?", manager: manager)
        }

        package static func artifactsDeleteConfirmMessage(_ fileName: String,
                                                          manager: LanguageManager? = nil) -> String {
            trFormat(
                Keys.artifactsDeleteConfirmMessage,
                default: "Delete %@ permanently? This cannot be undone.",
                manager: manager,
                fileName
            )
        }

        package static func artifactsDeleteConfirmAction(manager: LanguageManager? = nil) -> String {
            tr(Keys.artifactsDeleteConfirmAction, default: "Delete", manager: manager)
        }

        package static func artifactsDeleteCancelAction(manager: LanguageManager? = nil) -> String {
            tr(Keys.artifactsDeleteCancelAction, default: "Cancel", manager: manager)
        }

        package static func artifactsSecurityBadge(manager: LanguageManager? = nil) -> String {
            tr(Keys.artifactsSecurityBadge, default: "Quarantined", manager: manager)
        }

        package static func artifactsFilterTooltip(manager: LanguageManager? = nil) -> String {
            tr(Keys.artifactsFilterTooltip, default: "Filter & Sort Artifacts", manager: manager)
        }

        package static func artifactsSortNewest(manager: LanguageManager? = nil) -> String {
            tr(Keys.artifactsSortNewest, default: "Newest First", manager: manager)
        }

        package static func artifactsSortName(manager: LanguageManager? = nil) -> String {
            tr(Keys.artifactsSortName, default: "By Name", manager: manager)
        }

        package static func browserModalTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.browserModalTitle, default: "[SA-4] Hardened Browser", manager: manager)
        }

        package static func browserCloseTooltip(manager: LanguageManager? = nil) -> String {
            tr(Keys.browserCloseTooltip, default: "Close Browser Viewer (Esc)", manager: manager)
        }

        package static func browserAddressPlaceholder(manager: LanguageManager? = nil) -> String {
            tr(Keys.browserAddressPlaceholder, default: "about:blank — Waiting for [SA-4] navigation", manager: manager)
        }

        package static func browserEmptyTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.browserEmptyTitle, default: "Ephemeral Browser Session Ready", manager: manager)
        }

        package static func browserEmptySubtitle(manager: LanguageManager? = nil) -> String {
            tr(
                Keys.browserEmptySubtitle,
                default: "Non-persistent WKWebView sandbox with isolated DOM world and Split-Horizon network shield.",
                manager: manager
            )
        }

        package static func browserTakeoverToggle(manager: LanguageManager? = nil) -> String {
            tr(Keys.browserTakeoverToggle, default: "Interactive Takeover", manager: manager)
        }

        package static func browserTakeoverHint(manager: LanguageManager? = nil) -> String {
            tr(
                Keys.browserTakeoverHint,
                default: "Enable mouse and keyboard input to complete login, payment, or anti-bot verification.",
                manager: manager
            )
        }

        package static func browserInteractiveActiveLabel(manager: LanguageManager? = nil) -> String {
            tr(Keys.browserInteractiveActiveLabel, default: "User Control Active", manager: manager)
        }

        package static func browserReadOnlyShieldLabel(manager: LanguageManager? = nil) -> String {
            tr(Keys.browserReadOnlyShieldLabel, default: "Read-Only Viewport", manager: manager)
        }

        package static func browserHostFactsVisited(_ count: Int, manager: LanguageManager? = nil) -> String {
            trFormat(Keys.browserHostFactsVisitedFormat, default: "Visited origins: %d", manager: manager, count)
        }

        package static func browserHostFactsBlocked(_ count: Int, manager: LanguageManager? = nil) -> String {
            trFormat(Keys.browserHostFactsBlockedFormat, default: "Blocked: %d", manager: manager, count)
        }

        package static func browserHostFactsDownloads(_ count: Int, manager: LanguageManager? = nil) -> String {
            trFormat(
                Keys.browserHostFactsDownloadsFormat,
                default: "Quarantined downloads: %d",
                manager: manager,
                count
            )
        }

        package static func browserHostFactsInjection(_ count: Int, manager: LanguageManager? = nil) -> String {
            trFormat(
                Keys.browserHostFactsInjectionFormat,
                default: "Injection signals blocked: %d",
                manager: manager,
                count
            )
        }

        package static func browserHandoffBannerTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.browserHandoffBannerTitle, default: "Browser Paused — Human Takeover Required", manager: manager)
        }

        package static func browserCloseSessionButton(manager: LanguageManager? = nil) -> String {
            tr(Keys.browserCloseSessionButton, default: "End Browser Session", manager: manager)
        }
    }
}
