//
//  ConnectorsSettingsView.swift
//  MCP Coop: Agentic Factory
//  Features/Settings/Views
//  Вкладка настроек Connectors: список подключённых MCP-серверов, каталог пресетов и форма добавления (AC-10 / SRP / Zero Magic)
//

import SwiftUI

/// Представление вкладки настроек «Connectors» (`SettingsSection.connectors`).
struct ConnectorsSettingsView: View {
    private enum Tokens {
        static let commaSeparator = ","
        static let commaDisplaySeparator = ", "
        static let spaceSeparator = " "
    }

    let servers: [HarnessEntityDescriptor]
    let snapshots: [String: MCPServerSessionSnapshot]
    var onSaveConnector: ((MCPServerConfigurationDraft, [String: String]) -> Void)? = nil
    var onTestConnector: ((HarnessEntityDescriptor) -> Void)? = nil
    var onDeleteConnector: ((HarnessEntityDescriptor) -> Void)? = nil

    @Environment(\.theme) private var theme
    @State private var selectedScope: HarnessScope = .global
    @State private var isStdioTransport: Bool = true
    @State private var serverKeyText: String = ""
    @State private var endpointText: String = ""
    @State private var argsText: String = ""
    @State private var envKeysText: String = ""
    @State private var secretValues: [String: String] = [:]

    private var parsedEnvKeys: [String] {
        envKeysText
            .components(separatedBy: Tokens.commaSeparator)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private var canSave: Bool {
        !serverKeyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !endpointText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: theme.dimensions.settingsContentSpacing) {
            connectedServersCard
            presetCatalogCard
            addConnectorCard
        }
    }

    // MARK: - Секция 1: Подключённые серверы

    private var connectedServersCard: some View {
        SettingsSectionCardView(title: AppStrings.settingsConnectorsConnectedSectionTitle) {
            if servers.isEmpty {
                Text(AppStrings.settingsConnectorsEmptyPlaceholder)
                    .font(theme.typography.body)
                    .foregroundStyle(theme.textMuted)
                    .padding(.vertical, theme.dimensions.settings.modelTableRowVerticalPadding)
                    .accessibilityIdentifier(AppAccessibilityIDs.settingsConnectorsEmptyState)
            } else {
                VStack(spacing: theme.dimensions.settings.modelProviderChipSpacing) {
                    ForEach(servers) { server in
                        ConnectorServerRowView(
                            server: server,
                            snapshot: snapshots[server.id],
                            onTest: { onTestConnector?(server) },
                            onDelete: { onDeleteConnector?(server) }
                        )
                    }
                }
                .accessibilityIdentifier(AppAccessibilityIDs.settingsConnectorsCatalogTable)
            }
        }
    }

    // MARK: - Секция 2: Популярные пресеты

    private var presetCatalogCard: some View {
        SettingsSectionCardView(title: AppStrings.settingsConnectorsPresetsSectionTitle) {
            ConnectorPresetChipsBarView(
                presets: MCPConnectorPresetCatalog.allPresets,
                onSelectPreset: applyPreset
            )
        }
    }

    // MARK: - Секция 3: Форма добавления

    private var addConnectorCard: some View {
        SettingsSectionCardView(title: AppStrings.settingsConnectorsAddSectionTitle) {
            VStack(alignment: .leading, spacing: theme.dimensions.settings.modelFormFieldSpacing) {
                SettingsRowView(title: AppStrings.settingsConnectorsFieldScopeLabel) {
                    Picker(AppStrings.settingsConnectorsFieldScopeLabel, selection: $selectedScope) {
                        ForEach(HarnessScope.allCases) { scope in
                            Text(scope.displayBadgeText).tag(scope)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .accessibilityIdentifier(AppAccessibilityIDs.settingsConnectorsScopePicker)
                }
                AppDivider(.horizontal)
                SettingsRowView(title: AppStrings.settingsConnectorsFieldTransportLabel) {
                    Picker(AppStrings.settingsConnectorsFieldTransportLabel, selection: $isStdioTransport) {
                        Text(HarnessTokens.stdioTransportLabel).tag(true)
                        Text(HarnessTokens.httpTransportLabel).tag(false)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .accessibilityIdentifier(AppAccessibilityIDs.settingsConnectorsTransportPicker)
                }
                AppDivider(.horizontal)
                SettingsRowView(title: AppStrings.settingsConnectorsFieldNameLabel) {
                    TextField(AppStrings.settingsConnectorsFieldNamePlaceholder, text: $serverKeyText)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityIdentifier(AppAccessibilityIDs.settingsConnectorsNameField)
                }
                AppDivider(.horizontal)
                SettingsRowView(title: AppStrings.settingsConnectorsFieldCommandOrURLLabel) {
                    TextField(AppStrings.settingsConnectorsFieldCommandOrURLPlaceholder, text: $endpointText)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityIdentifier(AppAccessibilityIDs.settingsConnectorsEndpointField)
                }
                if isStdioTransport {
                    AppDivider(.horizontal)
                    SettingsRowView(title: AppStrings.settingsConnectorsFieldArgsLabel) {
                        TextField(AppStrings.settingsConnectorsFieldArgsPlaceholder, text: $argsText)
                            .textFieldStyle(.roundedBorder)
                            .accessibilityIdentifier(AppAccessibilityIDs.settingsConnectorsArgsField)
                    }
                }
                AppDivider(.horizontal)
                SettingsRowView(title: AppStrings.settingsConnectorsFieldEnvKeysLabel) {
                    TextField(AppStrings.settingsConnectorsFieldEnvKeysPlaceholder, text: $envKeysText)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityIdentifier(AppAccessibilityIDs.settingsConnectorsEnvKeysField)
                }
                ForEach(parsedEnvKeys, id: \.self) { key in
                    AppDivider(.horizontal)
                    SettingsRowView(title: key) {
                        SecureField(AppStrings.settingsConnectorsFieldSecretValuePlaceholder, text: secretBinding(for: key))
                            .textFieldStyle(.roundedBorder)
                            .accessibilityIdentifier(AppAccessibilityIDs.settingsConnectorsSecretInput(key: key))
                    }
                }
                AppDivider(.horizontal)
                HStack {
                    Spacer()
                    Button(AppStrings.settingsConnectorsSaveButton) { saveConnector() }
                        .buttonStyle(.borderedProminent)
                        .disabled(!canSave)
                        .accessibilityIdentifier(AppAccessibilityIDs.settingsConnectorsSaveButton)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(AppAccessibilityIDs.settingsConnectorsAddForm)
        }
    }

    private func secretBinding(for key: String) -> Binding<String> {
        Binding(get: { secretValues[key, default: ""] }, set: { secretValues[key] = $0 })
    }

    private func applyPreset(_ preset: MCPConnectorPresetDescriptor) {
        serverKeyText = preset.id
        switch preset.defaultTransport {
        case let .stdio(cmd, args):
            isStdioTransport = true
            endpointText = cmd
            argsText = args.joined(separator: Tokens.spaceSeparator)
        case let .streamableHTTP(url):
            isStdioTransport = false
            endpointText = url
            argsText = ""
        }
        envKeysText = preset.requiredEnvKeys.joined(separator: Tokens.commaDisplaySeparator)
    }

    private func saveConnector() {
        let key = serverKeyText.trimmingCharacters(in: .whitespacesAndNewlines)
        let endpoint = endpointText.trimmingCharacters(in: .whitespacesAndNewlines)
        let parsedArgs = argsText
            .components(separatedBy: Tokens.spaceSeparator)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let transport: HarnessMCPTransportKind = isStdioTransport
            ? .stdio(command: endpoint, args: parsedArgs)
            : .streamableHTTP(url: endpoint)
        let draft = MCPServerConfigurationDraft(
            serverKey: key,
            scope: selectedScope,
            transport: transport,
            envKeyNames: parsedEnvKeys
        )
        onSaveConnector?(draft, secretValues)
        serverKeyText = ""
        endpointText = ""
        argsText = ""
        envKeysText = ""
        secretValues.removeAll()
    }
}
