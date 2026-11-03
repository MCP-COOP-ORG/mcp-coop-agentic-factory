//
//  ModelsSettingsView.swift
//  MCP Coop: Agentic Factory
//  Features/Settings/Views
//  Вкладка настроек «Models»: каталог подключённых моделей LLM, назначение дефолтной модели, удаление и форма добавления новой модели с Top-5 провайдерами (AC-3 / Clean Architecture / SOLID / DRY)
//

import SwiftUI

/// Представление вкладки настроек «Models» (`SettingsSection.models`).
/// Позволяет пользователю просматривать сохранённые модели LLM, устанавливать модель по умолчанию,
/// удалять модели и добавлять новые с быстрым выбором провайдера (OpenRouter, OpenAI, Anthropic, Google Gemini, DeepSeek).
struct ModelsSettingsView: View {
    let models: [LLMModelDescriptor]
    var onSaveModel: ((LLMModelDescriptor, String) -> Void)? = nil
    var onSetDefaultModel: ((UUID) -> Void)? = nil
    var onDeleteModel: ((UUID) -> Void)? = nil

    @Environment(\.theme) private var theme

    @State private var titleText: String = ""
    @State private var providerText: String = ""
    @State private var modelIDText: String = ""
    @State private var apiKeyText: String = ""
    @State private var selectedTag: AgentModelModuleKind = .thinking
    @State private var isDefaultToggle: Bool = false
    @FocusState private var isProviderFieldFocused: Bool

    private var canSaveModel: Bool {
        !titleText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !providerText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !modelIDText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !apiKeyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: theme.dimensions.settings.contentSpacing) {
            catalogSectionCard
            addNewModelSectionCard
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
                    .focused($isProviderFieldFocused)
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
        guard canSaveModel else { return }
        let descriptor = LLMModelDescriptor(
            title: titleText.trimmingCharacters(in: .whitespacesAndNewlines),
            provider: providerText.trimmingCharacters(in: .whitespacesAndNewlines),
            modelIdentifier: modelIDText.trimmingCharacters(in: .whitespacesAndNewlines),
            recommendedTag: selectedTag,
            isDefault: isDefaultToggle
        )
        let key = apiKeyText.trimmingCharacters(in: .whitespacesAndNewlines)
        onSaveModel?(descriptor, key)

        // Очищаем форму после успешного добавления
        titleText = ""
        providerText = ""
        modelIDText = ""
        apiKeyText = ""
        isDefaultToggle = false
    }
}
