// ABOUTME: DesignSystem/Localization/AppStrings+SettingsShortcuts.swift
// ROLE: Типизированные EN/RU строки локализации для раздела «Команды» (Shortcuts) в окне настроек.
// BOUNDARIES: Чистые обёртки над AppStrings.tr (Bundle.module); без бизнес-логики и сторов.
// CONTEXT: Обеспечивает Zero-Hardcode копирайт категорий, команд, подсказок рекордера и предупреждений о конфликтах.

package import Domain
import Foundation

package extension AppStrings.Settings {
    private enum ShortcutKeys {
        static let tabTitle = "settings.shortcuts.title"
        static let subtitle = "settings.shortcuts.subtitle"
        static let searchPlaceholder = "settings.shortcuts.searchPlaceholder"
        static let resetAllButton = "settings.shortcuts.resetAll"
        static let resetCommandTooltip = "settings.shortcuts.resetCommandTooltip"
        static let addShortcutTooltip = "settings.shortcuts.addShortcutTooltip"
        static let removeShortcutTooltip = "settings.shortcuts.removeShortcutTooltip"
        static let recordingPlaceholder = "settings.shortcuts.recordingPlaceholder"
        static let cancelRecordingTooltip = "settings.shortcuts.cancelRecordingTooltip"
        static let unassignedPlaceholder = "settings.shortcuts.unassignedPlaceholder"
        static let emptySearchTitle = "settings.shortcuts.emptySearchTitle"
        static let emptySearchSubtitle = "settings.shortcuts.emptySearchSubtitle"
        static let conflictBadgeFormat = "settings.shortcuts.conflictBadgeFormat"
        static let validationMissingModifier = "settings.shortcuts.validation.missingModifier"
        static let validationReservedSystem = "settings.shortcuts.validation.reservedSystem"
        static let categoryNavigation = "settings.shortcuts.category.navigation"
        static let commandNewConversation = "settings.shortcuts.command.newConversation"
        static let commandNewProject = "settings.shortcuts.command.newProject"
        static let commandFocusSearch = "settings.shortcuts.command.focusSearch"
        static let commandTogglePinSession = "settings.shortcuts.command.togglePinSession"
        static let commandToggleArchiveSession = "settings.shortcuts.command.toggleArchiveSession"
    }

    static func shortcutsTabTitle(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(ShortcutKeys.tabTitle, manager: manager)
    }

    static func shortcutsSubtitle(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(ShortcutKeys.subtitle, manager: manager)
    }

    static func shortcutsSearchPlaceholder(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(ShortcutKeys.searchPlaceholder, manager: manager)
    }

    static func shortcutsResetAllButton(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(ShortcutKeys.resetAllButton, manager: manager)
    }

    static func shortcutsResetCommandTooltip(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(ShortcutKeys.resetCommandTooltip, manager: manager)
    }

    static func shortcutsAddTooltip(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(ShortcutKeys.addShortcutTooltip, manager: manager)
    }

    static func shortcutsRemoveTooltip(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(ShortcutKeys.removeShortcutTooltip, manager: manager)
    }

    static func shortcutsRecordingPlaceholder(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(ShortcutKeys.recordingPlaceholder, manager: manager)
    }

    static func shortcutsCancelRecordingTooltip(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(ShortcutKeys.cancelRecordingTooltip, manager: manager)
    }

    static func shortcutsUnassignedPlaceholder(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(ShortcutKeys.unassignedPlaceholder, manager: manager)
    }

    static func shortcutsEmptySearchTitle(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(ShortcutKeys.emptySearchTitle, manager: manager)
    }

    static func shortcutsEmptySearchSubtitle(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(ShortcutKeys.emptySearchSubtitle, manager: manager)
    }

    static func shortcutsConflictBadge(
        _ otherCommandTitle: String,
        manager: LanguageManager? = nil
    ) -> String {
        AppStrings.trFormat(ShortcutKeys.conflictBadgeFormat, manager: manager, otherCommandTitle)
    }

    static func shortcutsValidationMessage(
        for issue: KeyboardShortcutValidationIssue,
        manager: LanguageManager? = nil
    ) -> String {
        switch issue {
        case .missingModifier:
            AppStrings.tr(ShortcutKeys.validationMissingModifier, manager: manager)
        case .reservedSystemShortcut:
            AppStrings.tr(ShortcutKeys.validationReservedSystem, manager: manager)
        }
    }

    static func shortcutCategoryTitle(
        _ category: AppShortcutCategory,
        manager: LanguageManager? = nil
    ) -> String {
        switch category {
        case .navigation:
            AppStrings.tr(ShortcutKeys.categoryNavigation, manager: manager)
        }
    }

    static func shortcutCommandTitle(
        _ command: AppShortcutCommandID,
        manager: LanguageManager? = nil
    ) -> String {
        switch command {
        case .newConversation:
            AppStrings.tr(ShortcutKeys.commandNewConversation, manager: manager)
        case .newProject:
            AppStrings.tr(ShortcutKeys.commandNewProject, manager: manager)
        case .focusSearch:
            AppStrings.tr(ShortcutKeys.commandFocusSearch, manager: manager)
        case .togglePinSession:
            AppStrings.tr(ShortcutKeys.commandTogglePinSession, manager: manager)
        case .toggleArchiveSession:
            AppStrings.tr(ShortcutKeys.commandToggleArchiveSession, manager: manager)
        }
    }
}
