// ABOUTME: FeatureOrchestration/Harness/HarnessMCPRibbonView.swift
// ROLE: Нижняя лента MCP-серверов на DSTileDeck + DSTile(size: .l) с добавлением через поповер заголовка.
// BOUNDARIES: Чистый SwiftUI View поверх OrchestrationStore и ModalRouter без прямых вызовов MCPSessionPool.
// CONTEXT: Отображает MCP-серверы с тонами .success/.danger (.neutral при выключенном Toggle), Pin, D&D и паспортом.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Горизонтальная лента MCP-серверов в нижней зоне пульта `Harness Control Deck`.
struct HarnessMCPRibbonView: View {
    @Environment(\.theme) private var theme
    @Environment(OrchestrationStore.self) private var orchestrationStore
    @Environment(ModalRouter.self) private var modalRouter
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    let selectedAgentTag: AgentActorTag

    @State private var popoverServerID: String?

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var orderedServers: [MCPServerSessionSnapshot] {
        orchestrationStore.orderedMCPSnapshots(for: selectedAgentTag)
    }

    var body: some View {
        let servers = orderedServers

        DSTileDeck(
            header: DSTileDeckHeader(
                title: AppStrings.HarnessDeck.zoneMCPTitle(manager: languageManager),
                systemImage: AppSymbols.serverRack,
                countText: "\(servers.count)",
                description: AppStrings.Orchestration.harnessMCPDescription(manager: languageManager),
                addButtonTitle: AppStrings.HarnessDeck.mcpAddServer(manager: languageManager)
            ),
            items: servers,
            emptyState: DSTileDeckEmptyState(
                systemImage: AppSymbols.serverRack,
                title: AppStrings.HarnessDeck.emptyMCP(manager: languageManager)
            ),
            behavior: DSTileDeckBehavior(
                showsPinDragRail: true,
                allowsReorder: true,
                pinTooltip: AppStrings.HarnessDeck.agentPinTooltip(manager: languageManager),
                isPinned: { orchestrationStore.isMCPServerPinned($0.serverID) },
                onTogglePin: { serverID in
                    Task { await orchestrationStore.togglePinMCPServer(serverID) }
                },
                onReorder: { sourceID, targetID in
                    Task { await orchestrationStore.reorderMCPServer(sourceID, before: targetID) }
                },
                onAddAction: {
                    modalRouter.present(.settings(.connectors()))
                }
            ),
            trailingHeader: {
                refreshButton
            }
        ) { snapshot in
            mcpServerTile(snapshot)
        }
        .task(id: orchestrationStore.activeSessionID) {
            await orchestrationStore.syncMCPServers()
        }
        .onChange(of: orchestrationStore.activeSessionID) { _, _ in
            popoverServerID = nil
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.HarnessDeck.mcpZone)
    }

    private var refreshButton: some View {
        Button {
            Task { await orchestrationStore.syncMCPServers() }
        } label: {
            DSButtonLabel(leadingSymbol: AppSymbols.refresh)
        }
        .buttonStyle(.ds(.bare(
            tone: .neutral,
            size: .s,
            behavior: DSButtonBehavior(
                isActive: orchestrationStore.isLoading,
                tooltip: AppStrings.HarnessDeck.mcpSyncTooltip(manager: languageManager)
            )
        )))
        .accessibilityIdentifier(AppAccessibilityIDs.HarnessDeck.mcpSync)
    }

    private func mcpServerTile(_ snapshot: MCPServerSessionSnapshot) -> some View {
        let isEnabled = orchestrationStore.isHarnessEntityEnabled(snapshot.serverID, for: selectedAgentTag)
        let statusTone = theme.tone(for: snapshot.status)
        let tileTone: DSTone = isEnabled ? (statusTone == .danger ? .danger : .success) : .neutral

        return DSTile(
            size: .l,
            tone: tileTone,
            isSelected: popoverServerID == snapshot.serverID
        ) {
            popoverServerID = snapshot.serverID
        } content: {
            DSTileContent(
                model: DSTileModel(
                    titleBadge: .icon(systemImage: AppSymbols.serverRack, tone: tileTone),
                    title: snapshot.serverTitle,
                    subtitle: AppStrings.HarnessDeck.toolsCount(
                        snapshot.discoveredTools.count,
                        manager: languageManager
                    ),
                    subtitleIsMonospaced: false,
                    tags: [
                        DSTileTag(
                            text: AppStrings.mcpStatusBadge(snapshot.status, manager: languageManager),
                            tone: statusTone
                        ),
                        DSTileTag(
                            text: snapshot.transport.shortLabel,
                            tone: .neutral,
                            isMonospaced: true
                        )
                    ],
                    isDimmed: !isEnabled
                ),
                control: .toggle(isOn: isEnabled) {
                    Task {
                        await orchestrationStore.setHarnessEntityEnabled(
                            snapshot.serverID,
                            for: selectedAgentTag,
                            isEnabled: !isEnabled
                        )
                    }
                }
            )
        }
        .popover(
            isPresented: mcpPopoverBinding(for: snapshot.serverID),
            arrowEdge: .top
        ) {
            HarnessMCPServerPopoverView(
                snapshot: snapshot,
                isEnabledForAgent: isEnabled,
                onDismiss: { popoverServerID = nil }
            )
        }
        .accessibilityIdentifier(AppAccessibilityIDs.HarnessDeck.mcpCard(snapshot.serverID))
    }

    private func mcpPopoverBinding(for serverID: String) -> Binding<Bool> {
        Binding(
            get: { popoverServerID == serverID },
            set: { presented in
                if !presented, popoverServerID == serverID {
                    popoverServerID = nil
                }
            }
        )
    }
}
