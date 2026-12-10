// ABOUTME: FeatureOrchestration/Pipeline/PipelineMainOrchestratorCardView.swift
// ROLE: Верхняя полноширинная карточка главного оркестратора [MA] на DSTileDeck + DSTile с каскадным Stop и тегами харнесса.
// BOUNDARIES: Читает OrchestrationStore; не содержит логики выполнения и не импортирует Engine*.
// CONTEXT: Верхний закреплённый уровень карты-пульта Pipeline в FeatureOrchestration.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

private struct OrchestratorDeckItem: Identifiable {
    let id: String
}

/// Полноширинная плитка `[MA] Orchestrator` с живым статусом, каскадным Stop и кликабельными тегами харнесса.
struct PipelineMainOrchestratorCardView: View {
    private enum Tokens {
        static let itemID = "main-agent"
        static let maxVisiblePopoverRows: Int = 6
        static let popoverRowEstimatedHeight: CGFloat = 46
    }

    @Environment(OrchestrationStore.self) private var orchestrationStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme
    @Environment(\.openAgentHarness) private var openAgentHarness

    @State private var activeHarnessPopover: PipelineHarnessActivityCategory?

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    var body: some View {
        DSTileDeck(
            header: DSTileDeckHeader(
                title: AppStrings.Orchestration.pipelineDepartmentManagement(manager: languageManager),
                systemImage: AppSymbols.telemetryAgents,
                countText: "1",
                description: AppStrings.Orchestration.pipelineDepartmentManagementDescription(manager: languageManager),
                addButtonTitle: nil
            ),
            items: [OrchestratorDeckItem(id: Tokens.itemID)],
            behavior: DSTileDeckBehavior(
                showsPinDragRail: true,
                allowsReorder: false,
                lockedTooltip: AppStrings.HarnessDeck.agentPinnedLockedTooltip(manager: languageManager),
                isPinned: { _ in true },
                isLocked: { _ in true }
            )
        ) { _ in
            DSTile(
                size: .xl,
                tone: .accent,
                onTap: openAgentHarness.map { openHarness in
                    { openHarness(.defaultRoot) }
                }
            ) {
                DSTileContent(
                    model: mainTileModel,
                    control: cascadeStopControl,
                    onTapTag: { tagID in
                        guard let category = PipelineHarnessActivityCategory(rawValue: tagID) else { return }
                        activeHarnessPopover = (activeHarnessPopover == category) ? nil : category
                    }
                )
            }
        }
        .popover(item: $activeHarnessPopover, arrowEdge: .bottom) { category in
            harnessPopover(
                for: category,
                items: orchestrationStore.activeHarnessItems(for: category)
            )
        }
        .onChange(of: orchestrationStore.activeSessionID) { _, _ in
            activeHarnessPopover = nil
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.pipelineMainCard)
    }

    private var mainTileModel: DSTileModel {
        let trailing: DSTileTrailingStatus? = if orchestrationStore.isPipelineActive, let status = activeStatusLabel {
            .status(text: status, tone: .accent)
        } else {
            nil
        }

        let tags = PipelineHarnessActivityCategory.allCases.map { category in
            let items = orchestrationStore.activeHarnessItems(for: category)
            let isCategoryActive = orchestrationStore.liveActivity.activeHarnessCategories.contains(category)
            let isPopoverOpen = activeHarnessPopover == category
            return DSTileTag(
                id: category.rawValue,
                text: "\(categoryTitle(for: category)) (\(items.count))",
                systemImage: categorySymbol(for: category),
                tone: (isCategoryActive || isPopoverOpen) ? .accent : .neutral,
                accessibilityID: AppAccessibilityIDs.Orchestration.pipelineHarnessChip(category.rawValue)
            )
        }

        return DSTileModel(
            titleBadge: .monogram(
                text: theme.actorAvatarLabel(for: .defaultRoot),
                tone: theme.tone(for: .defaultRoot),
                isActive: orchestrationStore.isPipelineActive
            ),
            title: AgentActorTag.defaultRoot.defaultRoleTitle,
            trailingTop: trailing,
            tags: tags
        )
    }

    private var cascadeStopControl: DSTileControl? {
        guard orchestrationStore.isPipelineActive else { return nil }
        return .action(
            title: AppStrings.Orchestration.pipelineCascadeStop(manager: languageManager),
            systemImage: AppSymbols.stop,
            tone: .danger
        ) {
            Task { await orchestrationStore.requestCascadeStop() }
        }
    }

    private func harnessPopover(
        for category: PipelineHarnessActivityCategory,
        items: [HarnessEntityDescriptor]
    ) -> some View {
        DSPopoverContainer(width: DSControlMetrics.popoverInspectorWidth) {
            VStack(alignment: .leading, spacing: DSSpacing.sm) {
                HStack(spacing: DSSpacing.xs) {
                    Image(systemName: categorySymbol(for: category))
                        .font(DSTypography.captionMedium)
                        .foregroundStyle(theme.accentPrimary)
                    Text("\(categoryTitle(for: category)) (\(items.count))")
                        .font(DSTypography.cardTitle)
                        .foregroundStyle(theme.textPrimary)
                }

                DSDivider()

                if items.isEmpty {
                    Text(AppStrings.Orchestration.pipelineHarnessEmptyCategory(manager: languageManager))
                        .font(DSTypography.caption)
                        .foregroundStyle(theme.textSecondary)
                } else {
                    DSScrollablePopoverList(
                        itemCount: items.count,
                        maxVisibleItems: Tokens.maxVisiblePopoverRows,
                        rowEstimatedHeight: Tokens.popoverRowEstimatedHeight
                    ) {
                        ForEach(items) { item in
                            harnessPopoverRow(for: item)
                        }
                    }
                }
            }
        }
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.pipelineHarnessPopover(category.rawValue))
    }

    private func harnessPopoverRow(for item: HarnessEntityDescriptor) -> some View {
        HStack(alignment: .top, spacing: DSSpacing.xs) {
            DSBadge(
                text: item.scope == .local
                    ? AppStrings.Orchestration.pipelineHarnessScopeLocal(manager: languageManager)
                    : AppStrings.Orchestration.pipelineHarnessScopeGlobal(manager: languageManager),
                tone: item.scope == .local ? .accent : .neutral
            )

            VStack(alignment: .leading, spacing: DSSpacing.xxs) {
                Text(item.title)
                    .font(DSTypography.bodyMedium)
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)

                Text(item.sourceDisplayPath)
                    .font(DSTypography.microBadge)
                    .foregroundStyle(theme.textMuted)
                    .lineLimit(1)
            }

            Spacer(minLength: .zero)
        }
        .padding(.vertical, DSSpacing.xxs)
    }

    private var activeStatusLabel: String? {
        if let stepTitle = orchestrationStore.liveActivity.activeStepTitle?.trimmedNonEmpty {
            return stepTitle
        }
        if let mainModule = orchestrationStore.liveActivity.activeModuleByActor[.defaultRoot] {
            return AppStrings.cognitiveNodeTitle(mainModule, manager: languageManager)
        }
        return nil
    }

    private func categoryTitle(for category: PipelineHarnessActivityCategory) -> String {
        switch category {
        case .skills: AppStrings.Orchestration.pipelineHarnessSkills(manager: languageManager)
        case .rules: AppStrings.Orchestration.pipelineHarnessRules(manager: languageManager)
        case .hooks: AppStrings.Orchestration.pipelineHarnessHooks(manager: languageManager)
        case .mcp: AppStrings.Orchestration.pipelineHarnessMCP(manager: languageManager)
        }
    }

    private func categorySymbol(for category: PipelineHarnessActivityCategory) -> String {
        switch category {
        case .skills: AppSymbols.sparkles
        case .rules: AppSymbols.document
        case .hooks: AppSymbols.hook
        case .mcp: AppSymbols.serverRack
        }
    }
}
