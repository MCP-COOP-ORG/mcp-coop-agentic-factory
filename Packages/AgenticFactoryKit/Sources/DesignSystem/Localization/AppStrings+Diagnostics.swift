// ABOUTME: DesignSystem/Localization/AppStrings+Diagnostics.swift
// ROLE: Типизированные строки локализации для виджетов логов, артефактов и модальных окон FeatureDiagnostics.
// BOUNDARIES: Чистый слой локализации через AppStrings.tr/trFormat; без доменной логики и импортов WebKit.
// CONTEXT: Обеспечивает локализованные заголовки, фильтры и сообщения для диагностического инспектора и аудита.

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
            static let logsFilterSecurity = "diagnostics.logs.filterSecurity"
            static let logsFilterTooltip = "diagnostics.logs.filterTooltip"
            static let logsSortNewest = "diagnostics.logs.sortNewest"
            static let logsSortOldest = "diagnostics.logs.sortOldest"
            static let logsSortSeverity = "diagnostics.logs.sortSeverity"
            static let logsSortActor = "diagnostics.logs.sortActor"
            static let logsSaveAsLessonTooltip = "diagnostics.logs.saveAsLessonTooltip"
            static let logsRemoveFromLessonsTooltip = "diagnostics.logs.removeFromLessonsTooltip"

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
            tr(Keys.allTitle, manager: manager)
        }

        package static func allTooltip(manager: LanguageManager? = nil) -> String {
            tr(Keys.allTooltip, manager: manager)
        }

        package static func logsTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.logsTitle, manager: manager)
        }

        package static func logsClearButton(manager: LanguageManager? = nil) -> String {
            tr(Keys.logsClearButton, manager: manager)
        }

        package static func logsClearConfirmTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.logsClearConfirmTitle, manager: manager)
        }

        package static func logsClearConfirmMessage(_ count: Int, manager: LanguageManager? = nil) -> String {
            trFormat(
                Keys.logsClearConfirmMessage,
                manager: manager,
                count
            )
        }

        package static func logsEmptyTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.logsEmptyTitle, manager: manager)
        }

        package static func logsEmptySubtitle(manager: LanguageManager? = nil) -> String {
            tr(
                Keys.logsEmptySubtitle,
                manager: manager
            )
        }

        package static func logsErrorTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.logsErrorTitle, manager: manager)
        }

        package static func logsFilterSecurity(manager: LanguageManager? = nil) -> String {
            tr(Keys.logsFilterSecurity, manager: manager)
        }

        package static func logsFilterTooltip(manager: LanguageManager? = nil) -> String {
            tr(Keys.logsFilterTooltip, manager: manager)
        }

        package static func logsSortNewest(manager: LanguageManager? = nil) -> String {
            tr(Keys.logsSortNewest, manager: manager)
        }

        package static func logsSortOldest(manager: LanguageManager? = nil) -> String {
            tr(Keys.logsSortOldest, manager: manager)
        }

        package static func logsSortSeverity(manager: LanguageManager? = nil) -> String {
            tr(Keys.logsSortSeverity, manager: manager)
        }

        package static func logsSortActor(manager: LanguageManager? = nil) -> String {
            tr(Keys.logsSortActor, manager: manager)
        }

        package static func logsSaveAsLessonTooltip(manager: LanguageManager? = nil) -> String {
            tr(Keys.logsSaveAsLessonTooltip, manager: manager)
        }

        package static func logsRemoveFromLessonsTooltip(manager: LanguageManager? = nil) -> String {
            tr(Keys.logsRemoveFromLessonsTooltip, manager: manager)
        }

        package static func artifactsTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.artifactsTitle, manager: manager)
        }

        package static func artifactsEmptyTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.artifactsEmptyTitle, manager: manager)
        }

        package static func artifactsEmptySubtitle(manager: LanguageManager? = nil) -> String {
            tr(
                Keys.artifactsEmptySubtitle,
                manager: manager
            )
        }

        package static func artifactsRevealTooltip(manager: LanguageManager? = nil) -> String {
            tr(Keys.artifactsRevealTooltip, manager: manager)
        }

        package static func artifactsDeleteTooltip(manager: LanguageManager? = nil) -> String {
            tr(Keys.artifactsDeleteTooltip, manager: manager)
        }

        package static func artifactsDeleteConfirmTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.artifactsDeleteConfirmTitle, manager: manager)
        }

        package static func artifactsDeleteConfirmMessage(_ fileName: String,
                                                          manager: LanguageManager? = nil) -> String {
            trFormat(
                Keys.artifactsDeleteConfirmMessage,
                manager: manager,
                fileName
            )
        }

        package static func artifactsDeleteConfirmAction(manager: LanguageManager? = nil) -> String {
            tr(Keys.artifactsDeleteConfirmAction, manager: manager)
        }

        package static func artifactsDeleteCancelAction(manager: LanguageManager? = nil) -> String {
            tr(Keys.artifactsDeleteCancelAction, manager: manager)
        }

        package static func artifactsSecurityBadge(manager: LanguageManager? = nil) -> String {
            tr(Keys.artifactsSecurityBadge, manager: manager)
        }

        package static func artifactsFilterTooltip(manager: LanguageManager? = nil) -> String {
            tr(Keys.artifactsFilterTooltip, manager: manager)
        }

        package static func artifactsSortNewest(manager: LanguageManager? = nil) -> String {
            tr(Keys.artifactsSortNewest, manager: manager)
        }

        package static func artifactsSortName(manager: LanguageManager? = nil) -> String {
            tr(Keys.artifactsSortName, manager: manager)
        }

        package static func browserModalTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.browserModalTitle, manager: manager)
        }

        package static func browserCloseTooltip(manager: LanguageManager? = nil) -> String {
            tr(Keys.browserCloseTooltip, manager: manager)
        }

        package static func browserAddressPlaceholder(manager: LanguageManager? = nil) -> String {
            tr(Keys.browserAddressPlaceholder, manager: manager)
        }

        package static func browserEmptyTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.browserEmptyTitle, manager: manager)
        }

        package static func browserEmptySubtitle(manager: LanguageManager? = nil) -> String {
            tr(
                Keys.browserEmptySubtitle,
                manager: manager
            )
        }

        package static func browserTakeoverToggle(manager: LanguageManager? = nil) -> String {
            tr(Keys.browserTakeoverToggle, manager: manager)
        }

        package static func browserTakeoverHint(manager: LanguageManager? = nil) -> String {
            tr(
                Keys.browserTakeoverHint,
                manager: manager
            )
        }

        package static func browserInteractiveActiveLabel(manager: LanguageManager? = nil) -> String {
            tr(Keys.browserInteractiveActiveLabel, manager: manager)
        }

        package static func browserReadOnlyShieldLabel(manager: LanguageManager? = nil) -> String {
            tr(Keys.browserReadOnlyShieldLabel, manager: manager)
        }

        package static func browserHostFactsVisited(_ count: Int, manager: LanguageManager? = nil) -> String {
            trFormat(Keys.browserHostFactsVisitedFormat, manager: manager, count)
        }

        package static func browserHostFactsBlocked(_ count: Int, manager: LanguageManager? = nil) -> String {
            trFormat(Keys.browserHostFactsBlockedFormat, manager: manager, count)
        }

        package static func browserHostFactsDownloads(_ count: Int, manager: LanguageManager? = nil) -> String {
            trFormat(
                Keys.browserHostFactsDownloadsFormat,
                manager: manager,
                count
            )
        }

        package static func browserHostFactsInjection(_ count: Int, manager: LanguageManager? = nil) -> String {
            trFormat(
                Keys.browserHostFactsInjectionFormat,
                manager: manager,
                count
            )
        }

        package static func browserHandoffBannerTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.browserHandoffBannerTitle, manager: manager)
        }

        package static func browserCloseSessionButton(manager: LanguageManager? = nil) -> String {
            tr(Keys.browserCloseSessionButton, manager: manager)
        }
    }
}
