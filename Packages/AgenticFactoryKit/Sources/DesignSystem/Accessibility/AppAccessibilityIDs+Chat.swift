// ABOUTME: DesignSystem/Accessibility/AppAccessibilityIDs+Chat.swift
// ROLE: Канонические accessibility-идентификаторы таймлайна чата, карточек ходов, Undo и интерактивных слэш-карточек.
// BOUNDARIES: Запрещены ручные строковые конкатенации в обход AppAccessibilityIDs.scopedID.
// CONTEXT: Обеспечивает детерминированные UI-селекторы для ленты чата, карточек ходов и интерактивных оверлеев FeatureChat.

package import Foundation

package extension AppAccessibilityIDs {
    enum Chat {
        private enum Tokens {
            static let scope = "chat"
            static let timeline = "timeline"
            static let emptyState = "emptyState"
            static let errorBanner = "errorBanner"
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
            static let anchorPreviewPopover = "anchorPreviewPopover"
            static let scrollToBottomButton = "scrollToBottomButton"
            static let stepsAccordion = "stepsAccordion"
            static let interactiveOverlay = "interactiveOverlay"
            static let overlayMinimizeButton = "overlayMinimizeButton"
            static let openLiveBrowserButton = "openLiveBrowserButton"
            static let rateTurnPositiveButton = "rateTurnPositiveButton"
            static let rateTurnNegativeButton = "rateTurnNegativeButton"
            static let thinkingPill = "thinkingPill"
            static let thinkingReasoningToggle = "thinkingReasoningToggle"
            static let centeredOperationsPill = "centeredOperationsPill"
            static let errorCard = "errorCard"
            static let errorRetryButton = "errorRetryButton"
            static let errorDetailsToggle = "errorDetailsToggle"
            static let queuePausedBanner = "queuePausedBanner"
            static let resumeQueueButton = "resumeQueueButton"
            static let clearQueueButton = "clearQueueButton"
            static let queuedPromptBubble = "queuedPromptBubble"
            static let queuedPromptEditButton = "queuedPromptEditButton"
            static let queuedPromptRemoveButton = "queuedPromptRemoveButton"
            static let queuedPromptRunNowButton = "queuedPromptRunNowButton"
            static let messageStatusGlyph = "messageStatusGlyph"
            static let chatHandoffChip = "handoffChip"
            static let chatHandoffPopover = "handoffPopover"
            static let chatSquadPlanBar = "squadPlanBar"
        }

        package static let timeline = scopedID(Tokens.scope, Tokens.timeline)
        package static let emptyState = scopedID(Tokens.scope, Tokens.emptyState)
        package static let errorBanner = scopedID(Tokens.scope, Tokens.errorBanner)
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
        package static let queuePausedBanner = scopedID(Tokens.scope, Tokens.queuePausedBanner)
        package static let resumeQueueButton = scopedID(Tokens.scope, Tokens.resumeQueueButton)
        package static let clearQueueButton = scopedID(Tokens.scope, Tokens.clearQueueButton)
        package static let anchorPreviewPopover = scopedID(Tokens.scope, Tokens.anchorPreviewPopover)
        package static let scrollToBottomButton = scopedID(Tokens.scope, Tokens.scrollToBottomButton)
        package static let chatHandoffPopover = scopedID(Tokens.scope, Tokens.chatHandoffPopover)
        package static let chatSquadPlanBar = scopedID(Tokens.scope, Tokens.chatSquadPlanBar)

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

        package static func thinkingPill(_ actorCode: String) -> String {
            scopedID(Tokens.scope, Tokens.thinkingPill, item: actorCode)
        }

        package static func thinkingReasoningToggle(_ actorCode: String) -> String {
            scopedID(Tokens.scope, Tokens.thinkingReasoningToggle, item: actorCode)
        }

        package static func centeredOperationsPill(_ id: UUID) -> String {
            scopedID(Tokens.scope, Tokens.centeredOperationsPill, item: id.uuidString)
        }

        package static func errorCard(_ id: UUID) -> String {
            scopedID(Tokens.scope, Tokens.errorCard, item: id.uuidString)
        }

        package static func errorRetryButton(_ id: UUID) -> String {
            scopedID(Tokens.scope, Tokens.errorRetryButton, item: id.uuidString)
        }

        package static func errorDetailsToggle(_ id: UUID) -> String {
            scopedID(Tokens.scope, Tokens.errorDetailsToggle, item: id.uuidString)
        }

        package static func queuedPromptBubble(_ id: UUID) -> String {
            scopedID(Tokens.scope, Tokens.queuedPromptBubble, item: id.uuidString)
        }

        package static func queuedPromptEditButton(_ id: UUID) -> String {
            scopedID(Tokens.scope, Tokens.queuedPromptEditButton, item: id.uuidString)
        }

        package static func queuedPromptRemoveButton(_ id: UUID) -> String {
            scopedID(Tokens.scope, Tokens.queuedPromptRemoveButton, item: id.uuidString)
        }

        package static func queuedPromptRunNowButton(_ id: UUID) -> String {
            scopedID(Tokens.scope, Tokens.queuedPromptRunNowButton, item: id.uuidString)
        }

        package static func messageStatusGlyph(_ id: UUID) -> String {
            scopedID(Tokens.scope, Tokens.messageStatusGlyph, item: id.uuidString)
        }

        package static func chatHandoffChip(_ handoffID: String) -> String {
            scopedID(Tokens.scope, Tokens.chatHandoffChip, item: handoffID)
        }
    }
}
