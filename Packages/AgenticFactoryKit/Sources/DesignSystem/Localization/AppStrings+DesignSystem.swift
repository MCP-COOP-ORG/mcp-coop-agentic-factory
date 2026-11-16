// ABOUTME: DesignSystem/Localization/AppStrings+DesignSystem.swift
// ROLE: Типизированные строки локализации для витрины DesignSystem, модального хоста, эскалаций и баннеров.
// BOUNDARIES: Содержит исключительно типизированные обёртки ключей Localizable.xcstrings через AppStrings.tr / trFormat без UI-вёрстки.
// CONTEXT: Расширяет AppStrings локализованными строками для витрины DesignSystem, модальных окон и баннеров.

package extension AppStrings {
    private enum DesignSystemKeys {
        static let modeSmokeKey = "ds.mode.smoke"
        static let modeSmokeDefault = "Smoke Diagnostics"
        static let modeShowcaseKey = "ds.mode.showcase"
        static let modeShowcaseDefault = "DesignSystem Showcase"

        static let galleryTitleKey = "ds.gallery.title"
        static let galleryTitleDefault = "DesignSystem Component Gallery"
        static let gallerySubtitleKey = "ds.gallery.subtitle"
        static let gallerySubtitleDefault = "Interactive primitives, semantic tones, and composite patterns"
        static let sectionPaletteKey = "ds.gallery.section.palette"
        static let sectionPaletteDefault = "Semantic Palette & Tones"
        static let sectionButtonsKey = "ds.gallery.section.buttons"
        static let sectionButtonsDefault = "Buttons, Icon Actions & Popovers"
        static let sectionInputsKey = "ds.gallery.section.inputs"
        static let sectionInputsDefault = "Inputs, Toggles & Segmented Controls"
        static let sectionBadgesKey = "ds.gallery.section.badges"
        static let sectionBadgesDefault = "Surfaces, Badges, Chips & Empty States"
        static let sectionPatternsKey = "ds.gallery.section.patterns"
        static let sectionPatternsDefault = "Info Tiles, Tree Rows & Banners"
        static let searchPlaceholderKey = "ds.gallery.searchPlaceholder"
        static let searchPlaceholderDefault = "Filter components..."
        static let clearInputTooltipKey = "ds.gallery.clearInputTooltip"
        static let clearInputTooltipDefault = "Clear input"
        static let demoBannerButtonKey = "ds.gallery.demoBannerButton"
        static let demoBannerButtonDefault = "Trigger Banner"
        static let demoEscalationButtonKey = "ds.gallery.demoEscalationButton"
        static let demoEscalationButtonDefault = "Trigger Escalation"
        static let demoModalButtonKey = "ds.gallery.demoModalButton"
        static let demoModalButtonDefault = "Open Modal"
        static let demoPopoverButtonKey = "ds.gallery.demoPopoverButton"
        static let demoPopoverButtonDefault = "Open Popover"
    }

    private enum ModalKeys {
        static let closeTooltipKey = "ds.modal.closeTooltip"
        static let closeTooltipDefault = "Close"
        static let closeButtonKey = "ds.modal.closeButton"
        static let closeButtonDefault = "Close"
        static let escalationTitleKey = "ds.modal.escalation.title"
        static let escalationTitleDefault = "Security Escalation Required"
        static let escalationQueueFormatKey = "ds.modal.escalation.queueFormat"
        static let escalationQueueFormatDefault = "+%d in queue"
        static let escalationAllowOnceKey = "ds.modal.escalation.allowOnce"
        static let escalationAllowOnceDefault = "Allow Once"
        static let escalationAllowSessionKey = "ds.modal.escalation.allowSession"
        static let escalationAllowSessionDefault = "Allow for Session"
        static let escalationDenyKey = "ds.modal.escalation.deny"
        static let escalationDenyDefault = "Deny"
        static let placeholderSettingsTitleKey = "ds.modal.placeholder.settingsTitle"
        static let placeholderSettingsTitleDefault = "Settings"
        static let placeholderDiffTitleKey = "ds.modal.placeholder.diffTitle"
        static let placeholderDiffTitleDefault = "Diff Viewer"
        static let placeholderMCPEditorTitleKey = "ds.modal.placeholder.mcpEditorTitle"
        static let placeholderMCPEditorTitleDefault = "MCP Connector Editor"
        static let placeholderModelEditorTitleKey = "ds.modal.placeholder.modelEditorTitle"
        static let placeholderModelEditorTitleDefault = "Model Editor"
        static let placeholderBrowserTitleKey = "ds.modal.placeholder.browserTitle"
        static let placeholderBrowserTitleDefault = "Subagent Browser"
        static let placeholderShadowTitleKey = "ds.modal.placeholder.shadowTitle"
        static let placeholderShadowTitleDefault = "Shadow Dry-Run Review"
        static let placeholderBodyKey = "ds.modal.placeholder.body"
        static let placeholderBodyDefault = "Modal frame wired to ModalRouter. Dedicated feature view plugs into this route."
        static let bannerDismissTooltipKey = "ds.banner.dismissTooltip"
        static let bannerDismissTooltipDefault = "Dismiss banner"
    }

    /// Локализованные строки для стенда `DesignSystemGalleryView` и переключателя режимов.
    enum DesignSystem {
        package static func modeSmoke(manager: LanguageManager? = nil) -> String {
            tr(DesignSystemKeys.modeSmokeKey, default: DesignSystemKeys.modeSmokeDefault, manager: manager)
        }

        package static func modeShowcase(manager: LanguageManager? = nil) -> String {
            tr(DesignSystemKeys.modeShowcaseKey, default: DesignSystemKeys.modeShowcaseDefault, manager: manager)
        }

        package static func title(manager: LanguageManager? = nil) -> String {
            tr(DesignSystemKeys.galleryTitleKey, default: DesignSystemKeys.galleryTitleDefault, manager: manager)
        }

        package static func subtitle(manager: LanguageManager? = nil) -> String {
            tr(DesignSystemKeys.gallerySubtitleKey, default: DesignSystemKeys.gallerySubtitleDefault, manager: manager)
        }

        package static func sectionPalette(manager: LanguageManager? = nil) -> String {
            tr(DesignSystemKeys.sectionPaletteKey, default: DesignSystemKeys.sectionPaletteDefault, manager: manager)
        }

        package static func sectionButtons(manager: LanguageManager? = nil) -> String {
            tr(DesignSystemKeys.sectionButtonsKey, default: DesignSystemKeys.sectionButtonsDefault, manager: manager)
        }

        package static func sectionInputs(manager: LanguageManager? = nil) -> String {
            tr(DesignSystemKeys.sectionInputsKey, default: DesignSystemKeys.sectionInputsDefault, manager: manager)
        }

        package static func sectionBadges(manager: LanguageManager? = nil) -> String {
            tr(DesignSystemKeys.sectionBadgesKey, default: DesignSystemKeys.sectionBadgesDefault, manager: manager)
        }

        package static func sectionPatterns(manager: LanguageManager? = nil) -> String {
            tr(DesignSystemKeys.sectionPatternsKey, default: DesignSystemKeys.sectionPatternsDefault, manager: manager)
        }

        package static func searchPlaceholder(manager: LanguageManager? = nil) -> String {
            tr(DesignSystemKeys.searchPlaceholderKey, default: DesignSystemKeys.searchPlaceholderDefault, manager: manager)
        }

        package static func clearInputTooltip(manager: LanguageManager? = nil) -> String {
            tr(DesignSystemKeys.clearInputTooltipKey, default: DesignSystemKeys.clearInputTooltipDefault, manager: manager)
        }

        package static func demoBannerButton(manager: LanguageManager? = nil) -> String {
            tr(DesignSystemKeys.demoBannerButtonKey, default: DesignSystemKeys.demoBannerButtonDefault, manager: manager)
        }

        package static func demoEscalationButton(manager: LanguageManager? = nil) -> String {
            tr(DesignSystemKeys.demoEscalationButtonKey, default: DesignSystemKeys.demoEscalationButtonDefault, manager: manager)
        }

        package static func demoModalButton(manager: LanguageManager? = nil) -> String {
            tr(DesignSystemKeys.demoModalButtonKey, default: DesignSystemKeys.demoModalButtonDefault, manager: manager)
        }

        package static func demoPopoverButton(manager: LanguageManager? = nil) -> String {
            tr(DesignSystemKeys.demoPopoverButtonKey, default: DesignSystemKeys.demoPopoverButtonDefault, manager: manager)
        }
    }

    /// Локализованные строки для модального хоста, эскалаций безопасности и баннеров.
    enum Modal {
        package static func closeTooltip(manager: LanguageManager? = nil) -> String {
            tr(ModalKeys.closeTooltipKey, default: ModalKeys.closeTooltipDefault, manager: manager)
        }

        package static func closeButton(manager: LanguageManager? = nil) -> String {
            tr(ModalKeys.closeButtonKey, default: ModalKeys.closeButtonDefault, manager: manager)
        }

        package static func escalationTitle(manager: LanguageManager? = nil) -> String {
            tr(ModalKeys.escalationTitleKey, default: ModalKeys.escalationTitleDefault, manager: manager)
        }

        package static func escalationQueue(_ remainingCount: Int, manager: LanguageManager? = nil) -> String {
            trFormat(
                ModalKeys.escalationQueueFormatKey,
                default: ModalKeys.escalationQueueFormatDefault,
                manager: manager,
                remainingCount
            )
        }

        package static func escalationAllowOnce(manager: LanguageManager? = nil) -> String {
            tr(ModalKeys.escalationAllowOnceKey, default: ModalKeys.escalationAllowOnceDefault, manager: manager)
        }

        package static func escalationAllowSession(manager: LanguageManager? = nil) -> String {
            tr(ModalKeys.escalationAllowSessionKey, default: ModalKeys.escalationAllowSessionDefault, manager: manager)
        }

        package static func escalationDeny(manager: LanguageManager? = nil) -> String {
            tr(ModalKeys.escalationDenyKey, default: ModalKeys.escalationDenyDefault, manager: manager)
        }

        package static func placeholderSettingsTitle(manager: LanguageManager? = nil) -> String {
            tr(ModalKeys.placeholderSettingsTitleKey, default: ModalKeys.placeholderSettingsTitleDefault, manager: manager)
        }

        package static func placeholderDiffTitle(manager: LanguageManager? = nil) -> String {
            tr(ModalKeys.placeholderDiffTitleKey, default: ModalKeys.placeholderDiffTitleDefault, manager: manager)
        }

        package static func placeholderMCPEditorTitle(manager: LanguageManager? = nil) -> String {
            tr(ModalKeys.placeholderMCPEditorTitleKey, default: ModalKeys.placeholderMCPEditorTitleDefault, manager: manager)
        }

        package static func placeholderModelEditorTitle(manager: LanguageManager? = nil) -> String {
            tr(ModalKeys.placeholderModelEditorTitleKey, default: ModalKeys.placeholderModelEditorTitleDefault, manager: manager)
        }

        package static func placeholderBrowserTitle(manager: LanguageManager? = nil) -> String {
            tr(ModalKeys.placeholderBrowserTitleKey, default: ModalKeys.placeholderBrowserTitleDefault, manager: manager)
        }

        package static func placeholderShadowTitle(manager: LanguageManager? = nil) -> String {
            tr(ModalKeys.placeholderShadowTitleKey, default: ModalKeys.placeholderShadowTitleDefault, manager: manager)
        }

        package static func placeholderBody(manager: LanguageManager? = nil) -> String {
            tr(ModalKeys.placeholderBodyKey, default: ModalKeys.placeholderBodyDefault, manager: manager)
        }

        package static func bannerDismissTooltip(manager: LanguageManager? = nil) -> String {
            tr(ModalKeys.bannerDismissTooltipKey, default: ModalKeys.bannerDismissTooltipDefault, manager: manager)
        }
    }
}
