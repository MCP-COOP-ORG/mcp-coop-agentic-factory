// ABOUTME: FeatureSettings/Feedback/FeedbackModalSheetView.swift
// ROLE: Нативная модальная форма отправки обратной связи с категориями, скриншотом и прозрачной диагностикой.
// BOUNDARIES: Pure SwiftUI поверх SettingsStore.feedbackPort, ModalRouter и DesignSystem; без AppKit и сети.
// CONTEXT: Презентуется через ModalRouter (.feedback) из тулбара и системного меню Справка.

package import SwiftUI
import DesignSystem
import Domain
import PresentationState

private enum FeedbackModalLayoutTokens {
    static let editorHeight: CGFloat = 132
    static let successIconSize: CGFloat = 32
    static let counterWarningRatio: Double = 0.9
    static let counterWarningThreshold = Int(Double(FeedbackLimits.maxMessageLength) * counterWarningRatio)
}

/// Модальная форма отправки отзывов `MCP COOP` (категория, текст, скриншот, контакт и диагностика).
package struct FeedbackModalSheetView: View {
    @Environment(SettingsStore.self) private var settingsStore
    @Environment(ModalRouter.self) private var modalRouter
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    @State private var category: FeedbackCategory = .bug
    @State private var message: String = ""
    @State private var contact: String = ""
    @State private var includeDiagnostics: Bool = true
    @State private var diagnostics: FeedbackDiagnostics?
    @State private var screenshot: FeedbackScreenshot?
    @State private var isSubmitting: Bool = false
    @State private var isSubmitted: Bool = false
    @State private var errorMessage: String?

    package init() {}

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var trimmedMessageCount: Int {
        message.trimmingCharacters(in: .whitespacesAndNewlines).count
    }

    private var canSubmit: Bool {
        !isSubmitting && trimmedMessageCount > 0 && trimmedMessageCount <= FeedbackLimits.maxMessageLength
    }

    private var categorySegmentItems: [DSSegmentItem<FeedbackCategory>] {
        FeedbackCategory.allCases.map { item in
            DSSegmentItem(
                id: item,
                title: AppStrings.Feedback.categoryTitle(item, manager: languageManager),
                systemImage: symbol(for: item)
            )
        }
    }

    package var body: some View {
        DSModalFrame(
            title: AppStrings.Feedback.modalTitle(manager: languageManager),
            systemImage: AppSymbols.feedback,
            configuration: DSModalConfiguration(size: .medium, placement: .center, scrollsContent: false),
            onClose: {
                modalRouter.dismissSheet()
            }
        ) {
            if isSubmitted {
                successBody
            } else {
                formBody
            }
        }
        .accessibilityElement(children: .contain)
        .optionalAccessibilityIdentifier(AppAccessibilityIDs.Feedback.modal)
        .onAppear {
            if diagnostics == nil {
                diagnostics = settingsStore.feedbackPort.collectDiagnostics()
            }
            if contact.isEmpty {
                contact = settingsStore.feedbackPort.loadSavedContact()
            }
        }
    }

    // MARK: - Основная форма

    private var formBody: some View {
        VStack(alignment: .leading, spacing: DSSpacing.md) {
            Text(AppStrings.Feedback.modalSubtitle(manager: languageManager))
                .font(DSTypography.caption)
                .foregroundStyle(theme.textSecondary)

            categorySection
            messageSection
            screenshotSection
            contactSection
            diagnosticsSection

            if let errorMessage {
                DSBanner(
                    tone: .danger,
                    title: AppStrings.Settings.errorBannerTitle(manager: languageManager),
                    message: errorMessage,
                    dismissTooltip: AppStrings.Modal.bannerDismissTooltip(manager: languageManager),
                    onDismiss: {
                        self.errorMessage = nil
                    }
                )
            }

            DSDivider()
            footerActions
        }
        .padding(DSSpacing.lg)
    }

    private var categorySection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            fieldLabel(AppStrings.Feedback.categoryLabel(manager: languageManager))

            DSSegmentedControl(
                items: categorySegmentItems,
                selection: $category,
                size: .regular,
                accessibilityID: AppAccessibilityIDs.Feedback.categoryPicker
            )
        }
    }

    private var messageSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            HStack {
                fieldLabel(AppStrings.Feedback.messageLabel(manager: languageManager))
                Spacer(minLength: 0)
                Text("\(trimmedMessageCount) / \(FeedbackLimits.maxMessageLength)")
                    .font(DSTypography.monoCaption)
                    .foregroundStyle(
                        trimmedMessageCount > FeedbackModalLayoutTokens.counterWarningThreshold
                            ? theme.statusWarning
                            : theme.textMuted
                    )
            }

            ZStack(alignment: .topLeading) {
                TextEditor(text: $message)
                    .font(DSTypography.body)
                    .foregroundStyle(theme.textPrimary)
                    .scrollContentBackground(.hidden)
                    .padding(DSSpacing.xs)
                    .frame(height: FeedbackModalLayoutTokens.editorHeight)
                    .accessibilityIdentifier(AppAccessibilityIDs.Feedback.messageEditor)

                if message.isEmpty {
                    Text(AppStrings.Feedback.messagePlaceholder(manager: languageManager))
                        .font(DSTypography.body)
                        .foregroundStyle(theme.textMuted)
                        .padding(DSSpacing.sm)
                        .allowsHitTesting(false)
                }
            }
            .background(
                RoundedRectangle(cornerRadius: DSRadius.sm, style: .continuous)
                    .fill(theme.surfaceInput)
            )
            .overlay(
                RoundedRectangle(cornerRadius: DSRadius.sm, style: .continuous)
                    .strokeBorder(theme.borderSubtle, lineWidth: DSStroke.subtle)
            )
        }
    }

    private var screenshotSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            fieldLabel(AppStrings.Feedback.screenshotLabel(manager: languageManager))

            if let screenshot {
                attachedScreenshotRow(screenshot)
            } else {
                HStack(spacing: DSSpacing.xs) {
                    Button {
                        handlePickScreenshot()
                    } label: {
                        DSButtonLabel(
                            AppStrings.Feedback.screenshotChooseAction(manager: languageManager),
                            leadingSymbol: AppSymbols.photo
                        )
                    }
                    .buttonStyle(.ds(.pill(tone: .neutral, size: .s)))
                    .accessibilityIdentifier(AppAccessibilityIDs.Feedback.attachScreenshotButton)

                    Button {
                        handlePasteScreenshot()
                    } label: {
                        DSButtonLabel(
                            AppStrings.Feedback.screenshotPasteAction(manager: languageManager),
                            leadingSymbol: AppSymbols.pasteClipboard
                        )
                    }
                    .buttonStyle(.ds(.pill(tone: .neutral, size: .s)))
                    .accessibilityIdentifier(AppAccessibilityIDs.Feedback.pasteScreenshotButton)

                    Spacer(minLength: 0)
                }
            }
        }
    }

    private func attachedScreenshotRow(_ item: FeedbackScreenshot) -> some View {
        DSSurfaceCard(padding: DSSpacing.sm) {
            HStack(spacing: DSSpacing.sm) {
                Image(systemName: AppSymbols.photo)
                    .foregroundStyle(theme.accentPrimary)

                VStack(alignment: .leading, spacing: DSSpacing.xxs) {
                    Text(item.filename)
                        .font(DSTypography.caption)
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Text(ByteCountFormatter.string(fromByteCount: Int64(item.byteCount), countStyle: .file))
                        .font(DSTypography.monoCaption)
                        .foregroundStyle(theme.textMuted)
                }

                Spacer(minLength: 0)

                Button {
                    screenshot = nil
                } label: {
                    DSButtonLabel(leadingSymbol: AppSymbols.trash)
                }
                .buttonStyle(.ds(.bare(
                    tone: .danger,
                    size: .s,
                    behavior: DSButtonBehavior(
                        tooltip: AppStrings.Feedback.screenshotRemoveTooltip(manager: languageManager)
                    )
                )))
                .accessibilityIdentifier(AppAccessibilityIDs.Feedback.removeScreenshotButton)
            }
        }
    }

    private var contactSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            fieldLabel(AppStrings.Feedback.contactLabel(manager: languageManager))

            DSTextField(
                placeholder: AppStrings.Feedback.contactPlaceholder(manager: languageManager),
                text: $contact,
                accessibilityID: AppAccessibilityIDs.Feedback.contactField
            )
        }
    }

    private var diagnosticsSection: some View {
        DSToggle(
            title: AppStrings.Feedback.diagnosticsToggle(manager: languageManager),
            subtitle: includeDiagnostics ? diagnostics?.compactSummary : nil,
            isOn: $includeDiagnostics,
            accessibilityID: AppAccessibilityIDs.Feedback.diagnosticsToggle
        )
    }

    private var footerActions: some View {
        HStack(spacing: DSSpacing.sm) {
            Spacer(minLength: 0)

            Button {
                modalRouter.dismissSheet()
            } label: {
                DSButtonLabel(AppStrings.Feedback.cancelAction(manager: languageManager))
            }
            .buttonStyle(.ds(.pill(tone: .neutral, size: .m)))
            .disabled(isSubmitting)

            Button {
                Task { await submitFeedback() }
            } label: {
                HStack(spacing: DSSpacing.xs) {
                    if isSubmitting {
                        DSActivityRing(
                            isActive: true,
                            tone: .accent,
                            size: DSActivityRing.SizeTokens.compact
                        )
                    }
                    DSButtonLabel(
                        isSubmitting
                            ? AppStrings.Feedback.submittingAction(manager: languageManager)
                            : AppStrings.Feedback.submitAction(manager: languageManager),
                        leadingSymbol: isSubmitting ? nil : AppSymbols.send
                    )
                }
            }
            .buttonStyle(.ds(.pill(tone: .accent, size: .m)))
            .disabled(!canSubmit)
            .accessibilityIdentifier(AppAccessibilityIDs.Feedback.submitButton)
        }
    }

    // MARK: - Экран успешной отправки

    private var successBody: some View {
        VStack(spacing: DSSpacing.md) {
            Image(systemName: AppSymbols.statusSuccess)
                .font(.system(size: FeedbackModalLayoutTokens.successIconSize))
                .foregroundStyle(theme.statusSuccess)

            Text(AppStrings.Feedback.successTitle(manager: languageManager))
                .font(DSTypography.cardTitle)
                .foregroundStyle(theme.textPrimary)

            Text(AppStrings.Feedback.successSubtitle(manager: languageManager))
                .font(DSTypography.body)
                .foregroundStyle(theme.textSecondary)
                .multilineTextAlignment(.center)

            Button {
                modalRouter.dismissSheet()
            } label: {
                DSButtonLabel(AppStrings.Feedback.doneAction(manager: languageManager))
            }
            .buttonStyle(.ds(.pill(tone: .accent, size: .m)))
            .padding(.top, DSSpacing.xs)
        }
        .frame(maxWidth: .infinity)
        .padding(DSSpacing.xl)
    }

    // MARK: - Действия и хелперы

    private func fieldLabel(_ text: String) -> some View {
        Text(text)
            .font(DSTypography.caption)
            .foregroundStyle(theme.textSecondary)
    }

    private func symbol(for category: FeedbackCategory) -> String {
        switch category {
        case .bug: AppSymbols.feedbackBug
        case .feature: AppSymbols.sparkles
        case .ux: AppSymbols.sliders
        }
    }

    private func handlePickScreenshot() {
        errorMessage = nil
        guard let result = settingsStore.feedbackPort.pickScreenshot() else { return }
        applyScreenshotResult(result)
    }

    private func handlePasteScreenshot() {
        errorMessage = nil
        applyScreenshotResult(settingsStore.feedbackPort.pasteScreenshot())
    }

    private func applyScreenshotResult(_ result: Result<FeedbackScreenshot, FeedbackSubmissionError>) {
        switch result {
        case let .success(attached):
            screenshot = attached
            errorMessage = nil
        case let .failure(error):
            errorMessage = AppStrings.Feedback.errorMessage(for: error, manager: languageManager)
        }
    }

    private func submitFeedback() async {
        isSubmitting = true
        errorMessage = nil
        defer { isSubmitting = false }

        let trimmedContact = contact.trimmingCharacters(in: .whitespacesAndNewlines)
        settingsStore.feedbackPort.saveContact(trimmedContact)

        let draft = FeedbackDraft(
            category: category,
            message: message,
            contact: trimmedContact,
            includeDiagnostics: includeDiagnostics,
            diagnostics: diagnostics,
            screenshot: screenshot
        )

        do {
            try await settingsStore.feedbackPort.submit(draft)
            isSubmitted = true
        } catch {
            errorMessage = AppStrings.Feedback.errorMessage(for: error, manager: languageManager)
        }
    }
}
