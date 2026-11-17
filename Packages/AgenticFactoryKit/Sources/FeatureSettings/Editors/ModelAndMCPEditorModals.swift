// ABOUTME: FeatureSettings/Editors/ModelAndMCPEditorModals.swift
// ROLE: Modal editor widgets for LLMModelDescriptor and HarnessMCPServerDescriptor routes.
// BOUNDARIES: Pure SwiftUI forms inside DSModalFrame; delegates persistence to SettingsStore and OrchestrationStore.
// CONTEXT: Модуль FeatureSettings (Editors) пакета AgenticFactoryKit.

package import Domain
package import SwiftUI
import DesignSystem
package import PresentationState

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
                                placeholder: AppStrings.Settings.modelFieldProviderPlaceholder(manager: languageManager),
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

    private func fieldRow<Field: View>(label: String, @ViewBuilder field: () -> Field) -> some View {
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

package struct MCPConnectorEditorModalWidget: View {
    private enum LayoutTokens {
        static let modalWidth: CGFloat = 540
    }

    private enum TransportMode: String, CaseIterable, Identifiable, Sendable {
        case stdio
        case streamableHTTP

        var id: String { rawValue }
    }

    private let existingServer: HarnessMCPServerDescriptor?

    @Environment(OrchestrationStore.self) private var orchestrationStore
    @Environment(ModalRouter.self) private var modalRouter
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    @State private var serverKey: String
    @State private var scope: HarnessScope
    @State private var transportMode: TransportMode
    @State private var endpoint: String
    @State private var argsText: String
    @State private var envKeyName: String
    @State private var secretValue: String = ""

    package init(existingServer: HarnessMCPServerDescriptor?) {
        self.existingServer = existingServer
        _serverKey = State(initialValue: existingServer?.serverKey ?? "")
        _scope = State(initialValue: existingServer?.scope ?? .local)

        switch existingServer?.transport {
        case let .streamableHTTP(url):
            _transportMode = State(initialValue: .streamableHTTP)
            _endpoint = State(initialValue: url)
            _argsText = State(initialValue: "")
        case let .stdio(command, args):
            _transportMode = State(initialValue: .stdio)
            _endpoint = State(initialValue: command)
            _argsText = State(initialValue: args.joined(separator: " "))
        case nil:
            _transportMode = State(initialValue: .stdio)
            _endpoint = State(initialValue: "")
            _argsText = State(initialValue: "")
        }

        _envKeyName = State(initialValue: existingServer?.envKeyNames.first ?? "")
    }

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var canSave: Bool {
        !serverKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !endpoint.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var scopeItems: [DSSegmentItem<HarnessScope>] {
        HarnessScope.allCases.map { item in
            DSSegmentItem(id: item, title: item.displayBadgeText)
        }
    }

    private var transportItems: [DSSegmentItem<TransportMode>] {
        [
            DSSegmentItem(
                id: .stdio,
                title: AppStrings.mcpTransportTitle(.stdio(command: "", args: []), manager: languageManager)
            ),
            DSSegmentItem(
                id: .streamableHTTP,
                title: AppStrings.mcpTransportTitle(.streamableHTTP(url: ""), manager: languageManager)
            )
        ]
    }

    package var body: some View {
        DSModalFrame(
            title: AppStrings.Settings.connectorEditorTitle(manager: languageManager),
            systemImage: AppSymbols.link,
            width: LayoutTokens.modalWidth,
            closeTooltip: AppStrings.Settings.closeTooltip(manager: languageManager),
            accessibilityID: AppAccessibilityIDs.Settings.mcpEditorModal,
            onClose: {
                modalRouter.dismissSheet()
            },
            content: {
                VStack(alignment: .leading, spacing: DSSpacing.md) {
                    fieldRow(label: AppStrings.Settings.connectorFieldName(manager: languageManager)) {
                        DSTextField(
                            placeholder: AppStrings.Settings.connectorFieldNamePlaceholder(manager: languageManager),
                            text: $serverKey,
                            accessibilityID: AppAccessibilityIDs.Settings.mcpServerKeyField
                        )
                    }

                    fieldRow(label: AppStrings.Settings.connectorFieldScope(manager: languageManager)) {
                        DSSegmentedControl(
                            items: scopeItems,
                            selection: $scope,
                            size: .regular,
                            accessibilityID: AppAccessibilityIDs.Settings.mcpScopeControl
                        )
                    }

                    fieldRow(label: AppStrings.Settings.connectorFieldTransport(manager: languageManager)) {
                        DSSegmentedControl(
                            items: transportItems,
                            selection: $transportMode,
                            size: .regular,
                            accessibilityID: AppAccessibilityIDs.Settings.mcpTransportControl
                        )
                    }

                    fieldRow(label: AppStrings.Settings.connectorFieldEndpoint(manager: languageManager)) {
                        DSTextField(
                            placeholder: AppStrings.Settings.connectorFieldEndpointPlaceholder(manager: languageManager),
                            text: $endpoint,
                            accessibilityID: AppAccessibilityIDs.Settings.mcpEndpointField
                        )
                    }

                    if transportMode == .stdio {
                        fieldRow(label: AppStrings.Settings.connectorFieldArgs(manager: languageManager)) {
                            DSTextField(
                                placeholder: AppStrings.Settings.connectorFieldArgsPlaceholder(manager: languageManager),
                                text: $argsText,
                                accessibilityID: AppAccessibilityIDs.Settings.mcpArgsField
                            )
                        }
                    }

                    fieldRow(label: AppStrings.Settings.connectorFieldEnvKeys(manager: languageManager)) {
                        DSTextField(
                            placeholder: AppStrings.Settings.connectorFieldEnvKeysPlaceholder(manager: languageManager),
                            text: $envKeyName,
                            accessibilityID: AppAccessibilityIDs.Settings.mcpEnvKeyField
                        )
                    }

                    fieldRow(label: AppStrings.Settings.connectorFieldSecretValue(manager: languageManager)) {
                        DSTextField(
                            placeholder: AppStrings.Settings.connectorFieldSecretPlaceholder(manager: languageManager),
                            text: $secretValue,
                            isSecure: true,
                            accessibilityID: AppAccessibilityIDs.Settings.mcpSecretField
                        )
                    }
                }
            },
            footer: {
                EditorModalFooter(
                    cancelTitle: AppStrings.Settings.cancelButton(manager: languageManager),
                    saveTitle: AppStrings.Settings.connectorSaveButton(manager: languageManager),
                    saveAccessibilityID: AppAccessibilityIDs.Settings.mcpSaveButton,
                    isSaveDisabled: !canSave,
                    onCancel: { modalRouter.dismissSheet() },
                    onSave: { saveConnector() }
                ) {
                    EmptyView()
                }
            }
        )
    }

    private func fieldRow<Field: View>(label: String, @ViewBuilder field: () -> Field) -> some View {
        EditorFieldRow(label: label, content: field())
    }

    private func saveConnector() {
        let trimmedKey = serverKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedEndpoint = endpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        let parsedArgs = argsText
            .split(whereSeparator: \.isWhitespace)
            .map(String.init)
        let transport: HarnessMCPTransportKind = switch transportMode {
        case .stdio:
            .stdio(command: trimmedEndpoint, args: parsedArgs)
        case .streamableHTTP:
            .streamableHTTP(url: trimmedEndpoint)
        }
        let trimmedEnvKey = envKeyName.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSecret = secretValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let draft = HarnessMCPServerDescriptor(
            serverKey: trimmedKey,
            scope: scope,
            transport: transport,
            envKeyNames: trimmedEnvKey.isEmpty ? [] : [trimmedEnvKey]
        )

        Task {
            await orchestrationStore.saveMCPServer(draft)
            if !trimmedEnvKey.isEmpty && !trimmedSecret.isEmpty {
                await orchestrationStore.saveMCPSecret(
                    serverID: trimmedKey,
                    envKey: trimmedEnvKey,
                    secretValue: trimmedSecret
                )
            }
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

#Preview("MCP Connector Editor Modal") {
    MCPConnectorEditorModalWidget(existingServer: nil)
        .environment(OrchestrationStore.previewMock())
        .environment(ModalRouter.previewMock())
        .environment(LanguageManager.shared)
        .padding()
}

private struct EditorFieldRow<Field: View>: View {
    @Environment(\.theme) private var theme
    let label: String
    let content: Field

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            Text(label)
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textSecondary)
            content
        }
    }
}

private struct EditorModalFooter<LeadingAccessory: View>: View {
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
