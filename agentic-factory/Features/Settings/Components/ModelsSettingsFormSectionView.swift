//
//  ModelsSettingsFormSectionView.swift
//  MCP Coop: Agentic Factory
//  Features/Settings/Components
//  Секция формы подключения новой или редактирования существующей модели LLM с Top-5 пресетами провайдеров и сохранением исходных метаданных (SDD AC-3, AC-12 / Clean Architecture / SOLID / DRY)
//

import SwiftUI

/// Компонент формы добавления новой модели или редактирования существующей модели (`Settings -> Models` — `AC-3`, `AC-12`).
/// Поддерживает предзаполнение полей при редактировании, опциональный ввод API-ключа для сохранения существующего ключа в Keychain,
/// быстрый выбор Top-5 провайдеров и кнопку отмены редактирования.
public struct ModelsSettingsFormSectionView: View {
    public let editingModel: LLMModelDescriptor?
    @Binding public var titleText: String
    @Binding public var providerText: String
    @Binding public var modelIDText: String
    @Binding public var apiKeyText: String
    @Binding public var selectedTag: AgentModelModuleKind
    @Binding public var isDefaultToggle: Bool
    public let onSave: () -> Void
    public let onCancel: () -> Void

    @Environment(\.theme) private var theme

    public init(
        editingModel: LLMModelDescriptor?,
        titleText: Binding<String>,
        providerText: Binding<String>,
        modelIDText: Binding<String>,
        apiKeyText: Binding<String>,
        selectedTag: Binding<AgentModelModuleKind>,
        isDefaultToggle: Binding<Bool>,
        onSave: @escaping () -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.editingModel = editingModel
        self._titleText = titleText
        self._providerText = providerText
        self._modelIDText = modelIDText
        self._apiKeyText = apiKeyText
        self._selectedTag = selectedTag
        self._isDefaultToggle = isDefaultToggle
        self.onSave = onSave
        self.onCancel = onCancel
    }

    private var isEditing: Bool {
        editingModel != nil
    }

    private var canSaveModel: Bool {
        let hasCoreFields = titleText.trimmedNonEmpty != nil
            && providerText.trimmedNonEmpty != nil
            && modelIDText.trimmedNonEmpty != nil
        if isEditing {
            return hasCoreFields
        }
        return hasCoreFields && apiKeyText.trimmedNonEmpty != nil
    }

    private var sectionTitle: String {
        isEditing ? AppStrings.settingsModelsEditSectionTitle : AppStrings.settingsModelsAddSectionTitle
    }

    private var apiKeyPlaceholder: String {
        isEditing ? AppStrings.settingsModelsFieldAPIKeyEditPlaceholder : AppStrings.settingsModelsFieldAPIKeyPlaceholder
    }

    private var saveButtonTitle: String {
        isEditing ? AppStrings.settingsModelsUpdateButton : AppStrings.settingsModelsSaveButton
    }

    public var body: some View {
        SettingsSectionCardView(title: sectionTitle) {
            VStack(alignment: .leading, spacing: .zero) {
                // 1. Название модели
                SettingsRowView(title: AppStrings.settingsModelsFieldTitleLabel) {
                    TextField(AppStrings.settingsModelsFieldTitlePlaceholder, text: $titleText)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityIdentifier(AppAccessibilityIDs.settingsModelsTitleField)
                }

                AppDivider(.horizontal)

                // 2. Провайдер и панель Top-5 пресетов
                providerInputWithAutosuggestBar

                AppDivider(.horizontal)

                // 3. Идентификатор модели
                SettingsRowView(title: AppStrings.settingsModelsFieldModelIDLabel) {
                    TextField(AppStrings.settingsModelsFieldModelIDPlaceholder, text: $modelIDText)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityIdentifier(AppAccessibilityIDs.settingsModelsModelIDField)
                }

                AppDivider(.horizontal)

                // 4. API-ключ (в режиме редактирования опционален)
                SettingsRowView(title: AppStrings.settingsModelsFieldAPIKeyLabel) {
                    SecureField(apiKeyPlaceholder, text: $apiKeyText)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityIdentifier(AppAccessibilityIDs.settingsModelsAPIKeyField)
                }

                AppDivider(.horizontal)

                // 5. Рекомендованный модуль ([THK] / [DEC] / [EXC])
                SettingsRowView(title: AppStrings.settingsModelsFieldTagLabel) {
                    AppSegmentedTabPicker(
                        items: AgentModelModuleKind.allCases,
                        selectedItem: selectedTag,
                        accessibilityID: AppAccessibilityIDs.settingsModelsTagPicker,
                        onSelect: { selectedTag = $0 }
                    )
                }

                AppDivider(.horizontal)

                // 6. Флаг модели по умолчанию
                SettingsRowView(title: AppStrings.settingsModelsFieldDefaultLabel) {
                    Toggle("", isOn: $isDefaultToggle)
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .accessibilityIdentifier(AppAccessibilityIDs.settingsModelsDefaultToggle)
                }

                AppDivider(.horizontal)

                // 7. Подвал с кнопками Отмена и Сохранить / Обновить
                footerRow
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
                                RoundedRectangle(
                                    cornerRadius: theme.dimensions.settings.modelProviderChipCornerRadius,
                                    style: .continuous
                                )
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

    // MARK: - Подвал с кнопками управления формой

    private var footerRow: some View {
        HStack(spacing: theme.dimensions.common.iconGroupSpacing) {
            Spacer()

            if isEditing {
                Button(AppStrings.settingsModelsCancelEditButton) {
                    onCancel()
                }
                .buttonStyle(.plain)
                .foregroundStyle(theme.textSecondary)
                .accessibilityIdentifier(AppAccessibilityIDs.settingsModelsCancelEditButton)
            }

            Button(saveButtonTitle) {
                onSave()
            }
            .buttonStyle(.borderedProminent)
            .disabled(!canSaveModel)
            .accessibilityIdentifier(AppAccessibilityIDs.settingsModelsSaveButton)
        }
        .padding(.horizontal, theme.dimensions.settings.cardRowHorizontalPadding)
        .padding(.vertical, theme.dimensions.settings.cardRowVerticalPadding)
    }
}
