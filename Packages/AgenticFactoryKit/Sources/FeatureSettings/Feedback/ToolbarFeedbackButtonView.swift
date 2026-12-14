// ABOUTME: FeatureSettings/Feedback/ToolbarFeedbackButtonView.swift
// ROLE: Акцентная пилюля в правом верхнем тулбаре с иконкой и текстом для открытия нативной формы обратной связи.
// BOUNDARIES: Pure SwiftUI поверх ModalRouter и DesignSystem; без импортов AppKit, PlatformServices и Engine*.
// CONTEXT: Обеспечивает заметную постоянную точку входа для отправки отзывов из верхней панели приложения.

package import SwiftUI
import DesignSystem
import PresentationState

/// Акцентная пилюля открытия модальной формы обратной связи в правом слоте `WorkbenchHeaderBar`.
package struct ToolbarFeedbackButtonView: View {
    @Environment(ModalRouter.self) private var modalRouter
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    package init() {}

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    package var body: some View {
        let tooltip = AppStrings.Feedback.toolbarTooltip(manager: languageManager)
        Button {
            modalRouter.present(.feedback)
        } label: {
            DSButtonLabel(
                AppStrings.Feedback.toolbarTitle(manager: languageManager),
                leadingSymbol: AppSymbols.feedback
            )
        }
        .buttonStyle(.ds(.pill(
            tone: .accent,
            size: .s,
            behavior: DSButtonBehavior(tooltip: tooltip)
        )))
        .accessibilityLabel(tooltip)
        .accessibilityIdentifier(AppAccessibilityIDs.Shell.headerFeedbackButton)
    }
}
