// ABOUTME: FeatureOrchestration/Harness/HarnessMCPRibbonView.swift
// ROLE: Нижняя зона (Зона 5) пульта Harness Control Deck — горизонтальная лента MCP с двойным + Add, Pin и DnD.
// BOUNDARIES: Чистый SwiftUI View поверх OrchestrationStore и ModalRouter без прямых вызовов MCPSessionPool.
// CONTEXT: Отображает серверы в 3-групповом порядке (Pinned → Active → Inactive) с привязкой к выбранному агенту.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Горизонтальная лента MCP-серверов в нижней зоне пульта `Harness Control Deck`.
struct HarnessMCPRibbonView: View {
    private enum LayoutTokens {
        static let cardWidth: CGFloat = DSControlMetrics.ribbonCardWidth
        static let addCardWidth: CGFloat = 64
    }

    @Environment(\.theme) private var theme
    @Environment(OrchestrationStore.self) private var orchestrationStore
    @Environment(ModalRouter.self) private var modalRouter
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    let selectedAgentTag: AgentActorTag
    let coordinateSpaceName: String
    let cardHeight: CGFloat
    let headerHeight: CGFloat
    let onHoverMCPChanged: ((MCPServerSessionSnapshot, CGRect)?) -> Void

    @State private var hoveredServerID: String?
    @State private var dropTargetServerID: String?
    @State private var popoverServerID: String?

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var orderedServers: [MCPServerSessionSnapshot] {
        orchestrationStore.orderedMCPSnapshots(for: selectedAgentTag)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            sectionHeader

            if orderedServers.isEmpty {
                HStack(spacing: DSSpacing.sm) {
                    addServerCard(accessibilityID: AppAccessibilityIDs.HarnessDeck.mcpAddLeading)
                    DSSurfaceCard(padding: .zero) {
                        HStack(spacing: DSSpacing.sm) {
                            Image(systemName: AppSymbols.serverRack)
                                .font(DSTypography.bodyMedium)
                                .foregroundStyle(theme.textMuted)
                            Text(AppStrings.HarnessDeck.emptyMCP(manager: languageManager))
                                .font(DSTypography.caption)
                                .foregroundStyle(theme.textMuted)
                        }
                        .frame(maxWidth: .infinity, minHeight: cardHeight, maxHeight: cardHeight, alignment: .center)
                    }
                }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: DSSpacing.sm) {
                        addServerCard(accessibilityID: AppAccessibilityIDs.HarnessDeck.mcpAddLeading)

                        ForEach(orderedServers) { snapshot in
                            mcpServerCard(snapshot)
                        }

                        addServerCard(accessibilityID: AppAccessibilityIDs.HarnessDeck.mcpAddTrailing)
                    }
                }
            }
        }
        .onChange(of: orchestrationStore.activeSessionID) { _, _ in
            popoverServerID = nil
        }
        .accessibilityIdentifier(AppAccessibilityIDs.HarnessDeck.mcpZone)
    }

    private var sectionHeader: some View {
        HStack(spacing: DSSpacing.xs) {
            Image(systemName: AppSymbols.serverRack)
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textSecondary)
            Text(AppStrings.HarnessDeck.zoneMCPTitle(manager: languageManager))
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textSecondary)
            DSBadge(
                text: "\(orderedServers.count)",
                tone: .neutral,
                isMonospaced: true
            )
            Spacer(minLength: DSSpacing.sm)
            Button {
                Task {
                    await orchestrationStore.syncMCPServers()
                }
            } label: {
                DSButtonLabel(leadingSymbol: AppSymbols.refresh)
            }
            .buttonStyle(.ds(.bare(
                tone: .neutral,
                size: .m,
                behavior: DSButtonBehavior(
                    isActive: orchestrationStore.isLoading,
                    tooltip: AppStrings.HarnessDeck.mcpSyncTooltip(manager: languageManager)
                )
            )))
            .accessibilityIdentifier(AppAccessibilityIDs.HarnessDeck.mcpSync)
        }
        .frame(height: headerHeight)
    }

    private func addServerCard(accessibilityID: String) -> some View {
        Button {
            modalRouter.present(.settings(.connectors()))
        } label: {
            VStack(spacing: DSSpacing.xxs) {
                Image(systemName: AppSymbols.plus)
                    .font(DSTypography.bodyMedium)
                    .foregroundStyle(theme.accentPrimary)
                Text(AppStrings.HarnessDeck.mcpAddServer(manager: languageManager))
                    .font(DSTypography.microBadge)
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
            }
            .frame(width: LayoutTokens.addCardWidth, height: cardHeight)
            .background(
                RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                    .strokeBorder(
                        theme.borderSubtle,
                        style: StrokeStyle(lineWidth: DSStroke.subtle, dash: [DSSpacing.xs, DSSpacing.xxs])
                    )
            )
            .contentShape(.rect(cornerRadius: DSRadius.md))
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .pointingHandCursor()
        .accessibilityIdentifier(accessibilityID)
    }

    private func mcpServerCard(_ snapshot: MCPServerSessionSnapshot) -> some View {
        let isHovered = hoveredServerID == snapshot.serverID
        let isDropTarget = dropTargetServerID == snapshot.serverID
        let isPinned = orchestrationStore.isMCPServerPinned(snapshot.serverID)
        let isEnabled = orchestrationStore.isHarnessEntityEnabled(snapshot.serverID, for: selectedAgentTag)
        let statusTone = theme.tone(for: snapshot.status)

        return mcpCardSurface(
            snapshot,
            isHovered: isHovered,
            isPinned: isPinned,
            statusTone: statusTone,
            isEnabled: isEnabled
        )
        .harnessInteractiveRibbonCard(
            itemID: snapshot.serverID,
            isHovered: isHovered,
            isDropTarget: isDropTarget,
            interaction: HarnessRibbonCardInteraction(
                coordinateSpaceName: coordinateSpaceName,
                onTap: { popoverServerID = snapshot.serverID },
                onHoverChanged: { hovering, rect in
                    hoveredServerID = hovering ? snapshot
                        .serverID : (hoveredServerID == snapshot.serverID ? nil : hoveredServerID)
                    onHoverMCPChanged(hovering ? (snapshot, rect) : nil)
                },
                onDropTargetChanged: { targeted in
                    if targeted {
                        dropTargetServerID = snapshot.serverID
                    } else if dropTargetServerID == snapshot.serverID {
                        dropTargetServerID = nil
                    }
                },
                onDropItem: { sourceID in
                    Task {
                        await orchestrationStore.reorderMCPServer(sourceID, before: snapshot.serverID)
                    }
                }
            )
        )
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

    private func mcpCardSurface(
        _ snapshot: MCPServerSessionSnapshot,
        isHovered: Bool,
        isPinned: Bool,
        statusTone: DSTone,
        isEnabled: Bool
    ) -> some View {
        DSSurfaceCard(padding: .zero) {
            HStack(spacing: .zero) {
                DSCardDragPinRail(
                    isPinned: isPinned,
                    isHovered: isHovered,
                    pinTooltip: AppStrings.HarnessDeck.agentPinTooltip(manager: languageManager),
                    pinAccessibilityID: AppAccessibilityIDs.HarnessDeck.mcpPin(snapshot.serverID)
                ) {
                    Task {
                        await orchestrationStore.togglePinMCPServer(snapshot.serverID)
                    }
                }

                DSDivider(axis: .vertical)

                mcpCardDetails(snapshot, statusTone: statusTone, isEnabled: isEnabled)
            }
            .frame(width: LayoutTokens.cardWidth, height: cardHeight, alignment: .leading)
            .clipShape(RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous))
        }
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

    private func mcpCardDetails(
        _ snapshot: MCPServerSessionSnapshot,
        statusTone: DSTone,
        isEnabled: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: .zero) {
            HStack(spacing: DSSpacing.xs) {
                Image(systemName: AppSymbols.serverRack)
                    .font(DSTypography.captionMedium)
                    .foregroundStyle(statusIconColor(for: statusTone))

                Text(snapshot.serverTitle)
                    .font(DSTypography.bodyMedium)
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
            }

            Spacer(minLength: .zero)

            HStack(spacing: DSSpacing.xs) {
                DSBadge(
                    text: AppStrings.mcpStatusBadge(snapshot.status, manager: languageManager),
                    tone: statusTone
                )
                DSBadge(text: snapshot.transport.shortLabel, tone: .neutral, isMonospaced: true)
                Text(AppStrings.HarnessDeck.toolsCount(
                    snapshot.discoveredTools.count,
                    manager: languageManager
                ))
                .font(DSTypography.microBadge)
                .foregroundStyle(theme.textMuted)
                .lineLimit(1)

                Spacer(minLength: DSSpacing.xs)

                DSToggle(
                    title: "",
                    isOn: Binding(
                        get: { isEnabled },
                        set: { newValue in
                            Task {
                                await orchestrationStore.setHarnessEntityEnabled(
                                    snapshot.serverID,
                                    for: selectedAgentTag,
                                    isEnabled: newValue
                                )
                            }
                        }
                    ),
                    accessibilityID: AppAccessibilityIDs.HarnessDeck.mcpToggle(snapshot.serverID)
                )
            }
        }
        .padding(.horizontal, DSSpacing.sm)
        .padding(.vertical, DSSpacing.xs)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func statusIconColor(for tone: DSTone) -> Color {
        switch tone {
        case .neutral: theme.textSecondary
        case .accent: theme.accentPrimary
        case .info: theme.statusInfo
        case .success: theme.statusSuccess
        case .warning: theme.statusWarning
        case .danger: theme.statusError
        case .violet: theme.accentViolet
        case .teal: theme.accentTeal
        }
    }
}
