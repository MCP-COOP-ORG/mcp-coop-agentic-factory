// ABOUTME: FeatureOrchestration/Harness/HarnessEntitiesRibbonSectionView.swift
// ROLE: Единая параметризованная горизонтальная лента для Rules, Skills и Hooks с Pin и Drag & Drop.
// BOUNDARIES: Чистый SwiftUI View поверх DesignSystem и OrchestrationStore без дублирования секций.
// CONTEXT: Реализует Зоны 2–4 пульта Harness Control Deck, унифицированные с лентами Agents и MCP.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Универсальная горизонтальная лента для категорий `Rules`, `Skills` и `Hooks`.
struct HarnessEntitiesRibbonSectionView: View {
    @Environment(\.theme) private var theme
    @Environment(OrchestrationStore.self) private var orchestrationStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    let entityKind: HarnessEntityKind
    let title: String
    let systemImage: String
    let emptyMessage: String
    let enabledCount: Int
    let totalCount: Int
    let estimatedRuleTokens: Int?
    let selectedAgentTag: AgentActorTag
    let zoneAccessibilityID: String
    let coordinateSpaceName: String
    let cardWidth: CGFloat
    let cardHeight: CGFloat
    let headerHeight: CGFloat
    let onHoverEntityChanged: ((HarnessEntityDescriptor, CGRect)?) -> Void

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    var body: some View {
        let items = orchestrationStore.orderedHarnessEntities(kind: entityKind, for: selectedAgentTag)

        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            sectionHeader

            if items.isEmpty {
                DSEmptyState(
                    systemImage: systemImage,
                    title: emptyMessage
                )
                .frame(maxWidth: .infinity, minHeight: cardHeight, maxHeight: cardHeight)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: DSSpacing.sm) {
                        ForEach(items) { item in
                            HarnessEntityTileAndPopoverView(
                                entity: item,
                                selectedAgentTag: selectedAgentTag,
                                isEnabled: orchestrationStore.isHarnessEntityEnabled(item.id, for: selectedAgentTag),
                                coordinateSpaceName: coordinateSpaceName,
                                cardWidth: cardWidth,
                                cardHeight: cardHeight,
                                onHoverChanged: onHoverEntityChanged
                            )
                        }
                    }
                }
            }
        }
        .accessibilityIdentifier(zoneAccessibilityID)
    }

    private var sectionHeader: some View {
        HStack(spacing: DSSpacing.xs) {
            Image(systemName: systemImage)
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textSecondary)
            Text(title)
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textSecondary)
            DSBadge(
                text: "\(enabledCount)/\(totalCount)",
                tone: enabledCount > 0 ? .accent : .neutral,
                isMonospaced: true
            )
            if let estimatedRuleTokens {
                DSBadge(
                    text: AppStrings.HarnessDeck.agentRuleTokens(estimatedRuleTokens, manager: languageManager),
                    tone: .info,
                    isMonospaced: true
                )
            }
            Spacer(minLength: DSSpacing.sm)
        }
        .frame(height: headerHeight)
    }
}
