// ABOUTME: FeatureSettings/Models/ModelsCatalogSectionView.swift
// ROLE: Одиночный аккордеон каталога моделей в настройках: кнопка добавления сверху и инлайн-раскрытие ModelEditorFormView.
// BOUNDARIES: Pure SwiftUI поверх SettingsStore, ModelAccordionState и DesignSystem; без прямого Keychain или EngineRuntime.
// CONTEXT: Встраивается в SettingsModalWidget для отображения каталога LLM-провайдеров и управления их параметрами.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

struct ModelsCatalogSectionView: View {
    private enum AnchorTokens {
        static let addModelFormID = "settings.models.addForm"
    }

    @Environment(SettingsStore.self) private var settingsStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    let initialEditingModelID: UUID?
    let onScrollToAnchor: (String) -> Void

    @State private var accordionState: ModelAccordionState = .collapsed
    @State private var autoStartProbeModelID: UUID?

    init(
        initialEditingModelID: UUID? = nil,
        onScrollToAnchor: @escaping (String) -> Void = { _ in }
    ) {
        self.initialEditingModelID = initialEditingModelID
        self.onScrollToAnchor = onScrollToAnchor
    }

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.md) {
            SettingsSectionHeader(
                title: AppStrings.Settings.modelsTabTitle(manager: languageManager),
                subtitle: AppStrings.Settings.modelsSubtitle(manager: languageManager)
            )

            connectedModelsSection
        }
        .onAppear {
            applyInitialEditingModel(initialEditingModelID)
        }
        .onChange(of: initialEditingModelID) { _, updatedID in
            applyInitialEditingModel(updatedID)
        }
    }

    private var connectedModelsSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            catalogHeaderRow

            if accordionState.isAddingNew {
                addModelInlineCard
                    .clipped()
                    .transition(.opacity)
            }

            if settingsStore.models.isEmpty {
                if !accordionState.isAddingNew {
                    DSSurfaceCard(padding: DSSpacing.md) {
                        Text(AppStrings.Settings.modelsEmpty(manager: languageManager))
                            .font(DSTypography.caption)
                            .foregroundStyle(theme.textMuted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: DSSpacing.xs) {
                    ForEach(settingsStore.models) { model in
                        modelAccordionCard(for: model)
                    }
                }
            }
        }
    }

    private var catalogHeaderRow: some View {
        HStack(alignment: .center, spacing: DSSpacing.sm) {
            Text(AppStrings.Settings.modelsSectionCatalog(manager: languageManager))
                .font(DSTypography.cardTitle)
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: 0)

            Button {
                withAnimation(DSAnimation.panelSpring) {
                    accordionState.toggleAddNew()
                }
            } label: {
                DSButtonLabel(
                    AppStrings.Settings.modelsAddButton(manager: languageManager),
                    leadingSymbol: AppSymbols.plus
                )
            }
            .buttonStyle(.ds(.pill(
                tone: accordionState.isAddingNew ? .accent : .neutral,
                size: .m,
                behavior: DSButtonBehavior(isActive: accordionState.isAddingNew)
            )))
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityIdentifier(AppAccessibilityIDs.Settings.addModelButton)
        }
    }

    private var addModelInlineCard: some View {
        DSSurfaceCard {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                Text(AppStrings.Settings.modelsInlineAddTitle(manager: languageManager))
                    .font(DSTypography.cardTitle)
                    .foregroundStyle(theme.textPrimary)

                ModelEditorFormView(
                    existingModel: nil,
                    onCancel: collapseAccordion,
                    onSaved: collapseAccordion
                )
                .id(AnchorTokens.addModelFormID)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.Settings.addModelInlineCard)
    }

    private func modelAccordionCard(for model: LLMModelDescriptor) -> some View {
        let hasKey = settingsStore.configuredAPIKeyModelIDs.contains(model.id)
        let isEditing = accordionState.isEditing(model.id)

        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: DSSpacing.sm) {
                modelSummaryColumn(for: model, hasKey: hasKey, isEditing: isEditing)
                modelActionsRow(for: model, isEditing: isEditing)
            }
            .padding(.horizontal, DSSpacing.md)
            .padding(.vertical, DSSpacing.sm)

            if isEditing {
                VStack(alignment: .leading, spacing: 0) {
                    DSDivider()

                    ModelEditorFormView(
                        existingModel: model,
                        autoStartProbe: autoStartProbeModelID == model.id,
                        onProbeAutoStarted: {
                            if autoStartProbeModelID == model.id {
                                autoStartProbeModelID = nil
                            }
                        },
                        onCancel: collapseAccordion,
                        onSaved: collapseAccordion
                    )
                    .id(model.id)
                    .padding(DSSpacing.md)
                }
                .clipped()
                .transition(.opacity)
            }
        }
        .settingsSelectableCard(isSelected: isEditing)
        .accessibilityElement(children: .contain)
        .optionalAccessibilityIdentifier(AppAccessibilityIDs.Settings.modelRow(model.id))
        .id(model.id.uuidString)
    }

    private func modelSummaryColumn(
        for model: LLMModelDescriptor,
        hasKey: Bool,
        isEditing: Bool
    ) -> some View {
        let metadataSummary = isEditing
            ? nil
            : ModelTelemetrySummaryFormatter.collapsedRowSummary(for: model.telemetryMetadata)

        return VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            HStack(spacing: DSSpacing.xs) {
                DSBadge(
                    text: AppStrings.cognitiveNodeTitle(model.recommendedTag, manager: languageManager),
                    systemImage: AppSymbols.cognitiveNodeSymbol(for: model.recommendedTag),
                    tone: .cognitiveNodeTone(for: model.recommendedTag)
                )

                Text(model.title)
                    .font(DSTypography.callout.weight(.medium))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                if model.isDefault {
                    DSBadge(
                        text: AppStrings.Settings.modelsDefaultBadge(manager: languageManager),
                        tone: .accent
                    )
                }

                DSBadge(
                    text: hasKey
                        ? AppStrings.Settings.keychainConfiguredBadge(manager: languageManager)
                        : AppStrings.Settings.keychainMissingBadge(manager: languageManager),
                    systemImage: AppSymbols.key,
                    tone: hasKey ? .success : .warning
                )

                readinessBadge(for: model)
            }

            Text("\(model.provider) • \(model.modelIdentifier)")
                .font(DSTypography.monoCaption)
                .foregroundStyle(theme.textSecondary)
                .lineLimit(1)
                .truncationMode(.middle)

            if let metadataSummary {
                Text(metadataSummary)
                    .font(DSTypography.monoCaption)
                    .foregroundStyle(theme.textMuted)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
    }

    private func readinessBadge(for model: LLMModelDescriptor) -> DSBadge {
        guard let passport = ModelReadinessProjection.validPassport(for: model) else {
            return DSBadge(
                text: AppStrings.Settings.readinessCatalogNotVerified(manager: languageManager),
                systemImage: AppSymbols.infoOutline,
                tone: .neutral,
                accessibilityID: AppAccessibilityIDs.Settings.modelReadinessBadge(model.id)
            )
        }
        switch passport.status {
        case .passed:
            let label = if let averageLatencyMs = passport.averageLatencyMs {
                AppStrings.Settings.readinessCatalogVerifiedLatency(averageLatencyMs, manager: languageManager)
            } else {
                AppStrings.Settings.readinessCatalogVerified(manager: languageManager)
            }
            return DSBadge(
                text: label,
                systemImage: AppSymbols.statusSuccess,
                tone: .success,
                accessibilityID: AppAccessibilityIDs.Settings.modelReadinessBadge(model.id)
            )
        case .warning:
            return DSBadge(
                text: AppStrings.Settings.readinessCatalogWarning(manager: languageManager),
                systemImage: AppSymbols.statusWarning,
                tone: .warning,
                accessibilityID: AppAccessibilityIDs.Settings.modelReadinessBadge(model.id)
            )
        case .failed:
            return DSBadge(
                text: AppStrings.Settings.readinessCatalogFailed(manager: languageManager),
                systemImage: AppSymbols.statusError,
                tone: .danger,
                accessibilityID: AppAccessibilityIDs.Settings.modelReadinessBadge(model.id)
            )
        }
    }

    private func modelActionsRow(for model: LLMModelDescriptor, isEditing: Bool) -> some View {
        HStack(spacing: DSSpacing.xs) {
            verifyModelButton(for: model)
            editModelButton(for: model, isEditing: isEditing)
            if !model.isDefault {
                setDefaultModelButton(for: model)
            }
            deleteModelButton(for: model)
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func verifyModelButton(for model: LLMModelDescriptor) -> some View {
        Button {
            withAnimation(DSAnimation.panelSpring) {
                accordionState = .editing(model.id)
                autoStartProbeModelID = model.id
            }
            onScrollToAnchor(model.id.uuidString)
        } label: {
            DSButtonLabel(leadingSymbol: AppSymbols.verifyShield)
        }
        .buttonStyle(.ds(.bare(
            tone: .accent,
            size: .m,
            behavior: DSButtonBehavior(
                tooltip: AppStrings.Settings.readinessVerifyTooltip(manager: languageManager)
            )
        )))
        .accessibilityIdentifier(AppAccessibilityIDs.Settings.verifyModelButton(model.id))
    }

    private func editModelButton(for model: LLMModelDescriptor, isEditing: Bool) -> some View {
        Button {
            withAnimation(DSAnimation.panelSpring) {
                accordionState.toggleEditing(model.id)
            }
        } label: {
            DSButtonLabel(leadingSymbol: AppSymbols.pencil)
        }
        .buttonStyle(.ds(.bare(
            tone: isEditing ? .accent : .neutral,
            size: .m,
            behavior: DSButtonBehavior(
                isActive: isEditing,
                tooltip: AppStrings.Settings.modelEditButton(manager: languageManager)
            )
        )))
        .accessibilityIdentifier(AppAccessibilityIDs.Settings.editModelButton(model.id))
    }

    private func setDefaultModelButton(for model: LLMModelDescriptor) -> some View {
        Button {
            var updated = model
            updated.isDefault = true
            updated.updatedAt = Date()
            Task { await settingsStore.upsertModel(updated) }
        } label: {
            DSButtonLabel(leadingSymbol: AppSymbols.checkmark)
        }
        .buttonStyle(.ds(.bare(
            tone: .neutral,
            size: .m,
            behavior: DSButtonBehavior(
                tooltip: AppStrings.Settings.modelsSetDefaultTooltip(manager: languageManager)
            )
        )))
        .accessibilityIdentifier(AppAccessibilityIDs.Settings.setDefaultModelButton(model.id))
    }

    private func deleteModelButton(for model: LLMModelDescriptor) -> some View {
        Button {
            if accordionState.isEditing(model.id) {
                collapseAccordion()
            }
            Task { await settingsStore.deleteModel(id: model.id) }
        } label: {
            DSButtonLabel(leadingSymbol: AppSymbols.trash)
        }
        .buttonStyle(.ds(.bare(
            tone: .danger,
            size: .m,
            behavior: DSButtonBehavior(
                tooltip: AppStrings.Settings.modelsDeleteTooltip(manager: languageManager)
            )
        )))
        .accessibilityIdentifier(AppAccessibilityIDs.Settings.deleteModelButton(model.id))
    }

    private func collapseAccordion() {
        autoStartProbeModelID = nil
        withAnimation(DSAnimation.panelSpring) {
            accordionState = .collapsed
        }
    }

    private func applyInitialEditingModel(_ modelID: UUID?) {
        guard let modelID,
              let matched = settingsStore.models.first(where: { $0.id == modelID }) else {
            return
        }
        withAnimation(DSAnimation.panelSpring) {
            accordionState = .editing(matched.id)
        }
        onScrollToAnchor(matched.id.uuidString)
    }
}
