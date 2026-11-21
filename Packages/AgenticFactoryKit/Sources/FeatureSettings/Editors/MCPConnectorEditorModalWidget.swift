// ABOUTME: FeatureSettings/Editors/MCPConnectorEditorModalWidget.swift
// ROLE: Модальный редактор MCP-коннектора с полосой готовых пресетов и динамическим списком мульти-секретов Keychain.
// BOUNDARIES: Чистый SwiftUI View поверх DesignSystem, OrchestrationStore и ModalRouter; 0 секретов в JSON.
// CONTEXT: Поддерживает создание и редактирование MCP-коннекторов с выбором пресетов и безопасным хранением секретов.

package import PresentationState
package import SwiftUI
import DesignSystem
import Domain

/// Модальный редактор подключения и редактирования MCP-сервера с пресетами и мульти-секретами.
package struct MCPConnectorEditorModalWidget: View {
    private enum LayoutTokens {
        static let modalWidth: CGFloat = 560
    }

    private enum TransportMode: String, CaseIterable, Identifiable, Sendable {
        case stdio
        case streamableHTTP

        var id: String {
            rawValue
        }
    }

    private struct EnvSecretRow: Identifiable, Equatable {
        let id: UUID
        var keyName: String
        var secretValue: String

        init(id: UUID = UUID(), keyName: String = "", secretValue: String = "") {
            self.id = id
            self.keyName = keyName
            self.secretValue = secretValue
        }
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
    @State private var secretRows: [EnvSecretRow]
    @State private var selectedPresetID: String?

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

        let initialKeys = existingServer?.envKeyNames ?? []
        _secretRows = State(
            initialValue: initialKeys.isEmpty
                ? [EnvSecretRow()]
                : initialKeys.map { EnvSecretRow(keyName: $0) }
        )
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
            onClose: { modalRouter.dismissSheet() },
            content: {
                VStack(alignment: .leading, spacing: DSSpacing.md) {
                    if existingServer == nil, !orchestrationStore.mcpConnectorPresets.isEmpty {
                        presetPickerSection
                    }

                    EditorFieldRow(label: AppStrings.Settings.connectorFieldName(manager: languageManager)) {
                        DSTextField(
                            placeholder: AppStrings.Settings.connectorFieldNamePlaceholder(manager: languageManager),
                            text: $serverKey,
                            accessibilityID: AppAccessibilityIDs.Settings.mcpServerKeyField
                        )
                    }

                    HStack(spacing: DSSpacing.md) {
                        EditorFieldRow(label: AppStrings.Settings.connectorFieldScope(manager: languageManager)) {
                            DSSegmentedControl(
                                items: scopeItems,
                                selection: $scope,
                                size: .regular,
                                accessibilityID: AppAccessibilityIDs.Settings.mcpScopeControl
                            )
                        }

                        EditorFieldRow(label: AppStrings.Settings.connectorFieldTransport(manager: languageManager)) {
                            DSSegmentedControl(
                                items: transportItems,
                                selection: $transportMode,
                                size: .regular,
                                accessibilityID: AppAccessibilityIDs.Settings.mcpTransportControl
                            )
                        }
                    }

                    EditorFieldRow(label: AppStrings.Settings.connectorFieldEndpoint(manager: languageManager)) {
                        DSTextField(
                            placeholder: AppStrings.Settings
                                .connectorFieldEndpointPlaceholder(manager: languageManager),
                            text: $endpoint,
                            accessibilityID: AppAccessibilityIDs.Settings.mcpEndpointField
                        )
                    }

                    if transportMode == .stdio {
                        EditorFieldRow(label: AppStrings.Settings.connectorFieldArgs(manager: languageManager)) {
                            DSTextField(
                                placeholder: AppStrings.Settings
                                    .connectorFieldArgsPlaceholder(manager: languageManager),
                                text: $argsText,
                                accessibilityID: AppAccessibilityIDs.Settings.mcpArgsField
                            )
                        }
                    }

                    secretsSection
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

    private var presetPickerSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            Text(AppStrings.HarnessDeck.mcpPresetsTitle(manager: languageManager))
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textSecondary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: DSSpacing.xs) {
                    ForEach(orchestrationStore.mcpConnectorPresets) { preset in
                        let isSelected = selectedPresetID == preset.id
                        Button {
                            applyPreset(preset)
                        } label: {
                            DSChip(
                                text: preset.title,
                                systemImage: preset.symbolName,
                                tone: isSelected ? .accent : .neutral
                            )
                        }
                        .buttonStyle(.plain)
                        .focusEffectDisabled()
                        .pointingHandCursor()
                        .accessibilityIdentifier(AppAccessibilityIDs.HarnessDeck.mcpPresetChip(preset.id))
                    }
                }
            }
        }
    }

    private var secretsSection: some View {
        let configuredKeys = orchestrationStore.configuredMCPSecretKeysByServerID[
            serverKey.trimmingCharacters(in: .whitespacesAndNewlines)
        ] ?? []

        return VStack(alignment: .leading, spacing: DSSpacing.xs) {
            HStack(spacing: DSSpacing.xs) {
                Text(AppStrings.HarnessDeck.mcpSecretsTitle(manager: languageManager))
                    .font(DSTypography.captionMedium)
                    .foregroundStyle(theme.textSecondary)
                Spacer()
                DSButton(
                    title: AppStrings.HarnessDeck.mcpAddEnvKey(manager: languageManager),
                    leadingSymbol: AppSymbols.plus,
                    variant: .ghost,
                    size: .compact,
                    accessibilityID: AppAccessibilityIDs.HarnessDeck.mcpAddSecretRow
                ) {
                    secretRows.append(EnvSecretRow())
                }
            }

            ForEach($secretRows) { $row in
                let trimmedKey = row.keyName.trimmingCharacters(in: .whitespacesAndNewlines)
                let isSaved = !trimmedKey.isEmpty && configuredKeys.contains(trimmedKey)

                HStack(spacing: DSSpacing.xs) {
                    DSTextField(
                        placeholder: AppStrings.HarnessDeck.mcpEnvKeyPlaceholder(manager: languageManager),
                        text: $row.keyName
                    )

                    DSTextField(
                        placeholder: isSaved
                            ? AppStrings.HarnessDeck.mcpSecretSaved(manager: languageManager)
                            : AppStrings.HarnessDeck.mcpSecretValuePlaceholder(manager: languageManager),
                        text: $row.secretValue,
                        isSecure: true
                    )

                    if isSaved {
                        DSBadge(
                            text: AppStrings.HarnessDeck.mcpSecretSaved(manager: languageManager),
                            tone: .success
                        )
                    }

                    if secretRows.count > 1 || !trimmedKey.isEmpty {
                        DSIconButton(
                            systemImage: AppSymbols.trash,
                            tooltip: AppStrings.HarnessDeck.mcpDeleteSecret(manager: languageManager),
                            variant: .chromeless,
                            size: .compact,
                            tone: .danger
                        ) {
                            let keyToRemove = trimmedKey
                            let targetServer = serverKey.trimmingCharacters(in: .whitespacesAndNewlines)
                            secretRows.removeAll { $0.id == row.id }
                            if secretRows.isEmpty {
                                secretRows.append(EnvSecretRow())
                            }
                            if isSaved, !targetServer.isEmpty {
                                Task {
                                    await orchestrationStore.deleteMCPSecret(
                                        serverID: targetServer,
                                        envKey: keyToRemove
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func applyPreset(_ preset: MCPConnectorPresetDescriptor) {
        selectedPresetID = preset.id
        serverKey = preset.id
        switch preset.defaultTransport {
        case let .stdio(command, args):
            transportMode = .stdio
            endpoint = command
            argsText = args.joined(separator: " ")
        case let .streamableHTTP(endpointURL):
            transportMode = .streamableHTTP
            endpoint = endpointURL
            argsText = ""
        }
        secretRows = preset.requiredEnvKeys.isEmpty
            ? [EnvSecretRow()]
            : preset.requiredEnvKeys.map { EnvSecretRow(keyName: $0) }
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

        let cleanedRows = secretRows.compactMap { row -> (key: String, value: String)? in
            let k = row.keyName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !k.isEmpty else { return nil }
            let v = row.secretValue.trimmingCharacters(in: .whitespacesAndNewlines)
            return (key: k, value: v)
        }

        let draft = HarnessMCPServerDescriptor(
            serverKey: trimmedKey,
            scope: scope,
            transport: transport,
            envKeyNames: cleanedRows.map(\.key)
        )

        Task {
            await orchestrationStore.saveMCPServer(draft)
            for row in cleanedRows where !row.value.isEmpty {
                await orchestrationStore.saveMCPSecret(
                    serverID: trimmedKey,
                    envKey: row.key,
                    secretValue: row.value
                )
            }
            modalRouter.dismissSheet()
        }
    }
}

#Preview("MCP Connector Editor Modal") {
    MCPConnectorEditorModalWidget(existingServer: nil)
        .environment(OrchestrationStore.previewMock())
        .environment(ModalRouter.previewMock())
        .environment(LanguageManager.shared)
        .padding()
}
