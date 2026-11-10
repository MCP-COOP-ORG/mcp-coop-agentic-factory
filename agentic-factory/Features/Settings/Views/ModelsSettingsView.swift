//
//  ModelsSettingsView.swift
//  MCP Coop: Agentic Factory
//  Features/Settings/Views
//  Вкладка настроек «Models»: каталог подключённых моделей LLM, назначение дефолтной модели, редактирование, удаление, переключатель Rate-Limit Mode и форма модели (SDD AC-3, AC-12, AC-13 / Clean Architecture / SOLID / DRY)
//

import SwiftUI

// MARK: - Конформность режимов рантайма протоколу AppSegmentedTabItem (AC-9, AC-11, AC-13)

extension AgentEngineeringMode: AppSegmentedTabItem {
    @MainActor
    public var title: String {
        switch self {
        case .loop:
            return AppStrings.settingsModelsEngineeringModeLoop
        case .graph:
            return AppStrings.settingsModelsEngineeringModeGraph
        }
    }

    public var accessibilityID: String {
        AppAccessibilityIDs.settingsModelsEngineeringModeSegment(id: rawValue)
    }
}

extension AgentContextGraphMode: AppSegmentedTabItem {
    @MainActor
    public var title: String {
        switch self {
        case .enabled:
            return AppStrings.settingsModelsContextGraphModeEnabled
        case .disabled:
            return AppStrings.settingsModelsContextGraphModeDisabled
        }
    }

    public var accessibilityID: String {
        AppAccessibilityIDs.settingsModelsContextGraphModeSegment(id: rawValue)
    }
}

extension AgentAPIRateLimitMode: AppSegmentedTabItem {
    @MainActor
    public var title: String {
        switch self {
        case .unlimited:
            return AppStrings.settingsModelsRateLimitModeUnlimited
        case .rateLimited:
            return AppStrings.settingsModelsRateLimitModeLimited
        }
    }

    public var accessibilityID: String {
        AppAccessibilityIDs.settingsModelsRateLimitModeSegment(id: rawValue)
    }
}

// MARK: - Вкладка настроек «Models» (ModelsSettingsView)

/// Представление вкладки настроек «Models» (`SettingsSection.models`).
/// Позволяет пользователю просматривать сохранённые модели LLM, устанавливать модель по умолчанию,
/// редактировать и удалять модели, переключать стратегию квот Rate-Limit Mode и добавлять новые модели (`AC-3`, `AC-12`, `AC-13`).
struct ModelsSettingsView: View {
    let models: [LLMModelDescriptor]
    var profileStore: any AppProfileStoring = AppProfileStore.shared
    var onSaveModel: ((LLMModelDescriptor, String) -> Void)? = nil
    var onSetDefaultModel: ((UUID) -> Void)? = nil
    var onDeleteModel: ((UUID) -> Void)? = nil

    @Environment(\.theme) private var theme

    @State private var selectedEngineeringMode: AgentEngineeringMode = AppProfileStore.shared.engineeringMode
    @State private var selectedContextGraphMode: AgentContextGraphMode = AppProfileStore.shared.contextGraphMode
    @State private var selectedRateLimitMode: AgentAPIRateLimitMode = AppProfileStore.shared.apiRateLimitMode
    @State private var formDraft = ModelsSettingsFormDraft()

    var body: some View {
        VStack(alignment: .leading, spacing: theme.dimensions.settings.contentSpacing) {
            engineeringModeSectionCard
            catalogSectionCard
            ModelsSettingsFormSectionView(
                draft: $formDraft,
                onSave: handleSaveModel,
                onCancel: cancelEditing
            )
        }
        .onAppear {
            selectedEngineeringMode = profileStore.engineeringMode
            selectedContextGraphMode = profileStore.contextGraphMode
            selectedRateLimitMode = profileStore.apiRateLimitMode
        }
    }

    // MARK: - Секция 0: Режим инжиниринга, граф контекста и Rate-Limit Mode (AC-9, AC-11, AC-13)

    private var engineeringModeSectionCard: some View {
        SettingsSectionCardView(title: AppStrings.settingsModelsEngineeringModeSectionTitle) {
            segmentedModeRow(
                title: AppStrings.settingsModelsEngineeringModeFieldLabel,
                items: AgentEngineeringMode.allCases,
                selectedItem: selectedEngineeringMode,
                accessibilityID: AppAccessibilityIDs.settingsModelsEngineeringModePicker
            ) { mode in
                selectedEngineeringMode = mode
                profileStore.engineeringMode = mode
            }

            AppDivider(.horizontal)

            segmentedModeRow(
                title: AppStrings.settingsModelsContextGraphModeFieldLabel,
                items: AgentContextGraphMode.allCases,
                selectedItem: selectedContextGraphMode,
                accessibilityID: AppAccessibilityIDs.settingsModelsContextGraphModePicker
            ) { mode in
                selectedContextGraphMode = mode
                profileStore.contextGraphMode = mode
            }

            AppDivider(.horizontal)

            segmentedModeRow(
                title: AppStrings.settingsModelsRateLimitModeFieldLabel,
                items: AgentAPIRateLimitMode.allCases,
                selectedItem: selectedRateLimitMode,
                accessibilityID: AppAccessibilityIDs.settingsModelsRateLimitModePicker
            ) { mode in
                selectedRateLimitMode = mode
                profileStore.apiRateLimitMode = mode
            }
        }
    }

    private func segmentedModeRow<Item: AppSegmentedTabItem>(
        title: String,
        items: [Item],
        selectedItem: Item,
        accessibilityID: String,
        onSelect: @escaping (Item) -> Void
    ) -> some View {
        SettingsRowView(title: title) {
            AppSegmentedTabPicker(
                items: items,
                selectedItem: selectedItem,
                accessibilityID: accessibilityID,
                onSelect: onSelect
            )
        }
    }

    // MARK: - Секция 1: Каталог сохранённых моделей (AC-3, AC-12)

    private var catalogSectionCard: some View {
        SettingsSectionCardView(title: AppStrings.settingsModelsCatalogSectionTitle) {
            AppModelCatalogTableView(models: models) { model in
                HStack(spacing: theme.dimensions.common.iconGroupSpacing) {
                    AppIconButton(
                        systemImage: AppSymbols.modelEdit,
                        tooltip: AppStrings.settingsModelsEditTooltip,
                        action: { beginEditing(model) }
                    )
                    .accessibilityIdentifier(AppAccessibilityIDs.settingsModelsRowEditButton(id: model.id.uuidString))

                    AppIconButton(
                        systemImage: model.isDefault ? AppSymbols.modelDefaultStarFilled : AppSymbols.modelDefaultStarOutline,
                        tooltip: AppStrings.settingsModelsSetDefaultTooltip,
                        action: { onSetDefaultModel?(model.id) }
                    )
                    .accessibilityIdentifier(AppAccessibilityIDs.settingsModelsRowDefaultButton(id: model.id.uuidString))

                    AppIconButton(
                        systemImage: AppSymbols.delete,
                        tooltip: AppStrings.settingsModelsDeleteTooltip,
                        action: { handleDeleteModel(id: model.id) }
                    )
                    .accessibilityIdentifier(AppAccessibilityIDs.settingsModelsRowDeleteButton(id: model.id.uuidString))
                }
            }
        }
    }

    // MARK: - Действия редактирования и сохранения модели (AC-3, AC-12)

    private func beginEditing(_ model: LLMModelDescriptor) {
        formDraft = .editing(model)
    }

    private func cancelEditing() {
        formDraft = ModelsSettingsFormDraft()
    }

    private func handleSaveModel() {
        guard let submission = formDraft.makeSubmission() else {
            return
        }
        onSaveModel?(submission.descriptor, submission.apiKey)
        cancelEditing()
    }

    private func handleDeleteModel(id: UUID) {
        if formDraft.editingModel?.id == id {
            cancelEditing()
        }
        onDeleteModel?(id)
    }
}
