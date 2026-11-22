// ABOUTME: FeatureOrchestration/Pipeline/PipelineMainOrchestratorCardView.swift
// ROLE: Верхняя полноширинная карточка главного оркестратора [MA] с режимом Loop/Graph, каскадным Stop и чипами харнесса.
// BOUNDARIES: Читает OrchestrationStore и SettingsStore; не содержит логики выполнения и не импортирует Engine*.
// CONTEXT: Верхний закреплённый уровень карты-пульта Pipeline в FeatureOrchestration.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Полноширинная карточка `[MA] Orchestrator` с живым кольцом, переключателем режима и 4 чипами харнесса.
struct PipelineMainOrchestratorCardView: View {
    private enum Tokens {
        static let harnessPopoverWidth: CGFloat = 320
        static let maxVisiblePopoverRows: Int = 6
        static let popoverRowEstimatedHeight: CGFloat = 46
    }

    @Environment(OrchestrationStore.self) private var orchestrationStore
    @Environment(SettingsStore.self) private var settingsStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    @State private var activeHarnessPopover: PipelineHarnessActivityCategory?

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var modeBinding: Binding<AgentEngineeringMode> {
        Binding(
            get: { settingsStore.engineeringMode },
            set: { newMode in
                Task { await settingsStore.setEngineeringMode(newMode) }
            }
        )
    }

    var body: some View {
        DSSurfaceCard(padding: DSSpacing.md) {
            VStack(alignment: .leading, spacing: DSSpacing.sm) {
                headerRow
                harnessChipsRow
            }
        }
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.pipelineMainCard)
    }

    private var headerRow: some View {
        HStack(spacing: DSSpacing.sm) {
            DSBadge(
                text: AgentActorTag.mainAgent.bracketedBadge,
                tone: orchestrationStore.isPipelineActive ? .accent : .neutral,
                isMonospaced: true
            )

            Text(AgentActorTag.defaultMainAgentRoleTitle)
                .font(DSTypography.cardTitle)
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)

            DSActivityRing(
                isActive: orchestrationStore.isPipelineActive,
                count: orchestrationStore.activeWorkingSubagentCount,
                tone: .accent,
                size: DSActivityRing.SizeTokens.regular
            )

            if orchestrationStore.isPipelineActive, let statusText = activeStatusLabel {
                Text(statusText)
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }

            Spacer(minLength: DSSpacing.xs)

            modeSegmentedControl

            if orchestrationStore.isPipelineActive {
                Button {
                    Task { await orchestrationStore.requestCascadeStop() }
                } label: {
                    DSButtonLabel(
                        AppStrings.Orchestration.pipelineCascadeStop(manager: languageManager),
                        leadingSymbol: AppSymbols.stop
                    )
                }
                .buttonStyle(.ds(.pill(tone: .danger, size: .m)))
                .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.pipelineCascadeStopButton)
            }
        }
    }

    private var modeSegmentedControl: some View {
        DSSegmentedControl(
            items: [
                DSSegmentItem(
                    id: AgentEngineeringMode.loop,
                    title: AppStrings.Orchestration.pipelineModeLoop(manager: languageManager)
                ),
                DSSegmentItem(
                    id: AgentEngineeringMode.graph,
                    title: AppStrings.Orchestration.pipelineModeGraph(manager: languageManager)
                )
            ],
            selection: modeBinding,
            size: .compact,
            accessibilityID: AppAccessibilityIDs.Orchestration.pipelineModePicker
        )
    }

    private var harnessChipsRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DSSpacing.xs) {
                ForEach(PipelineHarnessActivityCategory.allCases) { category in
                    harnessChip(for: category)
                }
            }
        }
    }

    private func harnessChip(for category: PipelineHarnessActivityCategory) -> some View {
        let items = orchestrationStore.activeHarnessItems(for: category)
        let isCategoryActive = orchestrationStore.liveActivity.activeHarnessCategories.contains(category)
        let isPopoverOpen = activeHarnessPopover == category
        let title = "\(categoryTitle(for: category)) (\(items.count))"

        return DSChip(
            text: title,
            systemImage: categorySymbol(for: category),
            tone: (isCategoryActive || isPopoverOpen) ? .accent : .neutral,
            accessibilityID: AppAccessibilityIDs.Orchestration.pipelineHarnessChip(category.rawValue)
        ) {
            activeHarnessPopover = (activeHarnessPopover == category) ? nil : category
        }
        .fixedSize(horizontal: true, vertical: false)
        .popover(
            isPresented: Binding(
                get: { activeHarnessPopover == category },
                set: { isPresented in
                    if !isPresented, activeHarnessPopover == category {
                        activeHarnessPopover = nil
                    }
                }
            ),
            arrowEdge: .bottom
        ) {
            harnessPopover(for: category, items: items)
        }
    }

    private func harnessPopover(
        for category: PipelineHarnessActivityCategory,
        items: [HarnessEntityDescriptor]
    ) -> some View {
        DSPopoverContainer(width: Tokens.harnessPopoverWidth) {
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
        if let mainModule = orchestrationStore.liveActivity.activeModuleByActor[.mainAgent] {
            return AppStrings.cognitiveNodeTitle(mainModule, manager: languageManager)
        }
        return nil
    }

    private func categoryTitle(for category: PipelineHarnessActivityCategory) -> String {
        switch category {
        case .skills:
            AppStrings.Orchestration.pipelineHarnessSkills(manager: languageManager)
        case .rules:
            AppStrings.Orchestration.pipelineHarnessRules(manager: languageManager)
        case .hooks:
            AppStrings.Orchestration.pipelineHarnessHooks(manager: languageManager)
        case .mcp:
            AppStrings.Orchestration.pipelineHarnessMCP(manager: languageManager)
        }
    }

    private func categorySymbol(for category: PipelineHarnessActivityCategory) -> String {
        switch category {
        case .skills:
            AppSymbols.sparkles
        case .rules:
            AppSymbols.document
        case .hooks:
            AppSymbols.hook
        case .mcp:
            AppSymbols.serverRack
        }
    }
}
