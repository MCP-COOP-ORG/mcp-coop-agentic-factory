// ABOUTME: DesignSystem/Localization/AppStrings+Terminal.swift
// ROLE: Типизированные строки локализации для встроенного PTY-терминала и контролов режима ввода.
// BOUNDARIES: Чистый слой локализации через AppStrings.tr и LanguageManager; запрещены импорты SwiftTerm и PresentationState.
// CONTEXT: Обеспечивает локализованные метки и подсказки для терминальных представлений FeatureTerminal.

package extension AppStrings {
    enum Terminal {
        package static func promptModeTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("workspace.inputMode.prompt.title", manager: manager)
        }

        package static func promptModeTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("workspace.inputMode.prompt.tooltip", manager: manager)
        }

        package static func terminalModeTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("workspace.inputMode.terminal.title", manager: manager)
        }

        package static func terminalModeTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("workspace.inputMode.terminal.tooltip", manager: manager)
        }

        package static func toggleMenuTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("workspace.inputMode.toggleMenu", manager: manager)
        }

        package static func clearBufferTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("workspace.terminal.clear.tooltip", manager: manager)
        }

        package static func restartShellTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("workspace.terminal.restart.tooltip", manager: manager)
        }

        package static func noSessionTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("workspace.terminal.empty.title", manager: manager)
        }

        package static func noSessionSubtitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                "workspace.terminal.empty.subtitle",
                manager: manager
            )
        }

        package static func previewModeBadge(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("workspace.terminal.preview.badge", manager: manager)
        }
    }
}
