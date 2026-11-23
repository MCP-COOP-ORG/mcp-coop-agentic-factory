// ABOUTME: FeatureSettings/Editors/MCPConnectorFormView.swift
// ROLE: Инлайн-форма создания и редактирования MCP-коннектора MCPConnectorFormView с мульти-секретами Keychain.
// BOUNDARIES: Чистый SwiftUI View поверх DesignSystem и OrchestrationStore; 0 секретов в JSON.
// CONTEXT: Поддерживает инлайн-настройку MCP-серверов и предзаполнение из каталога пресетов во вкладке Connectors.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Инлайн-форма создания и редактирования MCP-коннектора с динамическими секретами Keychain.
struct MCPConnectorFormView: View {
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
    private let appliedPreset: MCPConnectorPresetDescriptor?
    private let onCancel: () -> Void
    private let onSaved: () -> Void

    @Environment(OrchestrationStore.self) private var orchestrationStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    @State private var serverKey: String
    @State private var scope: HarnessScope
    @State private var transportMode: TransportMode
    @State private var endpoint: String
    @State private var argsText: String
    @State private var secretRows: [EnvSecretRow]

    init(
        existingServer: HarnessMCPServerDescriptor?,
        appliedPreset: MCPConnectorPresetDescriptor? = nil,
        onCancel: @escaping () -> Void,
        onSaved: @escaping () -> Void
    ) {
        self.existingServer = existingServer
        self.appliedPreset = appliedPreset
        self.onCancel = onCancel
        self.onSaved = onSaved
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
                title: AppStrings.mcpTransportBadge(.stdio(command: "", args: []), manager: languageManager)
            ),
            DSSegmentItem(
                id: .streamableHTTP,
                title: AppStrings.mcpTransportBadge(.streamableHTTP(url: ""), manager: languageManager)
            )
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.md) {
            formFields
            DSDivider()
            EditorModalFooter(
                cancelTitle: AppStrings.Settings.cancelButton(manager: languageManager),
                saveTitle: AppStrings.Settings.connectorSaveButton(manager: languageManager),
                saveAccessibilityID: AppAccessibilityIDs.Settings.mcpSaveButton,
                isSaveDisabled: !canSave,
                onCancel: handleCancel,
                onSave: saveConnector
            ) {
                EmptyView()
            }
        }
        .onChange(of: existingServer) { _, updated in
            if let updated {
                syncFields(from: updated)
            } else if appliedPreset == nil {
                resetFields()
            }
        }
        .onChange(of: appliedPreset) { _, preset in
            if let preset {
                applyPreset(preset)
            }
        }
    }

    private var formFields: some View {
        VStack(alignment: .leading, spacing: DSSpacing.md) {
            EditorFieldRow(label: AppStrings.Settings.connectorFieldName(manager: languageManager)) {
                DSTextField(
                    placeholder: AppStrings.Settings.connectorFieldNamePlaceholder(manager: languageManager),
                    text: $serverKey,
                    accessibilityID: AppAccessibilityIDs.Settings.mcpServerKeyField
                )
            }

            scopeAndTransportRow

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
    }

    private var scopeAndTransportRow: some View {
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
    }

    private var secretsSection: some View {
        let configuredKeys = orchestrationStore.configuredMCPSecretKeysByServerID[
            serverKey.trimmingCharacters(in: .whitespacesAndNewlines)
        ] ?? []

        return VStack(alignment: .leading, spacing: DSSpacing.xs) {
            secretsHeaderRow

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
                        deleteSecretButton(rowID: row.id, trimmedKey: trimmedKey, isSaved: isSaved)
                    }
                }
            }
        }
    }

    private var secretsHeaderRow: some View {
        HStack(spacing: DSSpacing.xs) {
            Text(AppStrings.HarnessDeck.mcpSecretsTitle(manager: languageManager))
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textSecondary)
            Spacer(minLength: 0)
            Button {
                secretRows.append(EnvSecretRow())
            } label: {
                DSButtonLabel(
                    AppStrings.HarnessDeck.mcpAddEnvKey(manager: languageManager),
                    leadingSymbol: AppSymbols.plus
                )
            }
            .buttonStyle(.ds(.bare(tone: .neutral, size: .m)))
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityIdentifier(AppAccessibilityIDs.HarnessDeck.mcpAddSecretRow)
        }
    }

    private func deleteSecretButton(rowID: UUID, trimmedKey: String, isSaved: Bool) -> some View {
        Button {
            let keyToRemove = trimmedKey
            let targetServer = serverKey.trimmingCharacters(in: .whitespacesAndNewlines)
            secretRows.removeAll { $0.id == rowID }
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
        } label: {
            DSButtonLabel(leadingSymbol: AppSymbols.trash)
        }
        .buttonStyle(.ds(.bare(
            tone: .danger,
            size: .m,
            behavior: DSButtonBehavior(
                tooltip: AppStrings.HarnessDeck.mcpDeleteSecret(manager: languageManager)
            )
        )))
        .fixedSize(horizontal: true, vertical: false)
    }

    private func handleCancel() {
        resetFields()
        onCancel()
    }

    private func resetFields() {
        serverKey = ""
        scope = .local
        transportMode = .stdio
        endpoint = ""
        argsText = ""
        secretRows = [EnvSecretRow()]
    }

    private func syncFields(from server: HarnessMCPServerDescriptor) {
        serverKey = server.serverKey
        scope = server.scope
        switch server.transport {
        case let .streamableHTTP(url):
            transportMode = .streamableHTTP
            endpoint = url
            argsText = ""
        case let .stdio(command, args):
            transportMode = .stdio
            endpoint = command
            argsText = args.joined(separator: " ")
        }
        secretRows = server.envKeyNames.isEmpty
            ? [EnvSecretRow()]
            : server.envKeyNames.map { EnvSecretRow(keyName: $0) }
    }

    private func applyPreset(_ preset: MCPConnectorPresetDescriptor) {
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
            resetFields()
            onSaved()
        }
    }
}

#Preview("MCPConnectorFormView") {
    MCPConnectorFormView(existingServer: nil, onCancel: {}, onSaved: {})
        .environment(OrchestrationStore.previewMock())
        .environment(LanguageManager.shared)
        .padding()
}
