//
//  PromptConnectorsResourcePickerSheet.swift
//  MCP Coop: Agentic Factory
//  Features/PromptComposer/Components
//  Модальный лист выбора и прикрепления ресурсов из подключённых MCP-коннекторов (AC-12 / SRP / Zero Magic)
//

import SwiftUI

/// Модальный лист выбора обнаруженных MCP-ресурсов для прикрепления в контекст промпта (`AC-12`).
public struct PromptConnectorsResourcePickerSheet: View {
    private enum Metrics {
        static let sheetWidth: CGFloat = 540
        static let sheetHeight: CGFloat = 420
        static let uriLineLimit: Int = 1
    }

    public let resources: [MCPDiscoveredResourceDescriptor]
    public let onAttach: (String, String) -> Void
    public let onOpenSettings: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @State private var searchText: String = ""

    public init(
        resources: [MCPDiscoveredResourceDescriptor],
        onAttach: @escaping (String, String) -> Void,
        onOpenSettings: @escaping () -> Void
    ) {
        self.resources = resources
        self.onAttach = onAttach
        self.onOpenSettings = onOpenSettings
    }

    private var filteredResources: [MCPDiscoveredResourceDescriptor] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return resources }
        return resources.filter {
            $0.name.lowercased().contains(query)
                || $0.uri.lowercased().contains(query)
                || $0.serverTitle.lowercased().contains(query)
                || ($0.description?.lowercased().contains(query) ?? false)
        }
    }

    public var body: some View {
        VStack(spacing: .zero) {
            headerBar
            AppDivider(.horizontal)
            searchBar
            AppDivider(.horizontal)
            contentList
        }
        .frame(width: Metrics.sheetWidth, height: Metrics.sheetHeight)
        .background(theme.surfaceContent)
        .clipShape(RoundedRectangle(cornerRadius: theme.dimensions.settings.cornerRadius, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.workspacePromptConnectorsResourceSheet)
    }

    private var headerBar: some View {
        let settingsMetrics = theme.dimensions.settings
        return HStack {
            Text(AppStrings.workspacePromptConnectorsPickerTitle)
                .font(theme.typography.sectionHeader)
                .foregroundStyle(theme.textPrimary)
            Spacer()
            AppIconButton(
                systemImage: AppSymbols.close,
                tooltip: AppStrings.closeModalTooltip,
                action: { dismiss() }
            )
            .accessibilityIdentifier(AppAccessibilityIDs.workspacePromptConnectorsResourceCloseButton)
        }
        .padding(.horizontal, settingsMetrics.headerHorizontalPadding)
        .padding(.vertical, settingsMetrics.headerBottomPadding)
    }

    private var searchBar: some View {
        let settingsMetrics = theme.dimensions.settings
        return HStack(spacing: settingsMetrics.modelProviderChipSpacing) {
            Image(systemName: AppSymbols.search)
                .foregroundStyle(theme.textMuted)
            TextField(AppStrings.workspacePromptConnectorsPickerSearchPlaceholder, text: $searchText)
                .textFieldStyle(.plain)
                .font(theme.typography.body)
                .accessibilityIdentifier(AppAccessibilityIDs.workspacePromptConnectorsResourceSearchField)
            if !searchText.isEmpty {
                AppIconButton(
                    systemImage: AppSymbols.clearText,
                    tooltip: AppStrings.closeModalTooltip,
                    variant: .minimal,
                    action: { searchText = "" }
                )
            }
        }
        .padding(.horizontal, settingsMetrics.headerHorizontalPadding)
        .padding(.vertical, settingsMetrics.modelTableRowVerticalPadding)
    }

    private var contentList: some View {
        let settingsMetrics = theme.dimensions.settings
        return Group {
            if filteredResources.isEmpty {
                emptyStateView
            } else {
                ScrollView(.vertical, showsIndicators: true) {
                    LazyVStack(spacing: settingsMetrics.modelProviderChipSpacing) {
                        ForEach(filteredResources) { resource in
                            resourceRowView(resource)
                        }
                    }
                    .padding(settingsMetrics.headerHorizontalPadding)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyStateView: some View {
        let settingsMetrics = theme.dimensions.settings
        return VStack(spacing: settingsMetrics.modelFormFieldSpacing) {
            Spacer()
            Image(systemName: AppSymbols.connectorPlug)
                .font(theme.typography.pageTitle)
                .foregroundStyle(theme.textMuted)
            Text(AppStrings.workspacePromptConnectorsPickerEmptyState)
                .font(theme.typography.body)
                .foregroundStyle(theme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, settingsMetrics.contentPadding)
                .accessibilityIdentifier(AppAccessibilityIDs.workspacePromptConnectorsResourceEmptyState)
            Button(AppStrings.workspaceMCPPopoverOpenSettingsButton) {
                dismiss()
                onOpenSettings()
            }
            .buttonStyle(.bordered)
            Spacer()
        }
    }

    private func resourceRowView(_ resource: MCPDiscoveredResourceDescriptor) -> some View {
        let settingsMetrics = theme.dimensions.settings
        return HStack(spacing: settingsMetrics.modelProviderChipSpacing) {
            Image(systemName: AppSymbols.artifactAttachment)
                .foregroundStyle(theme.accentTeal)
            VStack(alignment: .leading, spacing: theme.dimensions.tile.tagVerticalSpacing) {
                HStack(spacing: settingsMetrics.modelProviderChipSpacing) {
                    Text(resource.name)
                        .font(theme.typography.tileTitle)
                        .foregroundStyle(theme.textPrimary)
                    Text(resource.serverTitle)
                        .font(theme.typography.tileTag)
                        .foregroundStyle(theme.textSecondary)
                        .padding(.horizontal, settingsMetrics.modelProviderChipHorizontalPadding)
                        .padding(.vertical, settingsMetrics.modelProviderChipVerticalPadding)
                        .background(theme.surfaceHover)
                        .clipShape(Capsule())
                }
                Text(resource.uri)
                    .font(theme.typography.tileTag)
                    .foregroundStyle(theme.textMuted)
                    .lineLimit(Metrics.uriLineLimit)
            }
            Spacer()
            Button(AppStrings.workspacePromptAddContextConnectorsTitle) {
                dismiss()
                onAttach(resource.serverID, resource.uri)
            }
            .buttonStyle(.borderedProminent)
            .font(theme.typography.tileTag)
        }
        .padding(.horizontal, settingsMetrics.cardRowHorizontalPadding)
        .padding(.vertical, settingsMetrics.modelTableRowVerticalPadding)
        .background(theme.surfaceSidebar)
        .clipShape(RoundedRectangle(cornerRadius: settingsMetrics.cardCornerRadius, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.workspacePromptConnectorsResourceRow(id: resource.id))
    }
}
