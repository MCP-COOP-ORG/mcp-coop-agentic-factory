// ABOUTME: FeatureSettings/Models/ModelsCatalogSectionView.swift
// ROLE: LLM models catalog section displaying configured models, Keychain status, and actions.
// BOUNDARIES: Pure SwiftUI view delegating CRUD to SettingsStore and editor routing to ModalRouter.
// CONTEXT: Модуль FeatureSettings (Models) пакета AgenticFactoryKit.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

struct ModelsCatalogSectionView: View {
    @Environment(SettingsStore.self) private var settingsStore
    @Environment(ModalRouter.self) private var modalRouter
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.md) {
            headerRow

            if settingsStore.models.isEmpty {
                DSEmptyState(
                    systemImage: AppSymbols.cpu,
                    title: AppStrings.Settings.modelsSectionCatalog(manager: languageManager),
                    subtitle: AppStrings.Settings.modelsEmpty(manager: languageManager),
                    actionTitle: AppStrings.Settings.modelsSectionAdd(manager: languageManager),
                    onAction: {
                        modalRouter.present(.modelEditor(nil))
                    }
                )
            } else {
                LazyVStack(alignment: .leading, spacing: DSSpacing.sm) {
                    ForEach(settingsStore.models) { model in
                        modelRowCard(for: model)
                    }
                }
            }
        }
    }

    private var headerRow: some View {
        HStack(alignment: .center, spacing: DSSpacing.sm) {
            VStack(alignment: .leading, spacing: DSSpacing.xxs) {
                Text(AppStrings.Settings.modelsSectionCatalog(manager: languageManager))
                    .font(DSTypography.cardTitle)
                    .foregroundStyle(theme.textPrimary)
                Text(AppStrings.Settings.modelsSubtitle(manager: languageManager))
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textSecondary)
            }
            Spacer()
            Button {
                modalRouter.present(.modelEditor(nil))
            } label: {
                DSButtonLabel(
                    AppStrings.Settings.modelsSectionAdd(manager: languageManager),
                    leadingSymbol: AppSymbols.plus
                )
            }
            .buttonStyle(.ds(.pill(tone: .accent, size: .m)))
            .accessibilityIdentifier(AppAccessibilityIDs.Settings.addModelButton)
        }
    }

    private func modelRowCard(for model: LLMModelDescriptor) -> some View {
        let hasKey = settingsStore.configuredAPIKeyModelIDs.contains(model.id)

        return DSSurfaceCard(padding: DSSpacing.md) {
            HStack(alignment: .center, spacing: DSSpacing.sm) {
                modelSummaryColumn(for: model, hasKey: hasKey)
                Spacer()
                modelActionsRow(for: model)
            }
        }
        .optionalAccessibilityIdentifier(AppAccessibilityIDs.Settings.modelRow(model.id))
    }

    private func modelSummaryColumn(for model: LLMModelDescriptor, hasKey: Bool) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            HStack(spacing: DSSpacing.xs) {
                Text(model.title)
                    .font(DSTypography.bodyMedium)
                    .foregroundStyle(theme.textPrimary)

                DSBadge(
                    text: model.recommendedTag.bracketedBadge,
                    tone: tagTone(for: model.recommendedTag),
                    isMonospaced: true
                )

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
        }
    }

    private func modelActionsRow(for model: LLMModelDescriptor) -> some View {
        HStack(spacing: DSSpacing.md) {
            if !model.isDefault {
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

            Button {
                modalRouter.present(.modelEditor(model))
            } label: {
                DSButtonLabel(AppStrings.Settings.modelEditButton(manager: languageManager))
            }
            .buttonStyle(.ds(.pill(tone: .neutral, size: .m)))
            .accessibilityIdentifier(AppAccessibilityIDs.Settings.editModelButton(model.id))

            Button {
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
