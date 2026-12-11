// ABOUTME: FeatureOrchestration/Harness/HarnessAndMCPWidget.swift
// ROLE: Корневой фиксированный 5-ленточный хост пульта Harness Control Deck на базе DSTileDeck без вертикального скролла.
// BOUNDARIES: Чистый SwiftUI View поверх OrchestrationStore и DesignSystem; без прямого I/O и импортов Engine*.
// CONTEXT: Организует 5 унифицированных лент (Agents, Rules, Skills, Hooks, MCP) с нативными поповерами-паспортами.

package import SwiftUI
import DesignSystem
import Domain
import PresentationState

/// Корневой 5-зонный пульт конфигурации агента (`Harness Control Deck`).
package struct HarnessAndMCPWidget: View {
    @Environment(OrchestrationStore.self) private var orchestrationStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    package init() {}

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var selectedAgentTag: AgentActorTag {
        orchestrationStore.selectedHarnessAgentTag
    }

    package var body: some View {
        let summary = orchestrationStore.harnessSummary(for: selectedAgentTag)

        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                HarnessAgentsRibbonView()

                HarnessEntitiesRibbonSectionView(
                    entityKind: .rule,
                    title: AppStrings.HarnessDeck.zoneRulesTitle(manager: languageManager),
                    description: AppStrings.Orchestration.harnessRulesDescription(manager: languageManager),
                    systemImage: AppSymbols.document,
                    emptyMessage: AppStrings.HarnessDeck.emptyRules(manager: languageManager),
                    enabledCount: summary.enabledRulesCount,
                    totalCount: summary.totalRulesCount,
                    estimatedRuleTokens: summary.estimatedRuleTokens,
                    selectedAgentTag: selectedAgentTag,
                    zoneAccessibilityID: AppAccessibilityIDs.HarnessDeck.rulesZone
                )

                HarnessEntitiesRibbonSectionView(
                    entityKind: .skill,
                    title: AppStrings.HarnessDeck.zoneSkillsTitle(manager: languageManager),
                    description: AppStrings.Orchestration.harnessSkillsDescription(manager: languageManager),
                    systemImage: AppSymbols.sparkles,
                    emptyMessage: AppStrings.HarnessDeck.emptySkills(manager: languageManager),
                    enabledCount: summary.enabledSkillsCount,
                    totalCount: summary.totalSkillsCount,
                    estimatedRuleTokens: nil,
                    selectedAgentTag: selectedAgentTag,
                    zoneAccessibilityID: AppAccessibilityIDs.HarnessDeck.skillsZone
                )

                HarnessEntitiesRibbonSectionView(
                    entityKind: .hookEvent,
                    title: AppStrings.HarnessDeck.zoneHooksTitle(manager: languageManager),
                    description: AppStrings.Orchestration.harnessHooksDescription(manager: languageManager),
                    systemImage: AppSymbols.hook,
                    emptyMessage: AppStrings.HarnessDeck.emptyHooks(manager: languageManager),
                    enabledCount: summary.enabledHooksCount,
                    totalCount: summary.totalHooksCount,
                    estimatedRuleTokens: nil,
                    selectedAgentTag: selectedAgentTag,
                    zoneAccessibilityID: AppAccessibilityIDs.HarnessDeck.hooksZone
                )

                HarnessMCPRibbonView(selectedAgentTag: selectedAgentTag)

                HarnessLearnedGuardrailsSectionView()
            }
            .padding(DSSpacing.md)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.HarnessDeck.deckRoot)
    }
}
