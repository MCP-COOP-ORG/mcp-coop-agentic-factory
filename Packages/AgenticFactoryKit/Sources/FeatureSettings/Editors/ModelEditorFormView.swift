// ABOUTME: FeatureSettings/Editors/ModelEditorFormView.swift
// ROLE: Инлайн-форма редактирования модели LLM ModelEditorFormView и общие вспомогательные поля форм настроек.
// BOUNDARIES: Чистые SwiftUI-формы поверх DesignSystem и SettingsStore; без импортов Engine* или AppKit.
// CONTEXT: Обеспечивает инлайн-создание и редактирование LLMModelDescriptor, а также общие EditorFieldRow и EditorModalFooter.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Инлайн-форма создания и редактирования модели LLM для раздела Models единого окна настроек.
struct ModelEditorFormView: View {
    private let existingModel: LLMModelDescriptor?
    private let onCancel: () -> Void
    private let onSaved: () -> Void

    @Environment(SettingsStore.self) private var settingsStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    @State private var title: String
    @State private var provider: String
    @State private var modelIdentifier: String
    @State private var recommendedTag: AgentModelModuleKind
    @State private var isDefault: Bool
    @State private var apiKey: String = ""
    @State private var metadataDraft: ModelTelemetryFormDraft
    @State private var isMetadataExpanded: Bool = false

    init(
        existingModel: LLMModelDescriptor?,
        onCancel: @escaping () -> Void,
        onSaved: @escaping () -> Void
    ) {
        self.existingModel = existingModel
        self.onCancel = onCancel
        self.onSaved = onSaved
        _title = State(initialValue: existingModel?.title ?? "")
        _provider = State(initialValue: existingModel?.provider ?? LLMProviderPreset.openRouter.rawValue)
        _modelIdentifier = State(initialValue: existingModel?.modelIdentifier ?? "")
        _recommendedTag = State(initialValue: existingModel?.recommendedTag ?? .thinking)
        _isDefault = State(initialValue: existingModel?.isDefault ?? false)
        _metadataDraft = State(initialValue: ModelTelemetryFormDraft(metadata: existingModel?.telemetryMetadata))
    }

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !provider.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !modelIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && metadataDraft.isValid
    }

    private var hasConfiguredKey: Bool {
        guard let existingModel else { return false }
        return settingsStore.configuredAPIKeyModelIDs.contains(existingModel.id)
    }

    private var tagItems: [DSSegmentItem<AgentModelModuleKind>] {
        AgentModelModuleKind.allCases.map { kind in
            DSSegmentItem(
                id: kind,
                title: AppStrings.cognitiveNodeTitle(kind, manager: languageManager),
                systemImage: AppSymbols.cognitiveNodeSymbol(for: kind)
            )
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.md) {
            formFields
            DSDivider()
            EditorModalFooter(
                cancelTitle: AppStrings.Settings.cancelButton(manager: languageManager),
                saveTitle: AppStrings.Settings.modelsSaveButton(manager: languageManager),
                saveAccessibilityID: AppAccessibilityIDs.Settings.modelSaveButton,
                isSaveDisabled: !canSave,
                onCancel: handleCancel,
                onSave: saveModel
            ) {
                if let existingModel, hasConfiguredKey {
                    Button {
                        Task { await settingsStore.deleteAPIKey(forModelID: existingModel.id) }
                    } label: {
                        DSButtonLabel(AppStrings.Settings.removeAPIKeyButton(manager: languageManager))
                    }
                    .buttonStyle(.ds(.pill(tone: .danger, size: .m)))
                    .accessibilityIdentifier(AppAccessibilityIDs.Settings.modelDeleteKeyButton)
                }
            }
        }
        .onChange(of: existingModel) { _, updatedModel in
            syncFields(from: updatedModel)
        }
    }

    private var formFields: some View {
        VStack(alignment: .leading, spacing: DSSpacing.md) {
            EditorFieldRow(label: AppStrings.Settings.modelFieldTitle(manager: languageManager)) {
                DSTextField(
                    placeholder: AppStrings.Settings.modelFieldTitlePlaceholder(manager: languageManager),
                    text: $title,
                    accessibilityID: AppAccessibilityIDs.Settings.modelTitleField
                )
            }

            providerFieldRow

            EditorFieldRow(label: AppStrings.Settings.modelFieldModelID(manager: languageManager)) {
                DSTextField(
                    placeholder: AppStrings.Settings.modelFieldModelIDPlaceholder(manager: languageManager),
                    text: $modelIdentifier,
                    accessibilityID: AppAccessibilityIDs.Settings.modelIdentifierField
                )
            }

            EditorFieldRow(label: AppStrings.Settings.modelFieldTag(manager: languageManager)) {
                DSSegmentedControl(
                    items: tagItems,
                    selection: $recommendedTag,
                    size: .compact,
                    accessibilityID: AppAccessibilityIDs.Settings.modelTagControl
                )
            }

            EditorFieldRow(label: AppStrings.Settings.modelFieldAPIKey(manager: languageManager)) {
                DSTextField(
                    placeholder: AppStrings.Settings.modelFieldAPIKeyPlaceholder(manager: languageManager),
                    text: $apiKey,
                    isSecure: true,
                    accessibilityID: AppAccessibilityIDs.Settings.modelAPIKeyField
                )
            }

            DSToggle(
                title: AppStrings.Settings.modelFieldDefault(manager: languageManager),
                isOn: $isDefault,
                accessibilityID: AppAccessibilityIDs.Settings.modelDefaultToggle
            )

            ModelMetadataEditorSectionView(
                draft: $metadataDraft,
                isExpanded: $isMetadataExpanded
            )
        }
    }

    private var providerFieldRow: some View {
        EditorFieldRow(label: AppStrings.Settings.modelFieldProvider(manager: languageManager)) {
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: DSSpacing.xs) {
                        ForEach(LLMProviderPreset.allCases) { preset in
                            DSChip(
                                text: preset.rawValue,
                                tone: provider == preset.rawValue ? .accent : .neutral,
                                onTap: {
                                    provider = preset.rawValue
                                }
                            )
                        }
                    }
                }
                DSTextField(
                    placeholder: AppStrings.Settings.modelFieldProviderPlaceholder(manager: languageManager),
                    text: $provider,
                    accessibilityID: AppAccessibilityIDs.Settings.modelProviderField
                )
            }
        }
    }

    private func handleCancel() {
        syncFields(from: existingModel)
        isMetadataExpanded = false
        onCancel()
    }

    private func syncFields(from model: LLMModelDescriptor?) {
        title = model?.title ?? ""
        provider = model?.provider ?? LLMProviderPreset.openRouter.rawValue
        modelIdentifier = model?.modelIdentifier ?? ""
        recommendedTag = model?.recommendedTag ?? .thinking
        isDefault = model?.isDefault ?? false
        apiKey = ""
        metadataDraft = ModelTelemetryFormDraft(metadata: model?.telemetryMetadata)
    }

    private func saveModel() {
        let now = Date()
        let descriptor = LLMModelDescriptor(
            id: existingModel?.id ?? UUID(),
            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            provider: provider.trimmingCharacters(in: .whitespacesAndNewlines),
            modelIdentifier: modelIdentifier.trimmingCharacters(in: .whitespacesAndNewlines),
            recommendedTag: recommendedTag,
            isDefault: isDefault,
            createdAt: existingModel?.createdAt ?? now,
            updatedAt: now,
            telemetryMetadata: metadataDraft.buildMetadata()
        )
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            await settingsStore.upsertModel(
                descriptor,
                apiKey: trimmedKey.isEmpty ? nil : trimmedKey
            )
            if settingsStore.lastErrorMessage == nil {
                onSaved()
            }
        }
    }
}

#Preview("ModelEditorFormView") {
    ModelEditorFormView(existingModel: nil, onCancel: {}, onSaved: {})
        .environment(SettingsStore.previewMock())
        .environment(LanguageManager.shared)
        .padding()
}

struct EditorFieldRow<Field: View>: View {
    @Environment(\.theme) private var theme
    let label: String
    @ViewBuilder let content: Field

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            Text(label)
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textSecondary)
            content
        }
    }
}

struct EditorModalFooter<LeadingAccessory: View>: View {
    let cancelTitle: String
    let saveTitle: String
    let saveAccessibilityID: String
    let isSaveDisabled: Bool
    let onCancel: () -> Void
    let onSave: () -> Void
    @ViewBuilder let leadingAccessory: () -> LeadingAccessory

    var body: some View {
        HStack(spacing: DSSpacing.md) {
            leadingAccessory()
            Spacer(minLength: 0)
            Button(action: onCancel) {
                DSButtonLabel(cancelTitle)
            }
            .buttonStyle(.ds(.pill(tone: .neutral, size: .m)))
            .fixedSize(horizontal: true, vertical: false)

            Button(action: onSave) {
                DSButtonLabel(saveTitle)
            }
            .buttonStyle(.ds(.pill(tone: .accent, size: .m)))
            .disabled(isSaveDisabled)
            .fixedSize(horizontal: true, vertical: false)
            .optionalAccessibilityIdentifier(saveAccessibilityID)
        }
    }
}
