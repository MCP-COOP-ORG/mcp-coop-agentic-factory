//
//  WorkspaceMCPServerPopoverView.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/Components
//  Всплывающая карточка интроспекции, статуса сессии и быстрой авторизации плитки MCP-сервера (AC-11 / SRP / Zero Magic)
//

import SwiftUI

/// Всплывающее окно быстрой настройки, проверки статуса и ввода секретов для выбранного MCP-сервера (`AC-11`).
struct WorkspaceMCPServerPopoverView: View {
    private enum Tokens {
        static let readOnlyBadge = "[Read-Only]"
        static let destructiveBadge = "[Destructive]"
        static let stderrLabel = "stderr"
        static let newline = "\n"
        static let maxStderrLines = 3
        static let toolsListMaxHeight: CGFloat = 120
    }

    let descriptor: HarnessEntityDescriptor
    let snapshot: MCPServerSessionSnapshot?
    let onSaveSecrets: ([String: String]) -> Void
    let onTestServer: () -> Void
    let onOpenSettings: () -> Void

    @Environment(\.theme) private var theme
    @State private var secretInputs: [String: String] = [:]

    private var requiredEnvKeys: [String] {
        if case let .mcpServer(_, envKeys) = descriptor.payload { return envKeys }
        return snapshot?.requiredEnvKeys ?? []
    }

    private var status: MCPServerRuntimeStatus { snapshot?.status ?? .disconnected }

    private var statusColor: Color {
        switch status {
        case .connected: return theme.statusSuccess
        case .authRequired: return theme.statusWarning
        case .error: return theme.statusError
        case .connecting: return theme.statusInfo
        case .disconnected: return theme.textMuted
        }
    }

    var body: some View {
        let workspaceMetrics = theme.dimensions.workspace
        VStack(alignment: .leading, spacing: workspaceMetrics.modelPopoverSectionSpacing) {
            headerSection
            AppDivider(.horizontal)
            discoveredToolsSection
            if !requiredEnvKeys.isEmpty || status.requiresAuthentication {
                AppDivider(.horizontal)
                secretsInputSection
            }
            if let stderr = snapshot?.recentStderrLines, !stderr.isEmpty {
                AppDivider(.horizontal)
                stderrSection(stderr)
            }
            AppDivider(.horizontal)
            footerActionSection
        }
        .padding(workspaceMetrics.modelPopoverPadding)
        .frame(width: workspaceMetrics.modelPopoverWidth)
        .background(theme.surfaceContent)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.workspaceMCPPopover)
    }

    private var headerSection: some View {
        let tileMetrics = theme.dimensions.tile
        return VStack(alignment: .leading, spacing: tileMetrics.tagVerticalSpacing) {
            HStack(spacing: tileMetrics.topRowItemSpacing) {
                Image(systemName: AppSymbols.connectorPlug)
                    .foregroundStyle(theme.accentTeal)
                Text(descriptor.title)
                    .font(theme.typography.sectionHeader)
                    .foregroundStyle(theme.textPrimary)
                Spacer()
                Text(descriptor.scope.displayBadgeText)
                    .font(theme.typography.tileTag)
                    .foregroundStyle(theme.textSecondary)
                    .padding(.horizontal, tileMetrics.chipHorizontalPadding)
                    .padding(.vertical, tileMetrics.codeBadgeVerticalPadding)
                    .background(theme.surfaceHover)
                    .clipShape(Capsule())
            }
            .accessibilityIdentifier(AppAccessibilityIDs.workspaceMCPPopoverHeader)

            HStack(spacing: tileMetrics.topRowItemSpacing) {
                Text(status.shortBadgeText)
                    .font(theme.typography.tileTag)
                    .foregroundStyle(statusColor)
                    .accessibilityIdentifier(AppAccessibilityIDs.workspaceMCPPopoverStatusBadge)
                Spacer()
                if case let .mcpServer(transport, _) = descriptor.payload {
                    Text(transport.shortLabel)
                        .font(theme.typography.tileTag)
                        .foregroundStyle(theme.textMuted)
                }
            }
        }
    }

    private var discoveredToolsSection: some View {
        let tileMetrics = theme.dimensions.tile
        return VStack(alignment: .leading, spacing: tileMetrics.tagVerticalSpacing) {
            Text(MCPDomainTokens.toolsTagLabel)
                .font(theme.typography.tileTag)
                .foregroundStyle(theme.textSecondary)
            if let tools = snapshot?.discoveredTools, !tools.isEmpty {
                ScrollView(.vertical, showsIndicators: true) {
                    VStack(alignment: .leading, spacing: tileMetrics.tagVerticalSpacing) {
                        ForEach(tools) { tool in
                            HStack(alignment: .top, spacing: tileMetrics.topRowItemSpacing) {
                                Text(tool.toolName)
                                    .font(theme.typography.tileTag)
                                    .foregroundStyle(theme.textPrimary)
                                Spacer()
                                if tool.annotations.readOnlyHint {
                                    Text(Tokens.readOnlyBadge)
                                        .font(theme.typography.tileTag)
                                        .foregroundStyle(theme.statusSuccess)
                                } else if tool.annotations.destructiveHint {
                                    Text(Tokens.destructiveBadge)
                                        .font(theme.typography.tileTag)
                                        .foregroundStyle(theme.statusError)
                                }
                            }
                        }
                    }
                }
                .frame(maxHeight: Tokens.toolsListMaxHeight)
            } else {
                Text(MCPDomainTokens.statusDisconnectedBadge)
                    .font(theme.typography.tileTag)
                    .foregroundStyle(theme.textMuted)
            }
        }
    }

    private var secretsInputSection: some View {
        VStack(alignment: .leading, spacing: theme.dimensions.tile.topRowItemSpacing) {
            Text(AppStrings.settingsConnectorsFieldSecretValueLabel)
                .font(theme.typography.tileTag)
                .foregroundStyle(theme.textSecondary)
            ForEach(requiredEnvKeys, id: \.self) { key in
                SecureField(key, text: binding(for: key))
                    .textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier(AppAccessibilityIDs.settingsConnectorsSecretInput(key: key))
            }
            Button(AppStrings.workspaceMCPPopoverSaveSecretsButton) { onSaveSecrets(secretInputs) }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier(AppAccessibilityIDs.workspaceMCPPopoverSaveSecretsButton)
        }
    }

    private func stderrSection(_ lines: [String]) -> some View {
        let tailText = lines.suffix(Tokens.maxStderrLines).joined(separator: Tokens.newline)
        return VStack(alignment: .leading, spacing: theme.dimensions.tile.tagVerticalSpacing) {
            Text(Tokens.stderrLabel)
                .font(theme.typography.tileTag)
                .foregroundStyle(theme.statusError)
            Text(tailText)
                .font(theme.typography.tileTag)
                .foregroundStyle(theme.textMuted)
                .lineLimit(Tokens.maxStderrLines)
        }
    }

    private var footerActionSection: some View {
        HStack {
            AppIconButton(
                systemImage: AppSymbols.connectorHealthCheck,
                tooltip: AppStrings.settingsConnectorsHealthCheckTooltip,
                action: onTestServer
            )
            .accessibilityIdentifier(AppAccessibilityIDs.workspaceMCPPopoverHealthCheckButton)
            Spacer()
            Button(AppStrings.workspaceMCPPopoverOpenSettingsButton, action: onOpenSettings)
                .font(theme.typography.tileTag)
                .buttonStyle(.plain)
                .foregroundStyle(theme.accentTeal)
                .accessibilityIdentifier(AppAccessibilityIDs.workspaceMCPPopoverOpenSettingsButton)
        }
    }

    private func binding(for key: String) -> Binding<String> {
        Binding(get: { secretInputs[key, default: ""] }, set: { secretInputs[key] = $0 })
    }
}
