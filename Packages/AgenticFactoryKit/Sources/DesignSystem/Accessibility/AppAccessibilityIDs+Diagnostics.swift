// ABOUTME: DesignSystem/Accessibility/AppAccessibilityIDs+Diagnostics.swift
// ROLE: Канонические accessibility-идентификаторы для виджетов логов, артефактов и песочницы FeatureDiagnostics.
// BOUNDARIES: Запрещены ручные строковые конкатенации в обход AppAccessibilityIDs.scopedID; pure string константы.
// CONTEXT: Обеспечивает стабильные UI-селекторы для инспектора диагностики, модальных окон и аудита безопасности.

import Foundation

package extension AppAccessibilityIDs {
    /// Accessibility identifiers for logs, artifacts, and browser takeover controls.
    enum Diagnostics {
        private enum Tokens {
            static let scope = "diagnostics"
            static let logsRoot = "logs.root"
            static let logsLevelFilterAll = "logs.level.all"
            static let logsLevelFilter = "logs.level"
            static let logsActorMenuButton = "logs.actorMenuButton"
            static let logsActorFilter = "logs.actor"
            static let logsSortOption = "logs.sort"
            static let logsClearButton = "logs.clearButton"
            static let logsClearConfirmPopover = "logs.clearConfirmPopover"
            static let logsClearConfirmButton = "logs.clearConfirmButton"
            static let logsClearCancelButton = "logs.clearCancelButton"
            static let logsErrorBanner = "logs.errorBanner"
            static let logsEntryRow = "logs.entry"
            static let logsEntryToggle = "logs.entry.toggle"
            static let logsEntryCopy = "logs.entry.copy"
            static let logsEntrySaveAsLesson = "logs.entry.saveAsLesson"

            static let artifactsRoot = "artifacts.root"
            static let artifactsKindFilterAll = "artifacts.kind.all"
            static let artifactsKindFilter = "artifacts.kind"
            static let artifactsHandoffsFilter = "artifacts.handoffsFilter"
            static let artifactsFilterMenuButton = "artifacts.filterMenuButton"
            static let artifactsGroupRow = "artifacts.group"
            static let artifactsItemRow = "artifacts.item"
            static let artifactsRevealButton = "artifacts.reveal"
            static let artifactsDeleteButton = "artifacts.delete"
            static let artifactsDeleteConfirmPopover = "artifacts.deleteConfirmPopover"
            static let artifactsDeleteConfirmButton = "artifacts.deleteConfirm"
            static let artifactsDeleteCancelButton = "artifacts.deleteCancel"

            static let browserModal = "browser.modal"
            static let browserCloseButton = "browser.closeButton"
            static let browserTakeoverToggle = "browser.takeoverToggle"
            static let browserHandoffBanner = "browser.handoffBanner"
            static let browserCloseSessionButton = "browser.closeSessionButton"
            static let browserBackButton = "browser.backButton"
            static let browserForwardButton = "browser.forwardButton"
            static let browserReloadButton = "browser.reloadButton"
            static let browserAddressField = "browser.addressField"
            static let browserHorizonBadge = "browser.horizonBadge"
            static let browserPerformancePill = "browser.performancePill"
            static let browserAuditShieldButton = "browser.auditShieldButton"
            static let browserAuditPopover = "browser.auditPopover"
            static let browserResetSessionButton = "browser.resetSessionButton"
            static let browserModeSwitcher = "browser.modeSwitcher"
            static let browserViewportSwitcher = "browser.viewportSwitcher"
            static let browserScreenshotButton = "browser.screenshotButton"
            static let browserOpenExternalButton = "browser.openExternalButton"
            static let browserResumeAgentButton = "browser.resumeAgentButton"

            static let securityAuditRoot = "securityAudit.root"
            static let securityAuditFilterMenu = "securityAudit.filterMenu"
            static let securityAuditClearButton = "securityAudit.clearButton"
            static let securityAuditEventRow = "securityAudit.event"
        }

        package static let logsRoot = scopedID(Tokens.scope, Tokens.logsRoot)
        package static let logsLevelFilterAll = scopedID(Tokens.scope, Tokens.logsLevelFilterAll)
        package static let logsActorMenuButton = scopedID(Tokens.scope, Tokens.logsActorMenuButton)
        package static let logsClearButton = scopedID(Tokens.scope, Tokens.logsClearButton)
        package static let logsClearConfirmPopover = scopedID(Tokens.scope, Tokens.logsClearConfirmPopover)
        package static let logsClearConfirmButton = scopedID(Tokens.scope, Tokens.logsClearConfirmButton)
        package static let logsClearCancelButton = scopedID(Tokens.scope, Tokens.logsClearCancelButton)
        package static let logsErrorBanner = scopedID(Tokens.scope, Tokens.logsErrorBanner)

        package static let artifactsRoot = scopedID(Tokens.scope, Tokens.artifactsRoot)
        package static let artifactsKindFilterAll = scopedID(Tokens.scope, Tokens.artifactsKindFilterAll)
        package static let diagnosticsArtifactsHandoffsFilter = scopedID(Tokens.scope, Tokens.artifactsHandoffsFilter)
        package static let artifactsFilterMenuButton = scopedID(Tokens.scope, Tokens.artifactsFilterMenuButton)

        package static let browserModal = scopedID(Tokens.scope, Tokens.browserModal)
        package static let browserCloseButton = scopedID(Tokens.scope, Tokens.browserCloseButton)
        package static let browserTakeoverToggle = scopedID(Tokens.scope, Tokens.browserTakeoverToggle)
        package static let browserHandoffBanner = scopedID(Tokens.scope, Tokens.browserHandoffBanner)
        package static let browserCloseSessionButton = scopedID(Tokens.scope, Tokens.browserCloseSessionButton)
        package static let browserBackButton = scopedID(Tokens.scope, Tokens.browserBackButton)
        package static let browserForwardButton = scopedID(Tokens.scope, Tokens.browserForwardButton)
        package static let browserReloadButton = scopedID(Tokens.scope, Tokens.browserReloadButton)
        package static let browserAddressField = scopedID(Tokens.scope, Tokens.browserAddressField)
        package static let browserHorizonBadge = scopedID(Tokens.scope, Tokens.browserHorizonBadge)
        package static let browserPerformancePill = scopedID(Tokens.scope, Tokens.browserPerformancePill)
        package static let browserAuditShieldButton = scopedID(Tokens.scope, Tokens.browserAuditShieldButton)
        package static let browserAuditPopover = scopedID(Tokens.scope, Tokens.browserAuditPopover)
        package static let browserResetSessionButton = scopedID(Tokens.scope, Tokens.browserResetSessionButton)
        package static let browserModeSwitcher = scopedID(Tokens.scope, Tokens.browserModeSwitcher)
        package static let browserViewportSwitcher = scopedID(Tokens.scope, Tokens.browserViewportSwitcher)
        package static let browserScreenshotButton = scopedID(Tokens.scope, Tokens.browserScreenshotButton)
        package static let browserOpenExternalButton = scopedID(Tokens.scope, Tokens.browserOpenExternalButton)
        package static let browserResumeAgentButton = scopedID(Tokens.scope, Tokens.browserResumeAgentButton)

        package static let securityAuditRoot = scopedID(Tokens.scope, Tokens.securityAuditRoot)
        package static let securityAuditFilterMenu = scopedID(Tokens.scope, Tokens.securityAuditFilterMenu)
        package static let securityAuditClearButton = scopedID(Tokens.scope, Tokens.securityAuditClearButton)

        package static func securityAuditEventRow(_ eventID: String) -> String {
            scopedID(Tokens.scope, Tokens.securityAuditEventRow, item: eventID)
        }

        package static func logsLevelFilter(_ rawLevel: String) -> String {
            scopedID(Tokens.scope, Tokens.logsLevelFilter, item: rawLevel)
        }

        package static func logsActorFilter(_ rawActor: String) -> String {
            scopedID(Tokens.scope, Tokens.logsActorFilter, item: rawActor)
        }

        package static func logsSortOption(_ rawOrder: String) -> String {
            scopedID(Tokens.scope, Tokens.logsSortOption, item: rawOrder)
        }

        package static func logsEntryRow(_ entryID: String) -> String {
            scopedID(Tokens.scope, Tokens.logsEntryRow, item: entryID)
        }

        package static func logsEntryToggle(_ entryID: String) -> String {
            scopedID(Tokens.scope, Tokens.logsEntryToggle, item: entryID)
        }

        package static func logsEntryCopy(_ entryID: String) -> String {
            scopedID(Tokens.scope, Tokens.logsEntryCopy, item: entryID)
        }

        package static func logsSaveAsLessonButton(_ entryID: String) -> String {
            scopedID(Tokens.scope, Tokens.logsEntrySaveAsLesson, item: entryID)
        }

        package static func artifactsKindFilter(_ rawKind: String) -> String {
            scopedID(Tokens.scope, Tokens.artifactsKindFilter, item: rawKind)
        }

        package static func artifactsGroupRow(_ rawKind: String) -> String {
            scopedID(Tokens.scope, Tokens.artifactsGroupRow, item: rawKind)
        }

        package static func artifactsItemRow(_ fileName: String) -> String {
            scopedID(Tokens.scope, Tokens.artifactsItemRow, item: fileName)
        }

        package static func artifactsRevealButton(_ fileName: String) -> String {
            scopedID(Tokens.scope, Tokens.artifactsRevealButton, item: fileName)
        }

        package static func artifactsDeleteButton(_ fileName: String) -> String {
            scopedID(Tokens.scope, Tokens.artifactsDeleteButton, item: fileName)
        }

        package static func artifactsDeleteConfirmPopover(_ fileName: String) -> String {
            scopedID(Tokens.scope, Tokens.artifactsDeleteConfirmPopover, item: fileName)
        }

        package static func artifactsDeleteConfirmButton(_ fileName: String) -> String {
            scopedID(Tokens.scope, Tokens.artifactsDeleteConfirmButton, item: fileName)
        }

        package static func artifactsDeleteCancelButton(_ fileName: String) -> String {
            scopedID(Tokens.scope, Tokens.artifactsDeleteCancelButton, item: fileName)
        }
    }
}
