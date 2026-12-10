// ABOUTME: FeatureOrchestration/Harness/HarnessAgentsRibbonView.swift
// ROLE: Верхняя лента агентов пульта Harness Control Deck на базе DSTileDeck + DSTile (.l для выбранного агента, .m для остальных).
// BOUNDARIES: Чистый SwiftUI View поверх OrchestrationStore; запрещены прямые вызовы Engine* и магические числа.
// CONTEXT: Отображает агентов ленты с динамическим увеличением активной плашки, кнопкой сохранения пресета и сводкой R/S/H/M, токенов и прав RO/Write.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

private struct HarnessAgentDeckItem: Identifiable {
    let id: String
    let actorTag: AgentActorTag
}

/// Горизонтальная лента агентов в верхней зоне пульта `Harness Control Deck`.
struct HarnessAgentsRibbonView: View {
    @Environment(\.theme) private var theme
    @Environment(OrchestrationStore.self) private var orchestrationStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var agentItems: [HarnessAgentDeckItem] {
        orchestrationStore.orderedHarnessAgents.map { tag in
            HarnessAgentDeckItem(id: tag.code, actorTag: tag)
        }
    }

    var body: some View {
        let items = agentItems
        DSTileDeck(
            header: DSTileDeckHeader(
                title: AppStrings.HarnessDeck.zoneAgentsTitle(manager: languageManager),
                systemImage: AppSymbols.telemetryAgents,
                countText: "\(items.count)",
                description: AppStrings.Orchestration.harnessAgentsDescription(manager: languageManager),
                addButtonTitle: nil
            ),
            items: items,
            behavior: DSTileDeckBehavior(
                showsPinDragRail: true,
                allowsReorder: true,
                pinTooltip: AppStrings.HarnessDeck.agentPinTooltip(manager: languageManager),
                lockedTooltip: AppStrings.HarnessDeck.agentPinnedLockedTooltip(manager: languageManager),
                isPinned: { orchestrationStore.isHarnessAgentPinned($0.actorTag) },
                isLocked: { $0.actorTag.isDefaultRoot },
                onTogglePin: { itemID in
                    guard let actorTag = AgentActorTag.parse(itemID) else { return }
                    Task { await orchestrationStore.toggleSubagentPin(actorTag) }
                },
                onReorder: { sourceID, targetID in
                    guard let sourceTag = AgentActorTag.parse(sourceID),
                          let targetTag = AgentActorTag.parse(targetID),
                          !sourceTag.isDefaultRoot,
                          !targetTag.isDefaultRoot else {
                        return
                    }
                    Task { await orchestrationStore.moveSubagent(sourceTag, before: targetTag) }
                },
                centeredItemID: orchestrationStore.selectedHarnessAgentTag.code
            )
        ) { item in
            agentTile(for: item.actorTag)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.HarnessDeck.agentsZone)
    }

    private func agentTile(for actorTag: AgentActorTag) -> some View {
        let isSelected = orchestrationStore.selectedHarnessAgentTag == actorTag
        let summary = orchestrationStore.harnessSummary(for: actorTag)
        let roleSpec = orchestrationStore.roleSpecsByTag[actorTag]
        let manifest = orchestrationStore.agentCatalog.manifest(for: actorTag)
        let displayName = roleSpec?.displayName ?? manifest?.name ?? actorTag.defaultRoleTitle
        let allowsWrite = roleSpec?.filesystemWriteAllowed ?? actorTag.isDefaultRoot
        let tileSize: DSTileSize = isSelected ? .l : .m

        let control: DSTileControl? = if isSelected {
            .action(
                title: AppStrings.HarnessDeck.agentSavePreset(manager: languageManager),
                systemImage: AppSymbols.save,
                tone: .neutral
            ) {
                Task { await orchestrationStore.saveCurrentHarnessAsRoleDefaults(for: actorTag) }
            }
        } else {
            nil
        }

        return DSTile(size: tileSize, tone: .accent, isSelected: isSelected) {
            withAnimation(DSAnimation.tileSelection) {
                orchestrationStore.selectHarnessAgent(actorTag)
            }
        } content: {
            DSTileContent(
                model: agentTileModel(
                    actorTag: actorTag,
                    displayName: displayName,
                    summary: summary,
                    allowsWrite: allowsWrite,
                    isSelected: isSelected
                ),
                control: control
            )
        }
        .accessibilityIdentifier(AppAccessibilityIDs.HarnessDeck.agentCard(actorTag.code))
    }

    private func agentTileModel(
        actorTag: AgentActorTag,
        displayName: String,
        summary: HarnessAgentConfigurationSummary,
        allowsWrite: Bool,
        isSelected: Bool
    ) -> DSTileModel {
        let disclosureText = summary.isMCPLazyDisclosureActive
            ? AppStrings.HarnessDeck.agentMCPLazy(toolsCount: summary.activeMCPToolsCount, manager: languageManager)
            : AppStrings.HarnessDeck.agentMCPEager(
                toolsCount: summary.activeMCPToolsCount,
                limit: HarnessControlDeckTokens.mcpEagerToolsLimit,
                manager: languageManager
            )
        let permissionTag = DSTileTag(
            text: allowsWrite
                ? AppStrings.HarnessDeck.agentWriteAllowed(manager: languageManager)
                : AppStrings.HarnessDeck.agentReadOnly(manager: languageManager),
            tone: allowsWrite ? .accent : .neutral
        )
        let tags: [DSTileTag] = if isSelected {
            [
                DSTileTag(
                    text: disclosureText,
                    tone: summary.isMCPLazyDisclosureActive ? .warning : .success,
                    isMonospaced: true
                ),
                permissionTag
            ]
        } else {
            [permissionTag]
        }

        return DSTileModel(
            titleBadge: .monogram(
                text: theme.actorAvatarLabel(for: actorTag),
                tone: theme.tone(for: actorTag),
                isActive: false
            ),
            title: displayName,
            subtitle: AppStrings.HarnessDeck.agentSummaryCounters(
                rules: summary.enabledRulesCount,
                skills: summary.enabledSkillsCount,
                hooks: summary.enabledHooksCount,
                mcp: summary.enabledMCPCount,
                manager: languageManager
            ),
            trailingTop: .metric(
                text: AppStrings.HarnessDeck.agentRuleTokens(summary.estimatedRuleTokens, manager: languageManager),
                tone: summary.estimatedRuleTokens > 0 ? .accent : .neutral
            ),
            tags: tags
        )
    }
}
