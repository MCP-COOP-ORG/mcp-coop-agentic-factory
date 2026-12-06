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
    private enum ProbePhase {
        case editing
        case probing(ModelReadinessProbeProgress, Task<Void, Never>)
        case review(ModelReadinessPassport)

        var isEditing: Bool {
            if case .editing = self {
                return true
            }
            return false
        }

        var isProbing: Bool {
            if case .probing = self {
                return true
            }
            return false
        }
    }

    private let existingModel: LLMModelDescriptor?
    private let autoStartProbe: Bool
    private let onProbeAutoStarted: () -> Void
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
    @State private var probePhase: ProbePhase = .editing
    @State private var activeProbeToken: UUID?
    @State private var isSaving: Bool = false

    init(
        existingModel: LLMModelDescriptor?,
        autoStartProbe: Bool = false,
        onProbeAutoStarted: @escaping () -> Void = {},
        onCancel: @escaping () -> Void,
        onSaved: @escaping () -> Void
    ) {
        self.existingModel = existingModel
        self.autoStartProbe = autoStartProbe
        self.onProbeAutoStarted = onProbeAutoStarted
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
                .disabled(!probePhase.isEditing)
                .opacity(probePhase.isEditing ? 1 : DSOpacity.disabled)
            DSDivider()
            actionSection
        }
        .onAppear {
            triggerAutoStartProbeIfNeeded()
        }
        .onChange(of: autoStartProbe) { _, _ in
            triggerAutoStartProbeIfNeeded()
        }
        .onChange(of: existingModel) { oldModel, updatedModel in
            if oldModel?.id != updatedModel?.id {
                cancelActiveProbeTask()
                probePhase = .editing
            }
            if probePhase.isEditing {
                syncFields(from: updatedModel)
            }
        }
        .onDisappear {
            cancelActiveProbeTask()
        }
    }

    @ViewBuilder
    private var actionSection: some View {
        switch probePhase {
        case .editing:
            EditorModalFooter(
                cancelTitle: AppStrings.Settings.cancelButton(manager: languageManager),
                saveTitle: AppStrings.Settings.modelsSaveButton(manager: languageManager),
                saveAccessibilityID: AppAccessibilityIDs.Settings.modelSaveButton,
                isSaveDisabled: !canSave,
                onCancel: handleCancel,
                onSave: saveModel
            ) {
                HStack(spacing: DSSpacing.xs) {
                    if let existingModel {
                        Button {
                            startReadinessProbe()
                        } label: {
                            DSButtonLabel(
                                AppStrings.Settings.readinessVerifyButton(manager: languageManager),
                                leadingSymbol: AppSymbols.verifyShield
                            )
                        }
                        .buttonStyle(.ds(.pill(tone: .neutral, size: .m)))
                        .disabled(!canSave || isSaving)
                        .accessibilityIdentifier(AppAccessibilityIDs.Settings.modelVerifyButton)

                        if hasConfiguredKey {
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
            }
        case let .probing(progress, _):
            readinessPanel(for: .probing(progress))
        case let .review(passport):
            readinessPanel(for: .review(passport))
        }
    }

    private func readinessPanel(for mode: ModelReadinessProbePanelView.Mode) -> some View {
        ModelReadinessProbePanelView(
            mode: mode,
            onCancel: cancelProbeAndReturnToEditing,
            onRetry: startReadinessProbe,
            onApply: applyProbedModel
        )
        .disabled(isSaving)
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
        cancelActiveProbeTask()
        probePhase = .editing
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
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let needsProbe = ModelReadinessProjection.requiresReadinessProbe(
            existing: existingModel,
            draftProvider: provider,
            draftModelID: modelIdentifier,
            draftRole: recommendedTag,
            hasNewAPIKey: !trimmedKey.isEmpty
        )
        guard !needsProbe else {
            startReadinessProbe()
            return
        }
        let preservedPassport = existingModel.flatMap { ModelReadinessProjection.validPassport(for: $0) }
        let descriptor = buildDraftDescriptor(readinessPassport: preservedPassport)
        persistModel(descriptor, apiKey: trimmedKey.isEmpty ? nil : trimmedKey)
    }

    private func startReadinessProbe() {
        cancelActiveProbeTask()
        let descriptor = buildDraftDescriptor(readinessPassport: nil)
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let request = ModelReadinessProbeRequest(
            model: descriptor,
            apiKeyOverride: trimmedKey.isEmpty ? nil : trimmedKey
        )
        let initialSteps = ModelReadinessProbeStepKind.steps(for: descriptor.recommendedTag).map {
            ModelReadinessProbeStepResult(kind: $0, status: .pending)
        }
        let initialProgress = ModelReadinessProbeProgress(
            role: descriptor.recommendedTag,
            steps: initialSteps
        )
        let probeID = UUID()
        activeProbeToken = probeID
        let task = Task { @MainActor in
            let passport = await settingsStore.runModelReadinessProbe(request: request) { progress in
                guard !Task.isCancelled, activeProbeToken == probeID else { return }
                if case let .probing(_, activeTask) = probePhase {
                    probePhase = .probing(progress, activeTask)
                }
            }
            guard !Task.isCancelled, activeProbeToken == probeID else { return }
            withAnimation(DSAnimation.panelSpring) {
                probePhase = .review(passport)
            }
        }
        withAnimation(DSAnimation.panelSpring) {
            probePhase = .probing(initialProgress, task)
        }
    }

    private func cancelProbeAndReturnToEditing() {
        cancelActiveProbeTask()
        withAnimation(DSAnimation.panelSpring) {
            probePhase = .editing
        }
    }

    private func triggerAutoStartProbeIfNeeded() {
        guard autoStartProbe else { return }
        onProbeAutoStarted()
        guard canSave, !probePhase.isProbing else { return }
        startReadinessProbe()
    }

    private func cancelActiveProbeTask() {
        activeProbeToken = nil
        if case let .probing(_, task) = probePhase {
            task.cancel()
        }
    }

    private func applyProbedModel(_ passport: ModelReadinessPassport) {
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let descriptor = buildDraftDescriptor(readinessPassport: passport)
        persistModel(descriptor, apiKey: trimmedKey.isEmpty ? nil : trimmedKey)
    }

    private func persistModel(_ descriptor: LLMModelDescriptor, apiKey: String?) {
        guard !isSaving else { return }
        isSaving = true
        Task {
            defer { isSaving = false }
            await settingsStore.upsertModel(descriptor, apiKey: apiKey)
            if settingsStore.lastErrorMessage == nil {
                probePhase = .editing
                onSaved()
            }
        }
    }

    private func buildDraftDescriptor(readinessPassport: ModelReadinessPassport?) -> LLMModelDescriptor {
        let now = Date()
        return LLMModelDescriptor(
            id: existingModel?.id ?? UUID(),
            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            provider: provider.trimmingCharacters(in: .whitespacesAndNewlines),
            modelIdentifier: modelIdentifier.trimmingCharacters(in: .whitespacesAndNewlines),
            recommendedTag: recommendedTag,
            isDefault: isDefault,
            createdAt: existingModel?.createdAt ?? now,
            updatedAt: now,
            telemetryMetadata: metadataDraft.buildMetadata(),
            readinessPassport: readinessPassport
        )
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
