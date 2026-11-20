// ABOUTME: DesignSystem/Accessibility/AppAccessibilityIDs+Chat.swift
// ROLE: Канонические accessibility-идентификаторы таймлайна чата, карточек ходов, Undo и интерактивных слэш-карточек.
// BOUNDARIES: Запрещены ручные строковые конкатенации в обход AppAccessibilityIDs.scopedID.
// CONTEXT: Модуль DesignSystem (Accessibility) пакета AgenticFactoryKit.

package import Foundation

package extension AppAccessibilityIDs {
    enum Chat {
        private enum Tokens {
            static let scope = "chat"
            static let timeline = "timeline"
            static let emptyState = "emptyState"
            static let errorBanner = "errorBanner"
            static let stickyModeBanner = "stickyModeBanner"
            static let turn = "turn"
            static let undoButton = "undoButton"
            static let undoConfirmationBanner = "undoConfirmationBanner"
            static let undoRevertFilesToggle = "undoRevertFilesToggle"
            static let undoConfirmButton = "undoConfirmButton"
            static let undoCancelButton = "undoCancelButton"
            static let copyMessageButton = "copyMessageButton"
            static let copyCodeButton = "copyCodeButton"
            static let grillCard = "grillCard"
            static let grillOption = "grillOption"
            static let grillCustomAnswerField = "grillCustomAnswerField"
            static let grillSubmitButton = "grillSubmitButton"
            static let learnCard = "learnCard"
            static let learnSaveButton = "learnSaveButton"
            static let learnDismissButton = "learnDismissButton"
            static let planProceedButton = "planProceedButton"
            static let anchorRailItem = "anchorRailItem"
            static let anchorRailGroup = "anchorRailGroup"
            static let stepsAccordion = "stepsAccordion"
            static let interactiveOverlay = "interactiveOverlay"
            static let overlayMinimizeButton = "overlayMinimizeButton"
            static let openLiveBrowserButton = "openLiveBrowserButton"
            static let rateTurnPositiveButton = "rateTurnPositiveButton"
            static let rateTurnNegativeButton = "rateTurnNegativeButton"
        }

        package static let timeline = scopedID(Tokens.scope, Tokens.timeline)
        package static let emptyState = scopedID(Tokens.scope, Tokens.emptyState)
        package static let errorBanner = scopedID(Tokens.scope, Tokens.errorBanner)
        package static let stickyModeBanner = scopedID(Tokens.scope, Tokens.stickyModeBanner)
        package static let undoConfirmationBanner = scopedID(Tokens.scope, Tokens.undoConfirmationBanner)
        package static let undoRevertFilesToggle = scopedID(Tokens.scope, Tokens.undoRevertFilesToggle)
        package static let undoConfirmButton = scopedID(Tokens.scope, Tokens.undoConfirmButton)
        package static let undoCancelButton = scopedID(Tokens.scope, Tokens.undoCancelButton)
        package static let grillCard = scopedID(Tokens.scope, Tokens.grillCard)
        package static let grillCustomAnswerField = scopedID(Tokens.scope, Tokens.grillCustomAnswerField)
        package static let grillSubmitButton = scopedID(Tokens.scope, Tokens.grillSubmitButton)
        package static let learnCard = scopedID(Tokens.scope, Tokens.learnCard)
        package static let learnSaveButton = scopedID(Tokens.scope, Tokens.learnSaveButton)
        package static let learnDismissButton = scopedID(Tokens.scope, Tokens.learnDismissButton)
        package static let interactiveOverlay = scopedID(Tokens.scope, Tokens.interactiveOverlay)
        package static let overlayMinimizeButton = scopedID(Tokens.scope, Tokens.overlayMinimizeButton)
        package static let openLiveBrowserButton = scopedID(Tokens.scope, Tokens.openLiveBrowserButton)

        package static func turn(_ id: UUID) -> String {
            scopedID(Tokens.scope, Tokens.turn, item: id.uuidString)
        }

        package static func undoButton(_ id: UUID) -> String {
            scopedID(Tokens.scope, Tokens.undoButton, item: id.uuidString)
        }

        package static func copyMessageButton(_ id: UUID) -> String {
            scopedID(Tokens.scope, Tokens.copyMessageButton, item: id.uuidString)
        }

        package static func copyCodeButton(turnID: UUID, blockID: Int) -> String {
            scopedID(Tokens.scope, Tokens.copyCodeButton, item: "\(turnID.uuidString).\(blockID)")
        }

        package static func grillOption(_ optionID: String) -> String {
            scopedID(Tokens.scope, Tokens.grillOption, item: optionID)
        }

        package static func planProceedButton(_ id: UUID) -> String {
            scopedID(Tokens.scope, Tokens.planProceedButton, item: id.uuidString)
        }

        package static func anchorRailItem(_ id: UUID) -> String {
            scopedID(Tokens.scope, Tokens.anchorRailItem, item: id.uuidString)
        }

        package static func anchorRailGroup(_ groupID: String) -> String {
            scopedID(Tokens.scope, Tokens.anchorRailGroup, item: groupID)
        }

        package static func stepsAccordion(_ id: UUID) -> String {
            scopedID(Tokens.scope, Tokens.stepsAccordion, item: id.uuidString)
        }

        package static func rateTurnPositiveButton(_ id: UUID) -> String {
            scopedID(Tokens.scope, Tokens.rateTurnPositiveButton, item: id.uuidString)
        }

        package static func rateTurnNegativeButton(_ id: UUID) -> String {
            scopedID(Tokens.scope, Tokens.rateTurnNegativeButton, item: id.uuidString)
        }
    }
}
