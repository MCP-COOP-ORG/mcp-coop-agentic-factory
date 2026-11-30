// ABOUTME: FeatureOrchestration/Harness/HarnessEntitiesRibbonSectionView.swift
// ROLE: Единая параметризованная лента Rules, Skills и Hooks на DSTileDeck с Pin и D&D (Hooks locked).
// BOUNDARIES: Чистый SwiftUI View поверх DesignSystem и OrchestrationStore без дублирования секций.
// CONTEXT: Реализует Зоны 2–4 пульта Harness Control Deck с цветовым кодированием категорий.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Универсальная горизонтальная лента для категорий `Rules`, `Skills` и `Hooks`.
struct HarnessEntitiesRibbonSectionView: View {
    @Environment(OrchestrationStore.self) private var orchestrationStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    let entityKind: HarnessEntityKind
    let title: String
    let description: String
    let systemImage: String
    let emptyMessage: String
    let enabledCount: Int
    let totalCount: Int
    let estimatedRuleTokens: Int?
    let selectedAgentTag: AgentActorTag
    let zoneAccessibilityID: String

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    var body: some View {
        let items = orchestrationStore.orderedHarnessEntities(kind: entityKind)
        let isHooks = entityKind == .hookEvent

        DSTileDeck(
            header: DSTileDeckHeader(
                title: title,
                systemImage: systemImage,
                countText: "\(enabledCount)/\(totalCount)",
                description: description,
                addButtonTitle: nil
            ),
            items: items,
            emptyState: DSTileDeckEmptyState(systemImage: systemImage, title: emptyMessage),
            behavior: DSTileDeckBehavior(
                showsPinDragRail: true,
                allowsReorder: !isHooks,
                pinTooltip: AppStrings.HarnessDeck.agentPinTooltip(manager: languageManager),
                lockedTooltip: AppStrings.HarnessDeck.agentPinnedLockedTooltip(manager: languageManager),
                isPinned: { item in
                    isHooks || orchestrationStore.isHarnessEntityPinned(item.id, kind: entityKind)
                },
                isLocked: { _ in isHooks },
                onTogglePin: isHooks ? nil : { entityID in
                    Task { await orchestrationStore.togglePinHarnessEntity(entityID, kind: entityKind) }
                },
                onReorder: isHooks ? nil : { sourceID, targetID in
                    Task { await orchestrationStore.reorderHarnessEntity(sourceID, before: targetID, kind: entityKind) }
                }
            ),
            trailingHeader: {
                if let estimatedRuleTokens {
                    DSBadge(
                        text: AppStrings.HarnessDeck.agentRuleTokens(estimatedRuleTokens, manager: languageManager),
                        tone: .info,
                        isMonospaced: true
                    )
                }
            }
        ) { item in
            HarnessEntityTileAndPopoverView(
                entity: item,
                selectedAgentTag: selectedAgentTag,
                isEnabled: orchestrationStore.isHarnessEntityEnabled(item.id, for: selectedAgentTag)
            )
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(zoneAccessibilityID)
    }
}
