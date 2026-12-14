// ABOUTME: DesignSystem/Localization/AppStrings+Updates.swift
// ROLE: Типизированные EN/RU строки локализации для трекера обновлений в тулбаре, поповере, меню и Настройках.
// BOUNDARIES: Чистые обёртки над AppStrings.tr (Bundle.module); без бизнес-логики и прямых обращений к Sparkle.
// CONTEXT: Обеспечивает Zero-Hardcode копирайт жизненного цикла автообновлений MCP COOP.

package import Domain
import Foundation

package extension AppStrings {
    /// Локализованные строки подсистемы автообновлений (`Sparkle 2` + нативный UI).
    enum Updates {
        private enum Keys {
            static let menuCheckForUpdates = "updates.menu.checkForUpdates"
            static let pillReadyFormat = "updates.pill.readyFormat"
            static let pillAvailableFormat = "updates.pill.availableFormat"
            static let pillDownloading = "updates.pill.downloading"
            static let pillInstalling = "updates.pill.installing"
            static let popoverTitleFormat = "updates.popover.titleFormat"
            static let popoverVersionArrowFormat = "updates.popover.versionArrowFormat"
            static let popoverReadySubtitle = "updates.popover.readySubtitle"
            static let popoverAvailableSubtitle = "updates.popover.availableSubtitle"
            static let popoverDownloadingSubtitle = "updates.popover.downloadingSubtitle"
            static let popoverExtractingSubtitle = "updates.popover.extractingSubtitle"
            static let popoverInstallingSubtitle = "updates.popover.installingSubtitle"
            static let popoverRestartAction = "updates.popover.restartAction"
            static let popoverDownloadAction = "updates.popover.downloadAction"
            static let popoverChangelogAction = "updates.popover.changelogAction"
            static let popoverLaterAction = "updates.popover.laterAction"
            static let popoverSkipAction = "updates.popover.skipAction"
            static let settingsSectionTitle = "updates.settings.title"
            static let settingsSectionSubtitle = "updates.settings.subtitle"
            static let settingsCurrentVersionLabel = "updates.settings.currentVersionLabel"
            static let settingsChannelLabel = "updates.settings.channelLabel"
            static let settingsChannelBeta = "updates.settings.channel.beta"
            static let settingsChannelStable = "updates.settings.channel.stable"
            static let settingsAutoCheckToggle = "updates.settings.autoCheckToggle"
            static let settingsAutoDownloadToggle = "updates.settings.autoDownloadToggle"
            static let settingsCheckNowAction = "updates.settings.checkNowAction"
            static let settingsCheckingAction = "updates.settings.checkingAction"
            static let settingsUpToDateStatus = "updates.settings.upToDateStatus"
            static let settingsReadyStatusFormat = "updates.settings.readyStatusFormat"
            static let settingsFailedStatusFormat = "updates.settings.failedStatusFormat"
            static let settingsChangelogAction = "updates.settings.changelogAction"
        }

        package static func menuCheckForUpdates(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.menuCheckForUpdates, manager: manager)
        }

        package static func pillReady(version: String, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat(Keys.pillReadyFormat, manager: manager, version)
        }

        package static func pillAvailable(version: String, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat(Keys.pillAvailableFormat, manager: manager, version)
        }

        package static func pillDownloading(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.pillDownloading, manager: manager)
        }

        package static func pillInstalling(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.pillInstalling, manager: manager)
        }

        package static func popoverTitle(version: String, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat(Keys.popoverTitleFormat, manager: manager, version)
        }

        package static func popoverVersionArrow(
            current: String,
            target: String,
            manager: LanguageManager? = nil
        ) -> String {
            AppStrings.trFormat(Keys.popoverVersionArrowFormat, manager: manager, current, target)
        }

        package static func popoverReadySubtitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.popoverReadySubtitle, manager: manager)
        }

        package static func popoverAvailableSubtitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.popoverAvailableSubtitle, manager: manager)
        }

        package static func popoverDownloadingSubtitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.popoverDownloadingSubtitle, manager: manager)
        }

        package static func popoverExtractingSubtitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.popoverExtractingSubtitle, manager: manager)
        }

        package static func popoverInstallingSubtitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.popoverInstallingSubtitle, manager: manager)
        }

        package static func popoverRestartAction(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.popoverRestartAction, manager: manager)
        }

        package static func popoverDownloadAction(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.popoverDownloadAction, manager: manager)
        }

        package static func popoverChangelogAction(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.popoverChangelogAction, manager: manager)
        }

        package static func popoverLaterAction(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.popoverLaterAction, manager: manager)
        }

        package static func popoverSkipAction(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.popoverSkipAction, manager: manager)
        }

        package static func settingsSectionTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.settingsSectionTitle, manager: manager)
        }

        package static func settingsSectionSubtitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.settingsSectionSubtitle, manager: manager)
        }

        package static func settingsCurrentVersionLabel(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.settingsCurrentVersionLabel, manager: manager)
        }

        package static func settingsChannelLabel(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.settingsChannelLabel, manager: manager)
        }

        package static func channelTitle(_ channel: AppUpdateChannel, manager: LanguageManager? = nil) -> String {
            switch channel {
            case .beta:
                AppStrings.tr(Keys.settingsChannelBeta, manager: manager)
            case .stable:
                AppStrings.tr(Keys.settingsChannelStable, manager: manager)
            }
        }

        package static func settingsAutoCheckToggle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.settingsAutoCheckToggle, manager: manager)
        }

        package static func settingsAutoDownloadToggle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.settingsAutoDownloadToggle, manager: manager)
        }

        package static func settingsCheckNowAction(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.settingsCheckNowAction, manager: manager)
        }

        package static func settingsCheckingAction(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.settingsCheckingAction, manager: manager)
        }

        package static func settingsUpToDateStatus(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.settingsUpToDateStatus, manager: manager)
        }

        package static func settingsReadyStatus(version: String, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat(Keys.settingsReadyStatusFormat, manager: manager, version)
        }

        package static func settingsFailedStatus(message: String, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat(Keys.settingsFailedStatusFormat, manager: manager, message)
        }

        package static func settingsChangelogAction(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.settingsChangelogAction, manager: manager)
        }
    }
}
