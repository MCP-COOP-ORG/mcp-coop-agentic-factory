// ABOUTME: DesignSystem/Localization/AppStrings+DesignSystem.swift
// ROLE: Типизированные строки локализации для витрины DesignSystem, модального хоста, эскалаций и баннеров.
// BOUNDARIES: Содержит исключительно типизированные обёртки ключей Localizable.xcstrings через AppStrings.tr / trFormat без UI-вёрстки.
// CONTEXT: Расширяет AppStrings локализованными строками для витрины DesignSystem, модальных окон и баннеров.

package extension AppStrings {
    private enum DesignSystemKeys {
        static let galleryTitleKey = "ds.gallery.title"
        static let gallerySubtitleKey = "ds.gallery.subtitle"
        static let sectionPaletteKey = "ds.gallery.section.palette"
        static let sectionButtonsKey = "ds.gallery.section.buttons"
        static let sectionInputsKey = "ds.gallery.section.inputs"
        static let sectionBadgesKey = "ds.gallery.section.badges"
        static let sectionPatternsKey = "ds.gallery.section.patterns"
        static let searchPlaceholderKey = "ds.gallery.searchPlaceholder"
        static let clearInputTooltipKey = "ds.gallery.clearInputTooltip"
        static let demoBannerButtonKey = "ds.gallery.demoBannerButton"
        static let demoEscalationButtonKey = "ds.gallery.demoEscalationButton"
        static let demoModalButtonKey = "ds.gallery.demoModalButton"
        static let demoPopoverButtonKey = "ds.gallery.demoPopoverButton"
    }

    private enum ModalKeys {
        static let closeTooltipKey = "ds.modal.closeTooltip"
        static let closeButtonKey = "ds.modal.closeButton"
        static let escalationTitleKey = "ds.modal.escalation.title"
        static let escalationQueueFormatKey = "ds.modal.escalation.queueFormat"
        static let escalationAllowOnceKey = "ds.modal.escalation.allowOnce"
        static let escalationAllowSessionKey = "ds.modal.escalation.allowSession"
        static let escalationAllowProjectKey = "workspace.escalation.domain.allowForProject"
        static let escalationDenyKey = "ds.modal.escalation.deny"
        static let projectTrustTitleKey = "workspace.trustBanner.title"
        static let projectTrustSubtitleKey = "workspace.trustBanner.subtitle"
        static let projectTrustApproveKey = "workspace.trustBanner.trustButton"
        static let projectTrustStayRestrictedKey = "workspace.trustBanner.stayRestricted"
        static let bannerDismissTooltipKey = "ds.banner.dismissTooltip"
    }

    /// Локализованные строки для стенда `DesignSystemGalleryView` и переключателя режимов.
    enum DesignSystem {
        package static func title(manager: LanguageManager? = nil) -> String {
            tr(DesignSystemKeys.galleryTitleKey, manager: manager)
        }

        package static func subtitle(manager: LanguageManager? = nil) -> String {
            tr(DesignSystemKeys.gallerySubtitleKey, manager: manager)
        }

        package static func sectionPalette(manager: LanguageManager? = nil) -> String {
            tr(DesignSystemKeys.sectionPaletteKey, manager: manager)
        }

        package static func sectionButtons(manager: LanguageManager? = nil) -> String {
            tr(DesignSystemKeys.sectionButtonsKey, manager: manager)
        }

        package static func sectionInputs(manager: LanguageManager? = nil) -> String {
            tr(DesignSystemKeys.sectionInputsKey, manager: manager)
        }

        package static func sectionBadges(manager: LanguageManager? = nil) -> String {
            tr(DesignSystemKeys.sectionBadgesKey, manager: manager)
        }

        package static func sectionPatterns(manager: LanguageManager? = nil) -> String {
            tr(DesignSystemKeys.sectionPatternsKey, manager: manager)
        }

        package static func searchPlaceholder(manager: LanguageManager? = nil) -> String {
            tr(
                DesignSystemKeys.searchPlaceholderKey,
                manager: manager
            )
        }

        package static func clearInputTooltip(manager: LanguageManager? = nil) -> String {
            tr(
                DesignSystemKeys.clearInputTooltipKey,
                manager: manager
            )
        }

        package static func demoBannerButton(manager: LanguageManager? = nil) -> String {
            tr(
                DesignSystemKeys.demoBannerButtonKey,
                manager: manager
            )
        }

        package static func demoEscalationButton(manager: LanguageManager? = nil) -> String {
            tr(
                DesignSystemKeys.demoEscalationButtonKey,
                manager: manager
            )
        }

        package static func demoModalButton(manager: LanguageManager? = nil) -> String {
            tr(DesignSystemKeys.demoModalButtonKey, manager: manager)
        }

        package static func demoPopoverButton(manager: LanguageManager? = nil) -> String {
            tr(
                DesignSystemKeys.demoPopoverButtonKey,
                manager: manager
            )
        }
    }

    /// Локализованные строки для модального хоста, эскалаций безопасности и баннеров.
    enum Modal {
        package static func closeTooltip(manager: LanguageManager? = nil) -> String {
            tr(ModalKeys.closeTooltipKey, manager: manager)
        }

        package static func closeButton(manager: LanguageManager? = nil) -> String {
            tr(ModalKeys.closeButtonKey, manager: manager)
        }

        package static func escalationTitle(manager: LanguageManager? = nil) -> String {
            tr(ModalKeys.escalationTitleKey, manager: manager)
        }

        package static func escalationQueue(_ remainingCount: Int, manager: LanguageManager? = nil) -> String {
            trFormat(
                ModalKeys.escalationQueueFormatKey,
                manager: manager,
                remainingCount
            )
        }

        package static func escalationAllowOnce(manager: LanguageManager? = nil) -> String {
            tr(ModalKeys.escalationAllowOnceKey, manager: manager)
        }

        package static func escalationAllowSession(manager: LanguageManager? = nil) -> String {
            tr(ModalKeys.escalationAllowSessionKey, manager: manager)
        }

        package static func escalationAllowProject(manager: LanguageManager? = nil) -> String {
            tr(ModalKeys.escalationAllowProjectKey, manager: manager)
        }

        package static func escalationDeny(manager: LanguageManager? = nil) -> String {
            tr(ModalKeys.escalationDenyKey, manager: manager)
        }

        package static func projectTrustTitle(manager: LanguageManager? = nil) -> String {
            tr(ModalKeys.projectTrustTitleKey, manager: manager)
        }

        package static func projectTrustSubtitle(manager: LanguageManager? = nil) -> String {
            tr(ModalKeys.projectTrustSubtitleKey, manager: manager)
        }

        package static func projectTrustApprove(manager: LanguageManager? = nil) -> String {
            tr(ModalKeys.projectTrustApproveKey, manager: manager)
        }

        package static func projectTrustStayRestricted(manager: LanguageManager? = nil) -> String {
            tr(ModalKeys.projectTrustStayRestrictedKey, manager: manager)
        }

        package static func bannerDismissTooltip(manager: LanguageManager? = nil) -> String {
            tr(ModalKeys.bannerDismissTooltipKey, manager: manager)
        }
    }
}
