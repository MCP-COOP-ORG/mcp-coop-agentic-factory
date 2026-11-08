//
//  ConnectorsSettingsFormComponents.swift
//  MCP Coop: Agentic Factory
//  Features/Settings/Components
//  Переиспользуемые компоненты вкладки Settings -> Connectors: строка подключённого MCP-сервера и витрина пресетов (AC-10 / SRP / Zero Magic)
//

import SwiftUI

/// Строка подключённого или обнаруженного MCP-сервера в таблице `Settings -> Connectors` (`AC-10`).
struct ConnectorServerRowView: View {
    let server: HarnessEntityDescriptor
    let snapshot: MCPServerSessionSnapshot?
    let onTest: () -> Void
    let onDelete: () -> Void

    @Environment(\.theme) private var theme

    private var status: MCPServerRuntimeStatus {
        snapshot?.status ?? .disconnected
    }

    private var statusColor: Color {
        switch status {
        case .connected:
            return theme.statusSuccess
        case .authRequired:
            return theme.statusWarning
        case .error:
            return theme.statusError
        case .connecting:
            return theme.statusInfo
        case .disconnected:
            return theme.textMuted
        }
    }

    private var statusIcon: String {
        switch status {
        case .connected:
            return AppSymbols.connectorHealthy
        case .authRequired:
            return AppSymbols.connectorAuthRequired
        case .error:
            return AppSymbols.connectorError
        case .connecting:
            return AppSymbols.connectorConnecting
        case .disconnected:
            return AppSymbols.connectorPlug
        }
    }

    private var toolsCountBadge: String? {
        guard let snapshot, !snapshot.discoveredTools.isEmpty else { return nil }
        return "\(MCPDomainTokens.toolsTagLabel) (\(snapshot.discoveredTools.count))"
    }

    var body: some View {
        let settingsMetrics = theme.dimensions.settings
        HStack(spacing: settingsMetrics.modelTableColumnSpacing) {
            Image(systemName: statusIcon)
                .font(theme.typography.body)
                .foregroundStyle(statusColor)
                .frame(width: theme.dimensions.sidebar.iconSlotSize)

            VStack(alignment: .leading, spacing: theme.dimensions.tile.tagVerticalSpacing) {
                HStack(spacing: settingsMetrics.modelProviderChipSpacing) {
                    Text(server.title)
                        .font(theme.typography.tileTitle)
                        .foregroundStyle(theme.textPrimary)

                    Text(server.scope.displayBadgeText)
                        .font(theme.typography.tileTag)
                        .foregroundStyle(theme.textSecondary)
                        .padding(.horizontal, settingsMetrics.modelProviderChipHorizontalPadding)
                        .padding(.vertical, settingsMetrics.modelProviderChipVerticalPadding)
                        .background(theme.surfaceHover)
                        .clipShape(Capsule())

                    if let toolsCountBadge {
                        Text(toolsCountBadge)
                            .font(theme.typography.tileTag)
                            .foregroundStyle(theme.accentTeal)
                            .padding(.horizontal, settingsMetrics.modelProviderChipHorizontalPadding)
                            .padding(.vertical, settingsMetrics.modelProviderChipVerticalPadding)
                            .background(theme.accentTeal.opacity(AppAnimations.tileSelectedTintOpacity))
                            .clipShape(Capsule())
                    }
                }

                Text(status.shortBadgeText)
                    .font(theme.typography.tileTag)
                    .foregroundStyle(statusColor)
            }

            Spacer(minLength: settingsMetrics.modelTableColumnSpacing)

            HStack(spacing: theme.dimensions.common.iconGroupSpacing) {
                AppIconButton(
                    systemImage: AppSymbols.connectorHealthCheck,
                    tooltip: AppStrings.settingsConnectorsHealthCheckTooltip,
                    action: onTest
                )
                .accessibilityIdentifier(AppAccessibilityIDs.settingsConnectorsRowHealthCheckButton(id: server.id))

                AppIconButton(
                    systemImage: AppSymbols.delete,
                    tooltip: AppStrings.settingsConnectorsDeleteTooltip,
                    action: onDelete
                )
                .accessibilityIdentifier(AppAccessibilityIDs.settingsConnectorsRowDeleteButton(id: server.id))
            }
        }
        .padding(.vertical, settingsMetrics.modelTableRowVerticalPadding)
        .padding(.horizontal, settingsMetrics.cardRowHorizontalPadding)
        .background(theme.surfaceSidebar)
        .clipShape(RoundedRectangle(cornerRadius: settingsMetrics.cardCornerRadius, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.settingsConnectorsRow(id: server.id))
    }
}

/// Горизонтальная витрина карточек популярных пресетов MCP (`AC-10`).
struct ConnectorPresetChipsBarView: View {
    private enum Metrics {
        static let cardWidth: CGFloat = 220
        static let cardHeight: CGFloat = 110
        static let summaryLineLimit: Int = 2
    }

    let presets: [MCPConnectorPresetDescriptor]
    let onSelectPreset: (MCPConnectorPresetDescriptor) -> Void

    @Environment(\.theme) private var theme

    var body: some View {
        let settingsMetrics = theme.dimensions.settings
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: settingsMetrics.modelFormFieldSpacing) {
                ForEach(presets) { preset in
                    Button(action: { onSelectPreset(preset) }) {
                        VStack(alignment: .leading, spacing: settingsMetrics.modelProviderChipSpacing) {
                            HStack(spacing: settingsMetrics.modelProviderChipSpacing) {
                                Image(systemName: preset.symbolName)
                                    .font(theme.typography.tileTitle)
                                    .foregroundStyle(theme.accentTeal)

                                Text(preset.title)
                                    .font(theme.typography.tileTitle)
                                    .foregroundStyle(theme.textPrimary)
                            }

                            Text(preset.summary)
                                .font(theme.typography.tileTag)
                                .foregroundStyle(theme.textSecondary)
                                .lineLimit(Metrics.summaryLineLimit)
                                .multilineTextAlignment(.leading)

                            HStack {
                                Text(preset.defaultTransport.shortLabel)
                                    .font(theme.typography.tileTag)
                                    .foregroundStyle(theme.textMuted)
                                    .padding(.horizontal, settingsMetrics.modelProviderChipHorizontalPadding)
                                    .padding(.vertical, settingsMetrics.modelProviderChipVerticalPadding)
                                    .background(theme.surfaceHover)
                                    .clipShape(Capsule())

                                Spacer()
                            }
                        }
                        .padding(settingsMetrics.modelFormFieldSpacing)
                        .frame(width: Metrics.cardWidth, height: Metrics.cardHeight, alignment: .topLeading)
                        .background(theme.surfaceSidebar)
                        .clipShape(RoundedRectangle(cornerRadius: settingsMetrics.cardCornerRadius, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: settingsMetrics.cardCornerRadius, style: .continuous)
                                .stroke(theme.borderSubtle, lineWidth: theme.dimensions.dividerThickness)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier(AppAccessibilityIDs.settingsConnectorsPresetCard(id: preset.id))
                }
            }
            .padding(.vertical, settingsMetrics.modelProviderChipVerticalPadding)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.settingsConnectorsPresetsGrid)
    }
}
