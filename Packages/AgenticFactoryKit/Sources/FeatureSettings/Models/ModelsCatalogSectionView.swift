// ABOUTME: FeatureSettings/Models/ModelsCatalogSectionView.swift
// ROLE: Раздел Models единого окна настроек: список подключённых моделей и инлайн-форма редактирования ModelEditorFormView.
// BOUNDARIES: Pure SwiftUI поверх SettingsStore и DesignSystem; без прямого Keychain или EngineRuntime.
// CONTEXT: Модуль FeatureSettings (Models) пакета AgenticFactoryKit.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

struct ModelsCatalogSectionView: View {
    private enum AnchorTokens {
        static let modelFormID = "settings.models.inlineForm"
    }

    @Environment(SettingsStore.self) private var settingsStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    let initialEditingModelID: UUID?
    let onScrollToAnchor: (String) -> Void

    @State private var editingModel: LLMModelDescriptor?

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
            inlineEditorCard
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
            Text(AppStrings.Settings.modelsSectionCatalog(manager: languageManager))
                .font(DSTypography.cardTitle)
                .foregroundStyle(theme.textPrimary)

            if settingsStore.models.isEmpty {
                DSSurfaceCard(padding: DSSpacing.md) {
                    Text(AppStrings.Settings.modelsEmpty(manager: languageManager))
                        .font(DSTypography.caption)
                        .foregroundStyle(theme.textMuted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                LazyVStack(alignment: .leading, spacing: DSSpacing.xs) {
                    ForEach(settingsStore.models) { model in
                        modelRowCard(for: model)
                    }
                }
            }
        }
    }

    private var inlineEditorCard: some View {
        DSSurfaceCard {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                Text(
                    editingModel == nil
                        ? AppStrings.Settings.modelsInlineAddTitle(manager: languageManager)
                        : AppStrings.Settings.modelsInlineEditTitle(manager: languageManager)
                )
                .font(DSTypography.cardTitle)
                .foregroundStyle(theme.textPrimary)

                ModelEditorFormView(
                    existingModel: editingModel,
                    onCancel: { editingModel = nil },
                    onSaved: { editingModel = nil }
                )
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .id(AnchorTokens.modelFormID)
    }

    private func modelRowCard(for model: LLMModelDescriptor) -> some View {
        let hasKey = settingsStore.configuredAPIKeyModelIDs.contains(model.id)
        let isEditing = editingModel?.id == model.id

        return HStack(alignment: .center, spacing: DSSpacing.sm) {
            modelSummaryColumn(for: model, hasKey: hasKey)
            modelActionsRow(for: model)
        }
        .padding(.horizontal, DSSpacing.md)
        .padding(.vertical, DSSpacing.sm)
        .settingsSelectableCard(isSelected: isEditing)
        .optionalAccessibilityIdentifier(AppAccessibilityIDs.Settings.modelRow(model.id))
    }

    private func modelSummaryColumn(for model: LLMModelDescriptor, hasKey: Bool) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            HStack(spacing: DSSpacing.xs) {
                DSBadge(
                    text: model.recommendedTag.bracketedBadge,
                    tone: tagTone(for: model.recommendedTag),
                    isMonospaced: true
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
            }

            Text("\(model.provider) • \(model.modelIdentifier)")
                .font(DSTypography.monoCaption)
                .foregroundStyle(theme.textSecondary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
    }

    private func modelActionsRow(for model: LLMModelDescriptor) -> some View {
        HStack(spacing: DSSpacing.xs) {
            editModelButton(for: model)
            if !model.isDefault {
                setDefaultModelButton(for: model)
            }
            deleteModelButton(for: model)
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func editModelButton(for model: LLMModelDescriptor) -> some View {
        Button {
            editingModel = model
            onScrollToAnchor(AnchorTokens.modelFormID)
        } label: {
            DSButtonLabel(leadingSymbol: AppSymbols.pencil)
        }
        .buttonStyle(.ds(.bare(
            tone: .neutral,
            size: .m,
            behavior: DSButtonBehavior(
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
            if editingModel?.id == model.id {
                editingModel = nil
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

    private func applyInitialEditingModel(_ modelID: UUID?) {
        guard let modelID,
              let matched = settingsStore.models.first(where: { $0.id == modelID }) else {
            return
        }
        editingModel = matched
        onScrollToAnchor(AnchorTokens.modelFormID)
    }

    private func tagTone(for kind: AgentModelModuleKind) -> DSTone {
        switch kind {
        case .thinking:
            .violet
        case .decision:
            .teal
        case .execution:
            .accent
        }
    }
}
