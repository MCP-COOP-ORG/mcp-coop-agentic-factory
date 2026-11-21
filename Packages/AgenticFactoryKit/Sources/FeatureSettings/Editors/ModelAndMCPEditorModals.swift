// ABOUTME: FeatureSettings/Editors/ModelAndMCPEditorModals.swift
// ROLE: Модальный редактор модели LLM и общие вспомогательные компоненты форм редакторов настроек.
// BOUNDARIES: Чистые SwiftUI-формы внутри DSModalFrame; делегирует сохранение в SettingsStore и ModalRouter.
// CONTEXT: Обеспечивает редактирование и добавление LLMModelDescriptor, а также переиспользуемые EditorFieldRow и EditorModalFooter.

package import Domain
package import PresentationState
package import SwiftUI
import DesignSystem

package struct ModelEditorModalWidget: View {
    private enum LayoutTokens {
        static let modalWidth: CGFloat = 520
    }

    private let existingModel: LLMModelDescriptor?

    @Environment(SettingsStore.self) private var settingsStore
    @Environment(ModalRouter.self) private var modalRouter
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    @State private var title: String
    @State private var provider: String
    @State private var modelIdentifier: String
    @State private var recommendedTag: AgentModelModuleKind
    @State private var isDefault: Bool
    @State private var apiKey: String = ""

    package init(existingModel: LLMModelDescriptor?) {
        self.existingModel = existingModel
        _title = State(initialValue: existingModel?.title ?? "")
        _provider = State(initialValue: existingModel?.provider ?? LLMProviderPreset.openRouter.rawValue)
        _modelIdentifier = State(initialValue: existingModel?.modelIdentifier ?? "")
        _recommendedTag = State(initialValue: existingModel?.recommendedTag ?? .thinking)
        _isDefault = State(initialValue: existingModel?.isDefault ?? false)
    }

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !provider.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !modelIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var hasConfiguredKey: Bool {
        guard let existingModel else { return false }
        return settingsStore.configuredAPIKeyModelIDs.contains(existingModel.id)
    }

    private var tagItems: [DSSegmentItem<AgentModelModuleKind>] {
        AgentModelModuleKind.allCases.map { kind in
            DSSegmentItem(
                id: kind,
                title: "\(kind.bracketedBadge) \(AppStrings.cognitiveNodeTitle(kind, manager: languageManager))"
            )
        }
    }

    package var body: some View {
        DSModalFrame(
            title: existingModel == nil
                ? AppStrings.Settings.modelsSectionAdd(manager: languageManager)
                : AppStrings.Settings.modelEditModalTitle(manager: languageManager),
            systemImage: AppSymbols.cpu,
            width: LayoutTokens.modalWidth,
            closeTooltip: AppStrings.Settings.closeTooltip(manager: languageManager),
            accessibilityID: AppAccessibilityIDs.Settings.modelEditorModal,
            onClose: {
                modalRouter.dismissSheet()
            },
            content: {
                VStack(alignment: .leading, spacing: DSSpacing.md) {
                    fieldRow(label: AppStrings.Settings.modelFieldTitle(manager: languageManager)) {
                        DSTextField(
                            placeholder: AppStrings.Settings.modelFieldTitlePlaceholder(manager: languageManager),
                            text: $title,
                            accessibilityID: AppAccessibilityIDs.Settings.modelTitleField
                        )
                    }

                    fieldRow(label: AppStrings.Settings.modelFieldProvider(manager: languageManager)) {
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
                                placeholder: AppStrings.Settings
                                    .modelFieldProviderPlaceholder(manager: languageManager),
                                text: $provider,
                                accessibilityID: AppAccessibilityIDs.Settings.modelProviderField
                            )
                        }
                    }

                    fieldRow(label: AppStrings.Settings.modelFieldModelID(manager: languageManager)) {
                        DSTextField(
                            placeholder: AppStrings.Settings.modelFieldModelIDPlaceholder(manager: languageManager),
                            text: $modelIdentifier,
                            accessibilityID: AppAccessibilityIDs.Settings.modelIdentifierField
                        )
                    }

                    fieldRow(label: AppStrings.Settings.modelFieldTag(manager: languageManager)) {
                        DSSegmentedControl(
                            items: tagItems,
                            selection: $recommendedTag,
                            size: .compact,
                            accessibilityID: AppAccessibilityIDs.Settings.modelTagControl
                        )
                    }

                    fieldRow(label: AppStrings.Settings.modelFieldAPIKey(manager: languageManager)) {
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
                }
            },
            footer: {
                EditorModalFooter(
                    cancelTitle: AppStrings.Settings.cancelButton(manager: languageManager),
                    saveTitle: AppStrings.Settings.modelsSaveButton(manager: languageManager),
                    saveAccessibilityID: AppAccessibilityIDs.Settings.modelSaveButton,
                    isSaveDisabled: !canSave,
                    onCancel: { modalRouter.dismissSheet() },
                    onSave: { saveModel() }
                ) {
                    if let existingModel, hasConfiguredKey {
                        DSButton(
                            title: AppStrings.Settings.removeAPIKeyButton(manager: languageManager),
                            variant: .destructive,
                            size: .regular,
                            accessibilityID: AppAccessibilityIDs.Settings.modelDeleteKeyButton
                        ) {
                            Task { await settingsStore.deleteAPIKey(forModelID: existingModel.id) }
                        }
                    }
                }
            }
        )
    }

    private func fieldRow(label: String, @ViewBuilder field: () -> some View) -> some View {
        EditorFieldRow(label: label, content: field())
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
            updatedAt: now
        )
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            await settingsStore.upsertModel(
                descriptor,
                apiKey: trimmedKey.isEmpty ? nil : trimmedKey
            )
            modalRouter.dismissSheet()
        }
    }
}

#Preview("Model Editor Modal") {
    ModelEditorModalWidget(existingModel: nil)
        .environment(SettingsStore.previewMock())
        .environment(ModalRouter.previewMock())
        .environment(LanguageManager.shared)
        .padding()
}

struct EditorFieldRow<Field: View>: View {
    @Environment(\.theme) private var theme
    let label: String
    let content: Field

    init(label: String, content: Field) {
        self.label = label
        self.content = content
    }

    init(label: String, @ViewBuilder content: () -> Field) {
        self.label = label
        self.content = content()
    }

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
        HStack(spacing: DSSpacing.sm) {
            leadingAccessory()
            Spacer()
            DSButton(
                title: cancelTitle,
                variant: .ghost,
                size: .regular,
                action: onCancel
            )
            DSButton(
                title: saveTitle,
                variant: .primary,
                size: .regular,
                isDisabled: isSaveDisabled,
                accessibilityID: saveAccessibilityID,
                action: onSave
            )
        }
    }
}
