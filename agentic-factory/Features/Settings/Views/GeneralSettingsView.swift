//
//  GeneralSettingsView.swift
//  MCP Coop: Agentic Factory
//  Features/Settings/Views
//  Контент вкладки настроек «General»: карточка «Sandbox & Micro-VM Runtime» с выбором гибридной политики маршрутизации и управлением локальным гостевым образом Linux Micro-VM (SDD con-runtime-microvm-shadow AC-7 / AttributeGraph-friendly / Zero Magic)
//

import SwiftUI

/// Представление контента раздела настроек «General» (`AC-7`).
/// Заголовок и подзаголовок страницы рендерятся централизованно через `SettingsPageHeaderView` в `SettingsModalView`.
@MainActor
struct GeneralSettingsView: View {
    var routingPolicy: SandboxRoutingPolicy = .autoHybrid
    var microVMStatus: MicroVMRuntimeStatus = .notInstalled
    var onSelectRoutingPolicy: ((SandboxRoutingPolicy) -> Void)? = nil
    var onDownloadRuntime: (() -> Void)? = nil
    var onRemoveRuntime: (() -> Void)? = nil

    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: theme.dimensions.settingsContentSpacing) {
            SettingsSectionCardView(title: AppStrings.settingsSandboxRuntimeCardTitle) {
                VStack(alignment: .leading, spacing: theme.dimensions.settingsHeaderSubtitleSpacing) {
                    Text(AppStrings.settingsSandboxRuntimeCardSubtitle)
                        .font(theme.typography.tileTag)
                        .foregroundStyle(theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, theme.dimensions.settingsCardRowHorizontalPadding)
                .padding(.vertical, theme.dimensions.settingsCardRowVerticalPadding)

                AppDivider(.horizontal)

                SandboxRoutingPolicyRowView(
                    routingPolicy: routingPolicy,
                    onSelectRoutingPolicy: onSelectRoutingPolicy
                )

                AppDivider(.horizontal)

                MicroVMRuntimeLifecycleRowView(
                    status: microVMStatus,
                    onDownload: onDownloadRuntime,
                    onRemove: onRemoveRuntime
                )
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(AppAccessibilityIDs.settingsSandboxRuntimeCard)
        }
    }
}

// MARK: - Изолированные подкомпоненты AttributeGraph (SRP / Zero AnyView)

/// Секция выбора политики маршрутизации `SandboxRoutingPolicy` с динамическим пояснением выбранного режима (`AC-7`).
private struct SandboxRoutingPolicyRowView: View {
    let routingPolicy: SandboxRoutingPolicy
    let onSelectRoutingPolicy: ((SandboxRoutingPolicy) -> Void)?

    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: theme.dimensions.settingsHeaderSubtitleSpacing) {
            HStack {
                Text(AppStrings.settingsSandboxRoutingPolicyLabel)
                    .font(theme.typography.body)
                    .foregroundStyle(theme.textPrimary)

                Spacer()

                Picker(
                    AppStrings.settingsSandboxRoutingPolicyLabel,
                    selection: Binding(
                        get: { routingPolicy },
                        set: { newPolicy in onSelectRoutingPolicy?(newPolicy) }
                    )
                ) {
                    ForEach(SandboxRoutingPolicy.allCases) { policy in
                        Text(AppStrings.settingsSandboxRoutingTitle(for: policy))
                            .tag(policy)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                .accessibilityIdentifier(AppAccessibilityIDs.settingsSandboxRoutingPicker)
            }

            Text(AppStrings.settingsSandboxRoutingDescription(for: routingPolicy))
                .font(theme.typography.tileTag)
                .foregroundStyle(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, theme.dimensions.settingsCardRowHorizontalPadding)
        .padding(.vertical, theme.dimensions.settingsCardRowVerticalPadding)
    }
}

/// Строка статуса, индикатора прогресса и кнопок загрузки/удаления локального образа `Micro-VM` (`AC-1`, `AC-7`).
private struct MicroVMRuntimeLifecycleRowView: View {
    let status: MicroVMRuntimeStatus
    let onDownload: (() -> Void)?
    let onRemove: (() -> Void)?

    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: theme.dimensions.settingsHeaderSubtitleSpacing) {
            HStack(spacing: theme.dimensions.sidebarRowIconTextSpacing) {
                Image(systemName: AppSymbols.microVMContainer)
                    .font(theme.typography.tileAccessoryIcon)
                    .foregroundStyle(theme.accentTeal)

                Text(AppStrings.settingsMicroVMRuntimeRowTitle)
                    .font(theme.typography.body)
                    .foregroundStyle(theme.textPrimary)

                MicroVMStatusBadgeView(status: status)

                Spacer()

                lifecycleActionControl
            }

            if case let .downloading(progress) = status {
                ProgressView(value: min(max(progress, 0.0), 1.0), total: 1.0)
                    .progressViewStyle(.linear)
            }

            if case let .failed(message) = status, !message.isEmpty {
                Text(message)
                    .font(theme.typography.tileTag)
                    .foregroundStyle(theme.statusError)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, theme.dimensions.settingsCardRowHorizontalPadding)
        .padding(.vertical, theme.dimensions.settingsCardRowVerticalPadding)
    }

    @ViewBuilder
    private var lifecycleActionControl: some View {
        switch status {
        case .notInstalled, .failed:
            Button(action: { onDownload?() }) {
                Label(AppStrings.settingsMicroVMDownloadButton, systemImage: AppSymbols.microVMDownload)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            .accessibilityIdentifier(AppAccessibilityIDs.settingsMicroVMDownloadButton)

        case .downloading:
            ProgressView()
                .controlSize(.small)

        case .ready:
            Button(action: { onRemove?() }) {
                Label(AppStrings.settingsMicroVMRemoveButton, systemImage: AppSymbols.microVMRemove)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .accessibilityIdentifier(AppAccessibilityIDs.settingsMicroVMRemoveButton)
        }
    }
}

/// Компактная плашка статуса гостевого образа `Micro-VM` (`Not Installed` / `Downloading %` / `Ready MB` / `Error`).
private struct MicroVMStatusBadgeView: View, Equatable {
    let status: MicroVMRuntimeStatus

    @Environment(\.theme) private var theme

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.status == rhs.status
    }

    private var accentColor: Color {
        switch status {
        case .notInstalled: theme.textMuted
        case .downloading: theme.statusInfo
        case .ready: theme.statusSuccess
        case .failed: theme.statusError
        }
    }

    var body: some View {
        let tileMetrics = theme.dimensions.tile
        Text(AppStrings.settingsMicroVMStatusBadgeText(for: status))
            .font(theme.typography.tileTag)
            .foregroundStyle(accentColor)
            .contentTransition(.numericText())
            .padding(.horizontal, tileMetrics.chipHorizontalPadding)
            .padding(.vertical, tileMetrics.codeBadgeVerticalPadding)
            .background(accentColor.opacity(AppAnimations.tileChipFillOpacity))
            .clipShape(RoundedRectangle(cornerRadius: tileMetrics.chipCornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: tileMetrics.chipCornerRadius, style: .continuous)
                    .strokeBorder(
                        accentColor.opacity(AppAnimations.tileChipBorderOpacity),
                        lineWidth: theme.dimensions.dividerThickness
                    )
            )
            .accessibilityIdentifier(AppAccessibilityIDs.settingsMicroVMStatusBadge)
    }
}

#Preview {
    let theme = WarmGraphiteTheme()
    return VStack(alignment: .leading, spacing: theme.dimensions.settingsContentSpacing) {
        SettingsPageHeaderView(section: .general)
        GeneralSettingsView()
    }
    .padding(theme.dimensions.settingsContentPadding)
    .frame(width: theme.dimensions.settingsMinWidth, alignment: .leading)
    .background(theme.surfaceContent)
    .appTheme(theme)
}
