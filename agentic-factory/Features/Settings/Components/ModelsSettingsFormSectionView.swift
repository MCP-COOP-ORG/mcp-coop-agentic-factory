//
//  ModelsSettingsFormSectionView.swift
//  MCP Coop: Agentic Factory
//  Features/Settings/Components
//  Секция формы подключения новой или редактирования существующей модели LLM с Top-5 пресетами провайдеров и сохранением исходных метаданных (SDD AC-3, AC-12 / Clean Architecture / SOLID / DRY)
//

import SwiftUI

/// Черновик состояния формы создания или редактирования модели LLM (`SDD AC-3, AC-12 / Value Semantics / 100% DRY`).
public struct ModelsSettingsFormDraft: Sendable, Equatable {
    public var editingModel: LLMModelDescriptor?
    public var titleText: String
    public var providerText: String
    public var modelIDText: String
    public var apiKeyText: String
    public var selectedTag: AgentModelModuleKind
    public var isDefaultToggle: Bool

    public init(
        editingModel: LLMModelDescriptor? = nil,
        titleText: String = "",
        providerText: String = "",
        modelIDText: String = "",
        apiKeyText: String = "",
        selectedTag: AgentModelModuleKind = .thinking,
        isDefaultToggle: Bool = false
    ) {
        self.editingModel = editingModel
        self.titleText = titleText
        self.providerText = providerText
        self.modelIDText = modelIDText
        self.apiKeyText = apiKeyText
        self.selectedTag = selectedTag
        self.isDefaultToggle = isDefaultToggle
    }

    /// Создаёт черновик, предзаполненный полями редактируемой модели (`AC-12`).
    public static func editing(_ model: LLMModelDescriptor) -> ModelsSettingsFormDraft {
        ModelsSettingsFormDraft(
            editingModel: model,
            titleText: model.title,
            providerText: model.provider,
            modelIDText: model.modelIdentifier,
            apiKeyText: "",
            selectedTag: model.recommendedTag,
            isDefaultToggle: model.isDefault
        )
    }

    public var isEditing: Bool {
        editingModel != nil
    }

    public var canSave: Bool {
        let hasCoreFields = titleText.trimmedNonEmpty != nil
            && providerText.trimmedNonEmpty != nil
            && modelIDText.trimmedNonEmpty != nil
        return isEditing ? hasCoreFields : (hasCoreFields && apiKeyText.trimmedNonEmpty != nil)
    }

    /// Собирает готовый дескриптор модели и строку ключа для сохранения (`nil`, если обязательные поля не заполнены).
    public func makeSubmission(now: Date = Date()) -> (descriptor: LLMModelDescriptor, apiKey: String)? {
        guard let title = titleText.trimmedNonEmpty,
              let provider = providerText.trimmedNonEmpty,
              let modelIdentifier = modelIDText.trimmedNonEmpty else {
            return nil
        }
        let apiKey = apiKeyText.trimmedNonEmpty ?? ""
        guard isEditing || !apiKey.isEmpty else {
            return nil
        }
        let descriptor = LLMModelDescriptor(
            id: editingModel?.id ?? UUID(),
            title: title,
            provider: provider,
            modelIdentifier: modelIdentifier,
            recommendedTag: selectedTag,
            isDefault: isDefaultToggle,
            createdAt: editingModel?.createdAt ?? now,
            updatedAt: now
        )
        return (descriptor, apiKey)
    }
}

/// Компонент формы добавления новой модели или редактирования существующей модели (`Settings -> Models` — `AC-3`, `AC-12`).
/// Поддерживает предзаполнение полей при редактировании, опциональный ввод API-ключа для сохранения существующего ключа в Keychain,
/// быстрый выбор Top-5 провайдеров и кнопку отмены редактирования.
public struct ModelsSettingsFormSectionView: View {
    @Binding public var draft: ModelsSettingsFormDraft
    public let onSave: () -> Void
    public let onCancel: () -> Void

    @Environment(\.theme) private var theme

    public init(
        draft: Binding<ModelsSettingsFormDraft>,
        onSave: @escaping () -> Void,
        onCancel: @escaping () -> Void
    ) {
        self._draft = draft
        self.onSave = onSave
        self.onCancel = onCancel
    }

    private var sectionTitle: String {
        draft.isEditing ? AppStrings.settingsModelsEditSectionTitle : AppStrings.settingsModelsAddSectionTitle
    }

    private var apiKeyPlaceholder: String {
        draft.isEditing ? AppStrings.settingsModelsFieldAPIKeyEditPlaceholder : AppStrings.settingsModelsFieldAPIKeyPlaceholder
    }

    private var saveButtonTitle: String {
        draft.isEditing ? AppStrings.settingsModelsUpdateButton : AppStrings.settingsModelsSaveButton
    }

    public var body: some View {
        SettingsSectionCardView(title: sectionTitle) {
            VStack(alignment: .leading, spacing: .zero) {
                // 1. Название модели
                SettingsRowView(title: AppStrings.settingsModelsFieldTitleLabel) {
                    TextField(AppStrings.settingsModelsFieldTitlePlaceholder, text: $draft.titleText)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityIdentifier(AppAccessibilityIDs.settingsModelsTitleField)
                }

                AppDivider(.horizontal)

                // 2. Провайдер и панель Top-5 пресетов
                providerInputWithAutosuggestBar

                AppDivider(.horizontal)

                // 3. Идентификатор модели
                SettingsRowView(title: AppStrings.settingsModelsFieldModelIDLabel) {
                    TextField(AppStrings.settingsModelsFieldModelIDPlaceholder, text: $draft.modelIDText)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityIdentifier(AppAccessibilityIDs.settingsModelsModelIDField)
                }

                AppDivider(.horizontal)

                // 4. API-ключ (в режиме редактирования опционален)
                SettingsRowView(title: AppStrings.settingsModelsFieldAPIKeyLabel) {
                    SecureField(apiKeyPlaceholder, text: $draft.apiKeyText)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityIdentifier(AppAccessibilityIDs.settingsModelsAPIKeyField)
                }

                AppDivider(.horizontal)

                // 5. Рекомендованный модуль ([THK] / [DEC] / [EXC])
                SettingsRowView(title: AppStrings.settingsModelsFieldTagLabel) {
                    AppSegmentedTabPicker(
                        items: AgentModelModuleKind.allCases,
                        selectedItem: draft.selectedTag,
                        accessibilityID: AppAccessibilityIDs.settingsModelsTagPicker,
                        onSelect: { draft.selectedTag = $0 }
                    )
                }

                AppDivider(.horizontal)

                // 6. Флаг модели по умолчанию
                SettingsRowView(title: AppStrings.settingsModelsFieldDefaultLabel) {
                    Toggle("", isOn: $draft.isDefaultToggle)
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
                TextField(AppStrings.settingsModelsFieldProviderPlaceholder, text: $draft.providerText)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier(AppAccessibilityIDs.settingsModelsProviderField)
            }

            HStack(spacing: theme.dimensions.settings.modelProviderChipSpacing) {
                ForEach(LLMProviderPreset.allCases) { preset in
                    Button(action: { draft.providerText = preset.rawValue }) {
                        Text(preset.rawValue)
                            .font(theme.typography.tileCodeBadge)
                            .foregroundStyle(draft.providerText == preset.rawValue ? theme.textPrimary : theme.textSecondary)
                            .padding(.horizontal, theme.dimensions.settings.modelProviderChipHorizontalPadding)
                            .padding(.vertical, theme.dimensions.settings.modelProviderChipVerticalPadding)
                            .background(
                                RoundedRectangle(
                                    cornerRadius: theme.dimensions.settings.modelProviderChipCornerRadius,
                                    style: .continuous
                                )
                                .fill(draft.providerText == preset.rawValue ? theme.surfaceHover : theme.surfaceSidebar)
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

            if draft.isEditing {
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
            .disabled(!draft.canSave)
            .accessibilityIdentifier(AppAccessibilityIDs.settingsModelsSaveButton)
        }
        .padding(.horizontal, theme.dimensions.settings.cardRowHorizontalPadding)
        .padding(.vertical, theme.dimensions.settings.cardRowVerticalPadding)
    }
}
