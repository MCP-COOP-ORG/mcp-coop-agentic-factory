// ABOUTME: FeatureSettings/Editors/ModelMetadataEditorSectionView.swift
// ROLE: Сворачиваемая опциональная секция редактирования квот (RPM/TPM/RPD), контекста и тарифов $/1M модели LLM.
// BOUNDARIES: Pure SwiftUI поверх DesignSystem и PresentationState; пустые поля равны nil и не блокируют сохранение.
// CONTEXT: Встраивается в ModelEditorFormView без раздувания основного тела формы настроек моделей.

import DesignSystem
import PresentationState
import SwiftUI

/// Сворачиваемая опциональная секция параметров квот, контекстного окна и тарифов `$/1M`.
struct ModelMetadataEditorSectionView: View {
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    @Binding var draft: ModelTelemetryFormDraft
    @Binding var isExpanded: Bool

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var collapsedSummary: String? {
        ModelTelemetrySummaryFormatter.collapsedRowSummary(for: draft.buildMetadata())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            disclosureHeaderButton

            if isExpanded {
                expandedContent
                    .clipped()
                    .transition(.opacity)
            }
        }
        .padding(DSSpacing.md)
        .background(
            RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                .fill(theme.surfaceContent)
        )
        .clipShape(RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                .strokeBorder(
                    draft.isValid ? theme.borderSubtle : theme.toneColor(for: .danger),
                    lineWidth: DSStroke.subtle
                )
        )
    }

    private var disclosureHeaderButton: some View {
        Button {
            withAnimation(DSAnimation.panelSpring) {
                isExpanded.toggle()
            }
        } label: {
            HStack(spacing: DSSpacing.xs) {
                Image(systemName: isExpanded ? AppSymbols.chevronDown : AppSymbols.chevronRight)
                    .font(DSTypography.microBadge)
                    .foregroundStyle(theme.textMuted)

                Text(AppStrings.Settings.modelAdvancedSectionTitle(manager: languageManager))
                    .font(DSTypography.captionMedium)
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: DSSpacing.xs)

                if !draft.isValid {
                    Image(systemName: AppSymbols.statusError)
                        .font(DSTypography.caption)
                        .foregroundStyle(theme.toneColor(for: .danger))
                } else if !isExpanded, let collapsedSummary {
                    DSBadge(text: collapsedSummary, tone: .neutral, isMonospaced: true)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .pointingHandCursor()
        .accessibilityIdentifier(AppAccessibilityIDs.Settings.modelAdvancedSectionToggle)
    }

    private var expandedContent: some View {
        VStack(alignment: .leading, spacing: DSSpacing.md) {
            DSDivider()
            quotasGridSection
            contextWindowField
            pricingGridSection

            if !draft.isValid {
                Text(AppStrings.Settings.modelMetadataValidationError(manager: languageManager))
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.toneColor(for: .danger))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var quotasGridSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            Text(AppStrings.Settings.modelQuotasLabel(manager: languageManager))
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textSecondary)

            HStack(alignment: .top, spacing: DSSpacing.sm) {
                quotaField(
                    label: AppStrings.Settings.modelFieldRPM(manager: languageManager),
                    placeholder: AppStrings.Settings.modelFieldRPMPlaceholder(manager: languageManager),
                    text: $draft.rpmText,
                    accessibilityID: AppAccessibilityIDs.Settings.modelRPMField
                )
                quotaField(
                    label: AppStrings.Settings.modelFieldTPM(manager: languageManager),
                    placeholder: AppStrings.Settings.modelFieldTPMPlaceholder(manager: languageManager),
                    text: $draft.tpmText,
                    accessibilityID: AppAccessibilityIDs.Settings.modelTPMField
                )
                quotaField(
                    label: AppStrings.Settings.modelFieldRPD(manager: languageManager),
                    placeholder: AppStrings.Settings.modelFieldRPDPlaceholder(manager: languageManager),
                    text: $draft.rpdText,
                    accessibilityID: AppAccessibilityIDs.Settings.modelRPDField
                )
            }
        }
    }

    private var contextWindowField: some View {
        EditorFieldRow(label: AppStrings.Settings.modelFieldContextWindow(manager: languageManager)) {
            DSTextField(
                placeholder: AppStrings.Settings.modelFieldContextWindowPlaceholder(manager: languageManager),
                text: $draft.contextWindowText,
                accessibilityID: AppAccessibilityIDs.Settings.modelContextWindowField
            )
        }
    }

    private var pricingGridSection: some View {
        let placeholder = AppStrings.Settings.modelFieldPricePlaceholder(manager: languageManager)
        return VStack(alignment: .leading, spacing: DSSpacing.xs) {
            Text(AppStrings.Settings.modelPricingLabel(manager: languageManager))
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textSecondary)

            VStack(spacing: DSSpacing.sm) {
                HStack(alignment: .top, spacing: DSSpacing.sm) {
                    quotaField(
                        label: AppStrings.Settings.modelFieldPriceInput(manager: languageManager),
                        placeholder: placeholder,
                        text: $draft.inputPriceText,
                        accessibilityID: AppAccessibilityIDs.Settings.modelPriceInputField
                    )
                    quotaField(
                        label: AppStrings.Settings.modelFieldPriceOutput(manager: languageManager),
                        placeholder: placeholder,
                        text: $draft.outputPriceText,
                        accessibilityID: AppAccessibilityIDs.Settings.modelPriceOutputField
                    )
                }

                HStack(alignment: .top, spacing: DSSpacing.sm) {
                    quotaField(
                        label: AppStrings.Settings.modelFieldPriceCacheRead(manager: languageManager),
                        placeholder: placeholder,
                        text: $draft.cacheReadPriceText,
                        accessibilityID: AppAccessibilityIDs.Settings.modelPriceCacheReadField
                    )
                    quotaField(
                        label: AppStrings.Settings.modelFieldPriceCacheWrite(manager: languageManager),
                        placeholder: placeholder,
                        text: $draft.cacheWritePriceText,
                        accessibilityID: AppAccessibilityIDs.Settings.modelPriceCacheWriteField
                    )
                }
            }
        }
    }

    private func quotaField(
        label: String,
        placeholder: String,
        text: Binding<String>,
        accessibilityID: String
    ) -> some View {
        EditorFieldRow(label: label) {
            DSTextField(
                placeholder: placeholder,
                text: text,
                accessibilityID: accessibilityID
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
