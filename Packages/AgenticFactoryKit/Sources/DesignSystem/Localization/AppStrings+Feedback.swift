// ABOUTME: DesignSystem/Localization/AppStrings+Feedback.swift
// ROLE: Типизированные EN/RU строки локализации для кнопки обратной связи, меню Справка и модальной формы отправки.
// BOUNDARIES: Чистые обёртки над AppStrings.tr (Bundle.module); без бизнес-логики и сетевых вызовов.
// CONTEXT: Обеспечивает Zero-Hardcode копирайт подсистемы обратной связи MCP COOP.

package import Domain
import Foundation

package extension AppStrings {
    private enum FeedbackKeys {
        static let toolbarTitle = "feedback.toolbar.title"
        static let toolbarTooltip = "feedback.toolbar.tooltip"
        static let menuSendFeedback = "feedback.menu.sendFeedback"
        static let modalTitle = "feedback.modal.title"
        static let modalSubtitle = "feedback.modal.subtitle"
        static let categoryLabel = "feedback.category.label"
        static let categoryBug = "feedback.category.bug"
        static let categoryFeature = "feedback.category.feature"
        static let categoryUX = "feedback.category.ux"
        static let messageLabel = "feedback.message.label"
        static let messagePlaceholder = "feedback.message.placeholder"
        static let contactLabel = "feedback.contact.label"
        static let contactPlaceholder = "feedback.contact.placeholder"
        static let screenshotLabel = "feedback.screenshot.label"
        static let screenshotChooseAction = "feedback.screenshot.chooseAction"
        static let screenshotPasteAction = "feedback.screenshot.pasteAction"
        static let screenshotRemoveTooltip = "feedback.screenshot.removeTooltip"
        static let diagnosticsToggle = "feedback.diagnostics.toggle"
        static let cancelAction = "feedback.action.cancel"
        static let submitAction = "feedback.action.submit"
        static let submittingAction = "feedback.action.submitting"
        static let doneAction = "feedback.action.done"
        static let successTitle = "feedback.success.title"
        static let successSubtitle = "feedback.success.subtitle"
        static let errorEmptyMessage = "feedback.error.emptyMessage"
        static let errorMessageTooLongFormat = "feedback.error.messageTooLongFormat"
        static let errorScreenshotTooLarge = "feedback.error.screenshotTooLarge"
        static let errorUnsupportedImage = "feedback.error.unsupportedImage"
        static let errorClipboardEmpty = "feedback.error.clipboardEmpty"
        static let errorEndpointNotConfigured = "feedback.error.endpointNotConfigured"
        static let errorRateLimited = "feedback.error.rateLimited"
        static let errorServerRejectedFormat = "feedback.error.serverRejectedFormat"
        static let errorNetworkUnavailable = "feedback.error.networkUnavailable"
    }

    /// Локализованные строки формы обратной связи и связанных ошибок.
    enum Feedback {
        package static func toolbarTitle(manager: LanguageManager? = nil) -> String {
            tr(FeedbackKeys.toolbarTitle, manager: manager)
        }

        package static func toolbarTooltip(manager: LanguageManager? = nil) -> String {
            tr(FeedbackKeys.toolbarTooltip, manager: manager)
        }

        package static func menuSendFeedback(manager: LanguageManager? = nil) -> String {
            tr(FeedbackKeys.menuSendFeedback, manager: manager)
        }

        package static func modalTitle(manager: LanguageManager? = nil) -> String {
            tr(FeedbackKeys.modalTitle, manager: manager)
        }

        package static func modalSubtitle(manager: LanguageManager? = nil) -> String {
            tr(FeedbackKeys.modalSubtitle, manager: manager)
        }

        package static func categoryLabel(manager: LanguageManager? = nil) -> String {
            tr(FeedbackKeys.categoryLabel, manager: manager)
        }

        package static func categoryTitle(
            _ category: FeedbackCategory,
            manager: LanguageManager? = nil
        ) -> String {
            switch category {
            case .bug:
                tr(FeedbackKeys.categoryBug, manager: manager)
            case .feature:
                tr(FeedbackKeys.categoryFeature, manager: manager)
            case .ux:
                tr(FeedbackKeys.categoryUX, manager: manager)
            }
        }

        package static func messageLabel(manager: LanguageManager? = nil) -> String {
            tr(FeedbackKeys.messageLabel, manager: manager)
        }

        package static func messagePlaceholder(manager: LanguageManager? = nil) -> String {
            tr(FeedbackKeys.messagePlaceholder, manager: manager)
        }

        package static func contactLabel(manager: LanguageManager? = nil) -> String {
            tr(FeedbackKeys.contactLabel, manager: manager)
        }

        package static func contactPlaceholder(manager: LanguageManager? = nil) -> String {
            tr(FeedbackKeys.contactPlaceholder, manager: manager)
        }

        package static func screenshotLabel(manager: LanguageManager? = nil) -> String {
            tr(FeedbackKeys.screenshotLabel, manager: manager)
        }

        package static func screenshotChooseAction(manager: LanguageManager? = nil) -> String {
            tr(FeedbackKeys.screenshotChooseAction, manager: manager)
        }

        package static func screenshotPasteAction(manager: LanguageManager? = nil) -> String {
            tr(FeedbackKeys.screenshotPasteAction, manager: manager)
        }

        package static func screenshotRemoveTooltip(manager: LanguageManager? = nil) -> String {
            tr(FeedbackKeys.screenshotRemoveTooltip, manager: manager)
        }

        package static func diagnosticsToggle(manager: LanguageManager? = nil) -> String {
            tr(FeedbackKeys.diagnosticsToggle, manager: manager)
        }

        package static func cancelAction(manager: LanguageManager? = nil) -> String {
            tr(FeedbackKeys.cancelAction, manager: manager)
        }

        package static func submitAction(manager: LanguageManager? = nil) -> String {
            tr(FeedbackKeys.submitAction, manager: manager)
        }

        package static func submittingAction(manager: LanguageManager? = nil) -> String {
            tr(FeedbackKeys.submittingAction, manager: manager)
        }

        package static func doneAction(manager: LanguageManager? = nil) -> String {
            tr(FeedbackKeys.doneAction, manager: manager)
        }

        package static func successTitle(manager: LanguageManager? = nil) -> String {
            tr(FeedbackKeys.successTitle, manager: manager)
        }

        package static func successSubtitle(manager: LanguageManager? = nil) -> String {
            tr(FeedbackKeys.successSubtitle, manager: manager)
        }

        package static func errorMessage(
            for error: FeedbackSubmissionError,
            manager: LanguageManager? = nil
        ) -> String {
            switch error {
            case .emptyMessage:
                tr(FeedbackKeys.errorEmptyMessage, manager: manager)
            case .messageTooLong:
                trFormat(
                    FeedbackKeys.errorMessageTooLongFormat,
                    manager: manager,
                    FeedbackLimits.maxMessageLength
                )
            case .screenshotTooLarge:
                tr(FeedbackKeys.errorScreenshotTooLarge, manager: manager)
            case .unsupportedImageFormat:
                tr(FeedbackKeys.errorUnsupportedImage, manager: manager)
            case .clipboardHasNoImage:
                tr(FeedbackKeys.errorClipboardEmpty, manager: manager)
            case .endpointNotConfigured:
                tr(FeedbackKeys.errorEndpointNotConfigured, manager: manager)
            case .rateLimited:
                tr(FeedbackKeys.errorRateLimited, manager: manager)
            case let .serverRejected(statusCode):
                trFormat(FeedbackKeys.errorServerRejectedFormat, manager: manager, statusCode)
            case .networkUnavailable:
                tr(FeedbackKeys.errorNetworkUnavailable, manager: manager)
            }
        }
    }
}
