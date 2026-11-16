// ABOUTME: FeatureOrchestration/Harness/HarnessAndMCPWidget.swift
// ROLE: Autonomous widget for Harness capabilities (Rules, Skills, Hooks) and MCP Connector sessions.
// BOUNDARIES: Pure SwiftUI view reading OrchestrationStore and ModalRouter; zero direct filesystem or MCP SDK calls.
// CONTEXT: spec/swift6-modular-architecture-sdd.md (Section 4, FeatureOrchestration)

import DesignSystem
import Domain
import PresentationState
package import SwiftUI

private enum Symbols {
    static let refresh = "arrow.clockwise"
    static let trash = "trash"
    static let hook = "bolt.horizontal"
}

/// Displays toggleable workspace/global Harness items and live MCP connector sessions.
package struct HarnessAndMCPWidget: View {
    @Environment(OrchestrationStore.self) private var orchestrationStore
    @Environment(ModalRouter.self) private var modalRouter
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    package init() {}

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var sortedMCPSnapshots: [MCPServerSessionSnapshot] {
        orchestrationStore.mcpSnapshotsByServerID.values.sorted {
            $0.serverTitle.localizedCaseInsensitiveCompare($1.serverTitle) == .orderedAscending
        }
    }

    package var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.xl) {
                harnessSection
                DSDivider()
                mcpSection
            }
            .padding(DSSpacing.lg)
        }
    }

    private var harnessSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.md) {
            Text(AppStrings.Orchestration.harnessSectionTitle(manager: languageManager))
                .font(DSTypography.sectionTitle)
                .foregroundStyle(theme.textPrimary)

            if let catalog = orchestrationStore.harnessCatalog,
               !(catalog.rules.isEmpty && catalog.skills.isEmpty && catalog.hooks.isEmpty) {
                VStack(alignment: .leading, spacing: DSSpacing.md) {
                    if !catalog.rules.isEmpty {
                        harnessGroup(
                            title: AppStrings.Orchestration.harnessRulesGroup(manager: languageManager),
                            items: catalog.rules,
                            symbol: AppSymbols.document
                        )
                    }
                    if !catalog.skills.isEmpty {
                        harnessGroup(
                            title: AppStrings.Orchestration.harnessSkillsGroup(manager: languageManager),
                            items: catalog.skills,
                            symbol: AppSymbols.sparkles
                        )
                    }
                    if !catalog.hooks.isEmpty {
                        harnessGroup(
                            title: AppStrings.Orchestration.harnessHooksGroup(manager: languageManager),
                            items: catalog.hooks,
                            symbol: Symbols.hook
                        )
                    }
                }
            } else {
                DSEmptyState(
                    systemImage: AppSymbols.sparkles,
                    title: AppStrings.Orchestration.harnessEmptyTitle(manager: languageManager),
                    subtitle: AppStrings.Orchestration.harnessEmptySubtitle(manager: languageManager)
                )
            }
        }
    }

    private func harnessGroup(
        title: String,
        items: [HarnessEntityDescriptor],
        symbol: String
    ) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            Text(title)
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textSecondary)

            ForEach(items) { item in
                let isEnabled = orchestrationStore.isHarnessEntityEnabled(item.id)
                DSTreeRow(
                    title: item.title,
                    subtitle: item.sourceDisplayPath,
                    systemImage: symbol,
                    badgeText: item.scope.displayBadgeText,
                    tone: isEnabled ? .accent : .neutral,
                    accessibilityID: AppAccessibilityIDs.Orchestration.harnessRow(item.id),
                    onSelect: {
                        Task {
                            await orchestrationStore.toggleHarnessEntity(item.id)
                        }
                    }
                ) {
                    DSToggle(
                        title: "",
                        isOn: Binding(
                            get: { orchestrationStore.isHarnessEntityEnabled(item.id) },
                            set: { newValue in
                                Task {
                                    await orchestrationStore.setHarnessEntityEnabled(item.id, isEnabled: newValue)
                                }
                            }
                        ),
                        accessibilityID: AppAccessibilityIDs.Orchestration.harnessToggle(item.id)
                    )
                }
                .optionalHelp(item.formattedInfoTooltip())
            }
        }
    }

    private var mcpSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.md) {
            HStack(spacing: DSSpacing.sm) {
                Text(AppStrings.Orchestration.mcpSectionTitle(manager: languageManager))
                    .font(DSTypography.sectionTitle)
                    .foregroundStyle(theme.textPrimary)

                Spacer()

                DSButton(
                    title: AppStrings.Orchestration.mcpSyncButton(manager: languageManager),
                    leadingSymbol: Symbols.refresh,
                    variant: .secondary,
                    size: .compact,
                    isLoading: orchestrationStore.isLoading,
                    accessibilityID: AppAccessibilityIDs.Orchestration.mcpSyncButton
                ) {
                    Task {
                        await orchestrationStore.syncMCPServers()
                    }
                }

                DSButton(
                    title: AppStrings.Orchestration.mcpAddConnectorButton(manager: languageManager),
                    leadingSymbol: AppSymbols.plus,
                    variant: .primary,
                    size: .compact,
                    accessibilityID: AppAccessibilityIDs.Orchestration.mcpAddButton
                ) {
                    modalRouter.present(.mcpConnectorEditor(nil))
                }
            }

            if sortedMCPSnapshots.isEmpty {
                DSEmptyState(
                    systemImage: AppSymbols.serverRack,
                    title: AppStrings.Orchestration.mcpEmptyTitle(manager: languageManager),
                    subtitle: AppStrings.Orchestration.mcpEmptySubtitle(manager: languageManager)
                )
            } else {
                VStack(spacing: DSSpacing.sm) {
                    ForEach(sortedMCPSnapshots) { snapshot in
                        mcpConnectorCard(snapshot)
                    }
                }
            }
        }
    }

    private func mcpConnectorCard(_ snapshot: MCPServerSessionSnapshot) -> some View {
        let statusTone = theme.tone(for: snapshot.status)
        let statusText = AppStrings.mcpStatusBadge(snapshot.status, manager: languageManager)
        let toolsLabel = "\(snapshot.discoveredTools.count) \(AppStrings.Orchestration.mcpToolsTag(manager: languageManager))"

        return DSSurfaceCard(padding: DSSpacing.md) {
            HStack(alignment: .center, spacing: DSSpacing.md) {
                Image(systemName: AppSymbols.serverRack)
                    .font(DSTypography.cardTitle)
                    .foregroundStyle(theme.foregroundColor(for: statusTone))

                VStack(alignment: .leading, spacing: DSSpacing.xxs) {
                    HStack(spacing: DSSpacing.xs) {
                        Text(snapshot.serverTitle)
                            .font(DSTypography.bodyMedium)
                            .foregroundStyle(theme.textPrimary)
                        DSBadge(text: statusText, tone: statusTone)
                        DSBadge(text: snapshot.transport.shortLabel, tone: .neutral, isMonospaced: true)
                    }

                    HStack(spacing: DSSpacing.sm) {
                        Text(snapshot.scope.displayBadgeText)
                            .font(DSTypography.caption)
                            .foregroundStyle(theme.textSecondary)
                        Text(toolsLabel)
                            .font(DSTypography.caption)
                            .foregroundStyle(theme.textMuted)
                    }
                }

                Spacer()

                DSIconButton(
                    systemImage: Symbols.trash,
                    tooltip: AppStrings.Orchestration.mcpDeleteConnectorButton(manager: languageManager),
                    variant: .ghost,
                    size: .compact,
                    accessibilityID: AppAccessibilityIDs.Orchestration.mcpDeleteButton(snapshot.serverID)
                ) {
                    Task {
                        await orchestrationStore.deleteMCPServer(serverID: snapshot.serverID)
                    }
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                let draft = HarnessMCPServerDescriptor(
                    serverKey: snapshot.serverTitle,
                    scope: snapshot.scope,
                    transport: snapshot.transport,
                    envKeyNames: snapshot.requiredEnvKeys
                )
                modalRouter.present(.mcpConnectorEditor(draft))
            }
        }
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.mcpCard(snapshot.serverID))
    }
}
