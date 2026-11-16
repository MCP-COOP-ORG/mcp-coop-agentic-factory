// ABOUTME: FeatureSettings/Models/ModelsCatalogSectionView.swift
// ROLE: LLM models catalog section displaying configured models, Keychain status, and actions.
// BOUNDARIES: Pure SwiftUI view delegating CRUD to SettingsStore and editor routing to ModalRouter.
// CONTEXT: spec/swift6-modular-architecture-sdd.md

import DesignSystem
import Domain
import PresentationState
import SwiftUI

struct ModelsCatalogSectionView: View {
    private enum Symbols {
        static let key = "key.fill"
        static let trash = "trash"
    }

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
            DSButton(
                title: AppStrings.Settings.modelsSectionAdd(manager: languageManager),
                leadingSymbol: AppSymbols.plus,
                variant: .primary,
                size: .compact,
                accessibilityID: AppAccessibilityIDs.Settings.addModelButton
            ) {
                modalRouter.present(.modelEditor(nil))
            }
        }
    }

    private func modelRowCard(for model: LLMModelDescriptor) -> some View {
        let hasKey = settingsStore.configuredAPIKeyModelIDs.contains(model.id)

        return DSSurfaceCard(padding: DSSpacing.md) {
            HStack(alignment: .center, spacing: DSSpacing.sm) {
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
                            systemImage: Symbols.key,
                            tone: hasKey ? .success : .warning
                        )
                    }

                    Text("\(model.provider) • \(model.modelIdentifier)")
                        .font(DSTypography.monoCaption)
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                }

                Spacer()

                HStack(spacing: DSSpacing.xs) {
                    if !model.isDefault {
                        DSIconButton(
                            systemImage: AppSymbols.checkmark,
                            tooltip: AppStrings.Settings.modelsSetDefaultTooltip(manager: languageManager),
                            variant: .outlined,
                            size: .compact,
                            accessibilityID: AppAccessibilityIDs.Settings.setDefaultModelButton(model.id)
                        ) {
                            var updated = model
                            updated.isDefault = true
                            updated.updatedAt = Date()
                            Task { await settingsStore.upsertModel(updated) }
                        }
                    }

                    DSButton(
                        title: AppStrings.Settings.modelEditButton(manager: languageManager),
                        variant: .secondary,
                        size: .compact,
                        accessibilityID: AppAccessibilityIDs.Settings.editModelButton(model.id)
                    ) {
                        modalRouter.present(.modelEditor(model))
                    }

                    DSIconButton(
                        systemImage: Symbols.trash,
                        tooltip: AppStrings.Settings.modelsDeleteTooltip(manager: languageManager),
                        variant: .ghost,
                        size: .compact,
                        accessibilityID: AppAccessibilityIDs.Settings.deleteModelButton(model.id)
                    ) {
                        Task { await settingsStore.deleteModel(id: model.id) }
                    }
                }
            }
        }
        .optionalAccessibilityIdentifier(AppAccessibilityIDs.Settings.modelRow(model.id))
    }

    private func tagTone(for kind: AgentModelModuleKind) -> DSTone {
        switch kind {
        case .thinking:
            return .violet
        case .decision:
            return .teal
        case .execution:
            return .accent
        }
    }
}
