// ABOUTME: FeatureOrchestration/Pipeline/PipelineCognitiveModelsRowView.swift
// ROLE: Нижний ряд 3 когнитивных модулей [THK]/[DEC]/[EXC] на DSTileDeck + DSTile(size: .l, tone: .violet) с поповером фолбэков.
// BOUNDARIES: Работает через OrchestrationStore, SettingsStore и ModalRouter; не импортирует Engine*.
// CONTEXT: Нижний закреплённый уровень карты-пульта Pipeline со строгой изоляцией [DEC] и честным Models (0).

import DesignSystem
import Domain
import PresentationState
import SwiftUI

private struct StageSlotDeckItem: Identifiable {
    let id: String
    let slot: AgentModelModuleKind
}

/// Горизонтальная лента трёх когнитивных модулей `[THK]`, `[DEC]`, `[EXC]` с управлением цепочкой фолбэков.
struct PipelineCognitiveModelsRowView: View {
    private enum Tokens {
        static let popoverWidth: CGFloat = DSControlMetrics.popoverInspectorWidth
        static let maxVisibleModels: Int = 6
        static let rowEstimatedHeight: CGFloat = 44
        static let fallbackPrefix = "+"
        static let subtitleSeparator = " · "
        static let thinkingMonogram = "THK"
        static let decisionMonogram = "DEC"
        static let executionMonogram = "EXC"
    }

    @Environment(OrchestrationStore.self) private var orchestrationStore
    @Environment(SettingsStore.self) private var settingsStore
    @Environment(ModalRouter.self) private var modalRouter
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    @State private var activePopoverSlot: AgentModelModuleKind?

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var slotItems: [StageSlotDeckItem] {
        AgentModelModuleKind.allCases.map { StageSlotDeckItem(id: $0.rawValue, slot: $0) }
    }

    var body: some View {
        let pregroupedSteps = orchestrationStore.pipelineStepsByModelKey()
        DSTileDeck(
            header: DSTileDeckHeader(
                title: AppStrings.Orchestration.pipelineModelsTitle(manager: languageManager),
                systemImage: AppSymbols.cpu,
                countText: "\(slotItems.count)",
                description: AppStrings.Orchestration.pipelineModelsDescription(manager: languageManager),
                addButtonTitle: nil
            ),
            items: slotItems,
            behavior: DSTileDeckBehavior(
                showsPinDragRail: true,
                allowsReorder: false,
                lockedTooltip: AppStrings.HarnessDeck.agentPinnedLockedTooltip(manager: languageManager),
                isPinned: { _ in true },
                isLocked: { _ in true }
            )
        ) { item in
            slotTile(for: item.slot, pregroupedSteps: pregroupedSteps)
        }
        .onChange(of: orchestrationStore.activeSessionID) { _, _ in
            activePopoverSlot = nil
        }
    }

    private func slotTile(
        for slot: AgentModelModuleKind,
        pregroupedSteps: [String: [AgentTelemetryStepRecord]]
    ) -> some View {
        let summary = orchestrationStore.slotSummary(
            for: slot,
            models: settingsStore.models,
            engineeringMode: settingsStore.engineeringMode
        )
        let isSlotActive = orchestrationStore.liveActivity.activeCognitiveModules.contains(slot)
        let isSelected = activePopoverSlot == slot
        let primaryModel = summary.resolvedModelIDs.first.flatMap { id in
            settingsStore.models.first(where: { $0.id == id })
        }

        return DSTile(size: .l, tone: .violet, isSelected: isSelected) {
            activePopoverSlot = isSelected ? nil : slot
        } content: {
            DSTileContent(
                model: slotTileModel(
                    for: slot,
                    summary: summary,
                    primaryModel: primaryModel,
                    isActive: isSlotActive,
                    pregroupedSteps: pregroupedSteps
                ),
                control: .chevron
            )
        }
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.pipelineSlotTile(slot.rawValue))
        .popover(
            isPresented: Binding(
                get: { activePopoverSlot == slot },
                set: { isPresented in
                    if !isPresented, activePopoverSlot == slot {
                        activePopoverSlot = nil
                    }
                }
            ),
            arrowEdge: .top
        ) {
            slotPopover(for: slot, summary: summary)
        }
    }

    private func slotTileModel(
        for slot: AgentModelModuleKind,
        summary: PipelineSlotResolutionSummary,
        primaryModel: LLMModelDescriptor?,
        isActive: Bool,
        pregroupedSteps: [String: [AgentTelemetryStepRecord]]
    ) -> DSTileModel {
        let title: String = if let primaryModel {
            primaryModel.title
        } else if let degradation = summary.degradationHint {
            degradationLabel(for: degradation)
        } else {
            AppStrings.Orchestration.modelsNotConnected(manager: languageManager)
        }

        let quickMetrics = primaryModel.map {
            orchestrationStore.pipelineModelQuickMetrics(for: $0, pregroupedSteps: pregroupedSteps)
        }
        let trailingTop = resolveTrailingTop(
            for: slot,
            summary: summary,
            hasPrimaryModel: primaryModel != nil,
            quickMetrics: quickMetrics
        )

        return DSTileModel(
            titleBadge: .monogram(text: slotMonogram(for: slot), tone: slotMonogramTone(for: slot), isActive: isActive),
            title: title,
            subtitle: quickMetrics?.compactMetricsLine,
            subtitleIsMonospaced: true,
            trailingTop: trailingTop
        )
    }

    private func resolveTrailingTop(
        for slot: AgentModelModuleKind,
        summary: PipelineSlotResolutionSummary,
        hasPrimaryModel: Bool,
        quickMetrics: PipelineModelQuickMetrics?
    ) -> DSTileTrailingStatus? {
        if let cooldown = quickMetrics?.cooldownRemainingSeconds {
            return .status(
                text: AppStrings.Telemetry.ringsCooldown(seconds: cooldown, manager: languageManager),
                tone: .danger
            )
        }
        let isFailover = (quickMetrics?.isFallbackActive == true)
            || (hasPrimaryModel && orchestrationStore.isSlotLatestStepFailover(for: slot))
        if isFailover {
            return .status(
                text: AppStrings.Orchestration.modelsFallbackSuffix(manager: languageManager),
                tone: .warning
            )
        }
        if summary.isSessionOverride {
            return .status(
                text: AppStrings.Orchestration.pipelineSlotSessionOverride(manager: languageManager),
                tone: .info
            )
        }
        if summary.resolvedModelIDs.count > 1 {
            return .metric(text: "\(Tokens.fallbackPrefix)\(summary.resolvedModelIDs.count - 1)", tone: .info)
        }
        return nil
    }

    private func slotMonogram(for slot: AgentModelModuleKind) -> String {
        switch slot {
        case .thinking: Tokens.thinkingMonogram
        case .decision: Tokens.decisionMonogram
        case .execution: Tokens.executionMonogram
        }
    }

    private func slotMonogramTone(for slot: AgentModelModuleKind) -> DSTone {
        switch slot {
        case .thinking: .violet
        case .decision: .accent
        case .execution: .teal
        }
    }

    private func slotPopover(
        for slot: AgentModelModuleKind,
        summary: PipelineSlotResolutionSummary
    ) -> some View {
        let sortedModels = orchestrationStore.sortedPopoverModels(for: slot, models: settingsStore.models)
        let activeChain = summary.resolvedModelIDs

        return DSPopoverContainer(width: Tokens.popoverWidth) {
            VStack(alignment: .leading, spacing: DSSpacing.sm) {
                slotPopoverHeader(
                    for: slot,
                    activeCount: activeChain.count,
                    isSessionOverride: summary.isSessionOverride
                )

                Text(AppStrings.Orchestration.modelsPopoverSubtitle(manager: languageManager))
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textSecondary)

                DSDivider()

                slotPopoverModelsContent(sortedModels: sortedModels, slot: slot, summary: summary)

                DSDivider()

                Button {
                    activePopoverSlot = nil
                    modalRouter.present(.settings(.models()))
                } label: {
                    DSButtonLabel(
                        AppStrings.Orchestration.modelsPopoverAddModel(manager: languageManager),
                        leadingSymbol: AppSymbols.plus
                    )
                }
                .buttonStyle(.ds(.pill(tone: .neutral, size: .m)))
                .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.pipelineAddModelButton)
            }
        }
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.pipelineSlotPopover(slot.rawValue))
    }

    private func slotPopoverHeader(
        for slot: AgentModelModuleKind,
        activeCount: Int,
        isSessionOverride: Bool
    ) -> some View {
        HStack(spacing: DSSpacing.xs) {
            DSBadge(text: slot.bracketedBadge, tone: .accent, isMonospaced: true)
            Text(AppStrings.Orchestration.pipelineSlotModelsCount(activeCount, manager: languageManager))
                .font(DSTypography.cardTitle)
                .foregroundStyle(theme.textPrimary)
                .fixedSize(horizontal: true, vertical: false)
            Spacer(minLength: .zero)
            if isSessionOverride {
                Button {
                    Task { await orchestrationStore.resetSlotToGlobalDefault(slot: slot) }
                } label: {
                    DSButtonLabel(
                        AppStrings.Orchestration.pipelineSlotResetToGlobal(manager: languageManager),
                        leadingSymbol: AppSymbols.resetOverride
                    )
                }
                .buttonStyle(.ds(.bare(tone: .neutral, size: .s)))
                .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.pipelineSlotResetButton(slot.rawValue))
            }
        }
    }

    @ViewBuilder
    private func slotPopoverModelsContent(
        sortedModels: [LLMModelDescriptor],
        slot: AgentModelModuleKind,
        summary: PipelineSlotResolutionSummary
    ) -> some View {
        if sortedModels.isEmpty {
            Text(AppStrings.Orchestration.modelsNotConnected(manager: languageManager))
                .font(DSTypography.caption)
                .foregroundStyle(theme.textMuted)
        } else {
            let pregroupedSteps = orchestrationStore.pipelineStepsByModelKey()
            DSScrollablePopoverList(
                itemCount: sortedModels.count,
                maxVisibleItems: Tokens.maxVisibleModels,
                rowEstimatedHeight: Tokens.rowEstimatedHeight
            ) {
                ForEach(sortedModels) { model in
                    popoverModelRow(
                        model: model,
                        slot: slot,
                        summary: summary,
                        pregroupedSteps: pregroupedSteps
                    )
                }
            }
        }
    }

    private func popoverModelRow(
        model: LLMModelDescriptor,
        slot: AgentModelModuleKind,
        summary: PipelineSlotResolutionSummary,
        pregroupedSteps: [String: [AgentTelemetryStepRecord]]
    ) -> some View {
        let chainIndex = summary.resolvedModelIDs.firstIndex(of: model.id)
        let isEnabled = chainIndex != nil
        let showDefaultBadge = summary.showsDefaultFallbackBadge && model.isDefault
        let metrics = orchestrationStore.pipelineModelQuickMetrics(for: model, pregroupedSteps: pregroupedSteps)
        let baseSubtitle = showDefaultBadge
            ? AppStrings.Orchestration.pipelineSlotDefaultBadge(manager: languageManager)
            : model.provider
        let statusSegment: String? = if let cooldown = metrics.cooldownRemainingSeconds {
            AppStrings.Telemetry.ringsCooldown(seconds: cooldown, manager: languageManager)
        } else {
            metrics.popoverStatusText
        }
        let combinedSubtitle = if let statusSegment {
            "\(baseSubtitle)\(Tokens.subtitleSeparator)\(statusSegment)"
        } else {
            baseSubtitle
        }
        let rowTone: DSTone = switch metrics.quotaHealth {
        case .critical: .danger
        case .warning: .warning
        case .healthy: isEnabled ? .accent : .neutral
        }

        return HStack(spacing: DSSpacing.xs) {
            DSPopoverOptionRow(
                title: model.title,
                subtitle: combinedSubtitle,
                systemImage: AppSymbols.cpu,
                isSelected: isEnabled,
                tone: rowTone,
                accessibilityID: AppAccessibilityIDs.Orchestration.pipelineModelOption(model.id.uuidString)
            ) {
                Task {
                    await orchestrationStore.toggleModelInSlot(
                        slot: slot,
                        modelID: model.id,
                        catalogModels: settingsStore.models,
                        engineeringMode: settingsStore.engineeringMode
                    )
                }
            }

            if let index = chainIndex, summary.resolvedModelIDs.count > 1 {
                popoverModelReorderButtons(
                    modelID: model.id,
                    index: index,
                    totalCount: summary.resolvedModelIDs.count,
                    slot: slot
                )
            }
        }
    }

    private func popoverModelReorderButtons(
        modelID: UUID,
        index: Int,
        totalCount: Int,
        slot: AgentModelModuleKind
    ) -> some View {
        HStack(spacing: DSSpacing.md) {
            if index > 0 {
                moveModelButton(
                    systemImage: AppSymbols.arrowUp,
                    tooltip: AppStrings.Orchestration.pipelineSlotMoveUp(manager: languageManager),
                    accessibilityID: AppAccessibilityIDs.Orchestration
                        .pipelineModelMoveUpButton(modelID.uuidString)
                ) {
                    await orchestrationStore.moveModelInSlot(
                        slot: slot,
                        fromIndex: index,
                        toIndex: index - 1,
                        catalogModels: settingsStore.models,
                        engineeringMode: settingsStore.engineeringMode
                    )
                }
            }
            if index < totalCount - 1 {
                moveModelButton(
                    systemImage: AppSymbols.arrowDown,
                    tooltip: AppStrings.Orchestration.pipelineSlotMoveDown(manager: languageManager),
                    accessibilityID: AppAccessibilityIDs.Orchestration
                        .pipelineModelMoveDownButton(modelID.uuidString)
                ) {
                    await orchestrationStore.moveModelInSlot(
                        slot: slot,
                        fromIndex: index,
                        toIndex: index + 1,
                        catalogModels: settingsStore.models,
                        engineeringMode: settingsStore.engineeringMode
                    )
                }
            }
        }
    }

    private func moveModelButton(
        systemImage: String,
        tooltip: String,
        accessibilityID: String,
        action: @escaping @MainActor () async -> Void
    ) -> some View {
        Button {
            Task { await action() }
        } label: {
            DSButtonLabel(leadingSymbol: systemImage)
        }
        .buttonStyle(.ds(.bare(
            tone: .neutral,
            size: .s,
            behavior: DSButtonBehavior(tooltip: tooltip)
        )))
        .accessibilityIdentifier(accessibilityID)
    }

    private func degradationLabel(for kind: PipelineSlotDegradationKind) -> String {
        switch kind {
        case .decisionSkipped:
            AppStrings.Orchestration.pipelineSlotDecisionSkipped(manager: languageManager)
        case .executionHandledByThinking:
            AppStrings.Orchestration.pipelineSlotExecutionHandledByThinking(manager: languageManager)
        case .thinkingDisconnected:
            AppStrings.Orchestration.pipelineSlotThinkingDisconnected(manager: languageManager)
        }
    }
}
