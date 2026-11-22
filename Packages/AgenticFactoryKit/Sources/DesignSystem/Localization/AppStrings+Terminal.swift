// ABOUTME: Localized string accessors for the integrated PTY terminal widget and input mode controls.
// ROLE: Isolates terminal localization keys inside DesignSystem without coupling to FeatureTerminal.
// BOUNDARIES: Uses AppStrings.tr and LanguageManager only; never imports SwiftTerm or PresentationState.
// CONTEXT: Consumed by FeatureTerminal views and accessibility labels.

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
