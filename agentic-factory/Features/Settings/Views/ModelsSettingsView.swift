//
//  ModelsSettingsView.swift
//  MCP Coop: Agentic Factory
//  Features/Settings/Views
//  Вкладка настроек «Models»: каталог подключённых моделей LLM, назначение дефолтной модели, удаление и форма добавления новой модели с Top-5 провайдерами (AC-3 / Clean Architecture / SOLID / DRY)
//

import SwiftUI

// MARK: - Конформность AgentEngineeringMode и AgentContextGraphMode протоколу AppSegmentedTabItem (AC-9, AC-11)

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

/// Представление вкладки настроек «Models» (`SettingsSection.models`).
/// Позволяет пользователю просматривать сохранённые модели LLM, устанавливать модель по умолчанию,
/// удалять модели и добавлять новые с быстрым выбором провайдера (OpenRouter, OpenAI, Anthropic, Google Gemini, DeepSeek).
struct ModelsSettingsView: View {
    let models: [LLMModelDescriptor]
    var profileStore: any AppProfileStoring = AppProfileStore.shared
    var onSaveModel: ((LLMModelDescriptor, String) -> Void)? = nil
    var onSetDefaultModel: ((UUID) -> Void)? = nil
    var onDeleteModel: ((UUID) -> Void)? = nil

    @Environment(\.theme) private var theme

    @State private var selectedEngineeringMode: AgentEngineeringMode = AppProfileStore.shared.engineeringMode
    @State private var selectedContextGraphMode: AgentContextGraphMode = AppProfileStore.shared.contextGraphMode
    @State private var titleText: String = ""
    @State private var providerText: String = ""
    @State private var modelIDText: String = ""
    @State private var apiKeyText: String = ""
    @State private var selectedTag: AgentModelModuleKind = .thinking
    @State private var isDefaultToggle: Bool = false

    private var canSaveModel: Bool {
        titleText.trimmedNonEmpty != nil
            && providerText.trimmedNonEmpty != nil
            && modelIDText.trimmedNonEmpty != nil
            && apiKeyText.trimmedNonEmpty != nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: theme.dimensions.settings.contentSpacing) {
            engineeringModeSectionCard
            catalogSectionCard
            addNewModelSectionCard
        }
        .onAppear {
            selectedEngineeringMode = profileStore.engineeringMode
            selectedContextGraphMode = profileStore.contextGraphMode
        }
    }

    // MARK: - Секция 0: Режим инжиниринга и графа контекста (Loop vs Graph, Context Graph — AC-9, AC-11)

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

    // MARK: - Секция 1: Каталог сохранённых моделей

    private var catalogSectionCard: some View {
        SettingsSectionCardView(title: AppStrings.settingsModelsCatalogSectionTitle) {
            AppModelCatalogTableView(models: models) { model in
                HStack(spacing: theme.dimensions.common.iconGroupSpacing) {
                    AppIconButton(
                        systemImage: model.isDefault ? AppSymbols.modelDefaultStarFilled : AppSymbols.modelDefaultStarOutline,
                        tooltip: AppStrings.settingsModelsSetDefaultTooltip,
                        action: { onSetDefaultModel?(model.id) }
                    )
                    .accessibilityIdentifier(AppAccessibilityIDs.settingsModelsRowDefaultButton(id: model.id.uuidString))

                    AppIconButton(
                        systemImage: AppSymbols.delete,
                        tooltip: AppStrings.settingsModelsDeleteTooltip,
                        action: { onDeleteModel?(model.id) }
                    )
                    .accessibilityIdentifier(AppAccessibilityIDs.settingsModelsRowDeleteButton(id: model.id.uuidString))
                }
            }
        }
    }

    // MARK: - Секция 2: Форма подключения новой модели

    private var addNewModelSectionCard: some View {
        SettingsSectionCardView(title: AppStrings.settingsModelsAddSectionTitle) {
            VStack(alignment: .leading, spacing: .zero) {
                // Название модели
                SettingsRowView(title: AppStrings.settingsModelsFieldTitleLabel) {
                    TextField(AppStrings.settingsModelsFieldTitlePlaceholder, text: $titleText)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityIdentifier(AppAccessibilityIDs.settingsModelsTitleField)
                }

                AppDivider(.horizontal)

                // Провайдер и панель Top-5 пресетов
                providerInputWithAutosuggestBar

                AppDivider(.horizontal)

                // Идентификатор модели
                SettingsRowView(title: AppStrings.settingsModelsFieldModelIDLabel) {
                    TextField(AppStrings.settingsModelsFieldModelIDPlaceholder, text: $modelIDText)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityIdentifier(AppAccessibilityIDs.settingsModelsModelIDField)
                }

                AppDivider(.horizontal)

                // API-ключ
                SettingsRowView(title: AppStrings.settingsModelsFieldAPIKeyLabel) {
                    SecureField(AppStrings.settingsModelsFieldAPIKeyPlaceholder, text: $apiKeyText)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityIdentifier(AppAccessibilityIDs.settingsModelsAPIKeyField)
                }

                AppDivider(.horizontal)

                // Рекомендованный модуль ([THK] / [DEC] / [EXC])
                SettingsRowView(title: AppStrings.settingsModelsFieldTagLabel) {
                    AppSegmentedTabPicker(
                        items: AgentModelModuleKind.allCases,
                        selectedItem: selectedTag,
                        accessibilityID: AppAccessibilityIDs.settingsModelsTagPicker,
                        onSelect: { selectedTag = $0 }
                    )
                }

                AppDivider(.horizontal)

                // Флаг модели по умолчанию
                SettingsRowView(title: AppStrings.settingsModelsFieldDefaultLabel) {
                    Toggle("", isOn: $isDefaultToggle)
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .accessibilityIdentifier(AppAccessibilityIDs.settingsModelsDefaultToggle)
                }

                AppDivider(.horizontal)

                // Кнопка сохранения новой модели
                saveButtonFooterRow
            }
        }
    }

    // MARK: - Поле ввода провайдера с подсказками (Top-5 Autosuggest Bar)

    private var providerInputWithAutosuggestBar: some View {
        VStack(alignment: .leading, spacing: theme.dimensions.settings.modelProviderChipSpacing) {
            SettingsRowView(title: AppStrings.settingsModelsFieldProviderLabel) {
                TextField(AppStrings.settingsModelsFieldProviderPlaceholder, text: $providerText)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier(AppAccessibilityIDs.settingsModelsProviderField)
            }

            HStack(spacing: theme.dimensions.settings.modelProviderChipSpacing) {
                ForEach(LLMProviderPreset.allCases) { preset in
                    Button(action: { providerText = preset.rawValue }) {
                        Text(preset.rawValue)
                            .font(theme.typography.tileCodeBadge)
                            .foregroundStyle(providerText == preset.rawValue ? theme.textPrimary : theme.textSecondary)
                            .padding(.horizontal, theme.dimensions.settings.modelProviderChipHorizontalPadding)
                            .padding(.vertical, theme.dimensions.settings.modelProviderChipVerticalPadding)
                            .background(
                                RoundedRectangle(cornerRadius: theme.dimensions.settings.modelProviderChipCornerRadius, style: .continuous)
                                    .fill(providerText == preset.rawValue ? theme.surfaceHover : theme.surfaceSidebar)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier(AppAccessibilityIDs.settingsModelsProviderSuggestion(id: preset.rawValue))
                }
            }
            .padding(.horizontal, theme.dimensions.settings.cardRowHorizontalPadding)
            .padding(.bottom, theme.dimensions.settings.cardRowVerticalPadding)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(AppAccessibilityIDs.settingsModelsProviderSuggestionsBar)
        }
    }

    // MARK: - Подвал с кнопкой сохранения

    private var saveButtonFooterRow: some View {
        HStack {
            Spacer()

            Button(AppStrings.settingsModelsSaveButton) {
                saveNewModel()
            }
            .buttonStyle(.borderedProminent)
            .disabled(!canSaveModel)
            .accessibilityIdentifier(AppAccessibilityIDs.settingsModelsSaveButton)
        }
        .padding(.horizontal, theme.dimensions.settings.cardRowHorizontalPadding)
        .padding(.vertical, theme.dimensions.settings.cardRowVerticalPadding)
    }

    private func saveNewModel() {
        guard let title = titleText.trimmedNonEmpty,
              let provider = providerText.trimmedNonEmpty,
              let modelIdentifier = modelIDText.trimmedNonEmpty,
              let key = apiKeyText.trimmedNonEmpty else {
            return
        }
        let descriptor = LLMModelDescriptor(
            title: title,
            provider: provider,
            modelIdentifier: modelIdentifier,
            recommendedTag: selectedTag,
            isDefault: isDefaultToggle
        )
        onSaveModel?(descriptor, key)

        // Очищаем форму после успешного добавления
        titleText = ""
        providerText = ""
        modelIDText = ""
        apiKeyText = ""
        isDefaultToggle = false
    }
}
