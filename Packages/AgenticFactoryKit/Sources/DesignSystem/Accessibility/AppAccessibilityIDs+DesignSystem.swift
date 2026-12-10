// ABOUTME: DesignSystem/Accessibility/AppAccessibilityIDs+DesignSystem.swift
// ROLE: Детерминированные accessibility-идентификаторы для стенда DesignSystem, модального хоста и баннеров.
// BOUNDARIES: Все идентификаторы формируются строго через AppAccessibilityIDs.scopedID(...).
// CONTEXT: Расширяет AppAccessibilityIDs стабильными идентификаторами компонентов DesignSystem и модального хоста.

package extension AppAccessibilityIDs {
    private enum DesignSystemTokens {
        static let dsScope = "ds"
        static let modalScope = "modal"

        static let modeSwitcher = "modeSwitcher"
        static let galleryRoot = "galleryRoot"
        static let demoBannerButton = "demoBannerButton"
        static let demoEscalationButton = "demoEscalationButton"
        static let demoModalButton = "demoModalButton"
        static let demoPopoverButton = "demoPopoverButton"
        static let searchField = "searchField"

        static let bannerContainer = "bannerContainer"
        static let bannerDismissButton = "bannerDismissButton"
        static let sheetContainer = "sheetContainer"
        static let sheetCloseButton = "sheetCloseButton"
        static let escalationContainer = "escalationContainer"
        static let escalationAllowOnceButton = "escalationAllowOnceButton"
        static let escalationAllowSessionButton = "escalationAllowSessionButton"
        static let escalationAllowProjectButton = "escalationAllowProjectButton"
        static let escalationDenyButton = "escalationDenyButton"
    }

    /// Идентификаторы стенда компонентов `DesignSystemGalleryView` и переключателя режимов.
    enum DesignSystem {
        package static let modeSwitcher = scopedID(DesignSystemTokens.dsScope, DesignSystemTokens.modeSwitcher)
        package static let galleryRoot = scopedID(DesignSystemTokens.dsScope, DesignSystemTokens.galleryRoot)
        package static let demoBannerButton = scopedID(DesignSystemTokens.dsScope, DesignSystemTokens.demoBannerButton)
        package static let demoEscalationButton = scopedID(
            DesignSystemTokens.dsScope,
            DesignSystemTokens.demoEscalationButton
        )
        package static let demoModalButton = scopedID(DesignSystemTokens.dsScope, DesignSystemTokens.demoModalButton)
        package static let demoPopoverButton = scopedID(
            DesignSystemTokens.dsScope,
            DesignSystemTokens.demoPopoverButton
        )
        package static let searchField = scopedID(DesignSystemTokens.dsScope, DesignSystemTokens.searchField)
    }

    /// Идентификаторы модального хоста, верхнего баннера и диалога эскалации безопасности.
    enum Modal {
        package static let bannerContainer = scopedID(DesignSystemTokens.modalScope, DesignSystemTokens.bannerContainer)
        package static let bannerDismissButton = scopedID(
            DesignSystemTokens.modalScope,
            DesignSystemTokens.bannerDismissButton
        )
        package static let sheetContainer = scopedID(DesignSystemTokens.modalScope, DesignSystemTokens.sheetContainer)
        package static let sheetCloseButton = scopedID(
            DesignSystemTokens.modalScope,
            DesignSystemTokens.sheetCloseButton
        )
        package static let escalationContainer = scopedID(
            DesignSystemTokens.modalScope,
            DesignSystemTokens.escalationContainer
        )
        package static let escalationAllowOnceButton = scopedID(
            DesignSystemTokens.modalScope,
            DesignSystemTokens.escalationAllowOnceButton
        )
        package static let escalationAllowSessionButton = scopedID(
            DesignSystemTokens.modalScope,
            DesignSystemTokens.escalationAllowSessionButton
        )
        package static let escalationAllowProjectButton = scopedID(
            DesignSystemTokens.modalScope,
            DesignSystemTokens.escalationAllowProjectButton
        )
        package static let escalationDenyButton = scopedID(
            DesignSystemTokens.modalScope,
            DesignSystemTokens.escalationDenyButton
        )
    }
}
