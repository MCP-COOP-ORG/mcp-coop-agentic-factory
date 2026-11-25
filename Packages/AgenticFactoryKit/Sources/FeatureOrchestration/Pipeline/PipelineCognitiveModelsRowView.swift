// ABOUTME: FeatureOrchestration/Pipeline/PipelineCognitiveModelsRowView.swift
// ROLE: Нижний ряд из 3 когнитивных модулей [THK]/[DEC]/[EXC] с живой подсветкой, деградацией и умным поповером фолбэков.
// BOUNDARIES: Работает через OrchestrationStore, SettingsStore и ModalRouter; не импортирует Engine*.
// CONTEXT: Нижний закреплённый уровень карты-пульта Pipeline со строгой изоляцией [DEC] и честным Models (0).

import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Горизонтальный ряд трёх когнитивных модулей `[THK]`, `[DEC]`, `[EXC]` с управлением цепочкой фолбэков.
struct PipelineCognitiveModelsRowView: View {
    private enum Tokens {
        static let popoverWidth: CGFloat = DSControlMetrics.popoverInspectorWidth
        static let maxVisibleModels: Int = 6
        static let rowEstimatedHeight: CGFloat = 44
        static let fallbackPrefix = "+"
    }

    @Environment(OrchestrationStore.self) private var orchestrationStore
    @Environment(SettingsStore.self) private var settingsStore
    @Environment(ModalRouter.self) private var modalRouter
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    @State private var activePopoverSlot: AgentModelModuleKind?
    @State private var hoveredSlot: AgentModelModuleKind?

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    var body: some View {
        HStack(spacing: DSSpacing.sm) {
            ForEach(AgentModelModuleKind.allCases) { slot in
                slotCard(for: slot)
            }
        }
    }

    private func slotCard(for slot: AgentModelModuleKind) -> some View {
        let summary = orchestrationStore.slotSummary(
            for: slot,
            models: settingsStore.models,
            engineeringMode: settingsStore.engineeringMode
        )
        let isSlotActive = orchestrationStore.liveActivity.activeCognitiveModules.contains(slot)
        let isSelected = activePopoverSlot == slot
        let isHovered = hoveredSlot == slot
        let primaryModel = summary.resolvedModelIDs.first.flatMap { id in
            settingsStore.models.first(where: { $0.id == id })
        }

        return Button {
            activePopoverSlot = isSelected ? nil : slot
        } label: {
            slotCardLabel(
                for: slot,
                summary: summary,
                isSlotActive: isSlotActive,
                isSelected: isSelected,
                isHovered: isHovered,
                primaryModel: primaryModel
            )
        }
        .buttonStyle(.plain)
        .pointingHandCursor()
        .onHover { hovering in
            withAnimation(DSAnimation.hover) {
                hoveredSlot = hovering ? slot : (hoveredSlot == slot ? nil : hoveredSlot)
            }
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
            DSScrollablePopoverList(
                itemCount: sortedModels.count,
                maxVisibleItems: Tokens.maxVisibleModels,
                rowEstimatedHeight: Tokens.rowEstimatedHeight
            ) {
                ForEach(sortedModels) { model in
                    popoverModelRow(model: model, slot: slot, summary: summary)
                }
            }
        }
    }

    private func slotCardLabel(
        for slot: AgentModelModuleKind,
        summary: PipelineSlotResolutionSummary,
        isSlotActive: Bool,
        isSelected: Bool,
        isHovered: Bool,
        primaryModel: LLMModelDescriptor?
    ) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            slotCardHeaderRow(for: slot, summary: summary, isSlotActive: isSlotActive)
            slotCardFooterRow(summary: summary, primaryModel: primaryModel)
        }
        .padding(.horizontal, DSSpacing.sm)
        .padding(.vertical, DSSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                .fill(isSelected ? theme.surfaceSelected : theme.surfaceElevated)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                .strokeBorder(
                    isSelected || isSlotActive
                        ? theme.accentPrimary
                        : (isHovered ? theme.borderHover : theme.borderSubtle),
                    lineWidth: (isSelected || isSlotActive) ? DSStroke.focused : DSStroke.subtle
                )
        )
        .contentShape(.rect(cornerRadius: DSRadius.md))
    }

    private func slotCardHeaderRow(
        for slot: AgentModelModuleKind,
        summary: PipelineSlotResolutionSummary,
        isSlotActive: Bool
    ) -> some View {
        HStack(spacing: DSSpacing.xs) {
            DSBadge(
                text: slot.bracketedBadge,
                tone: isSlotActive ? .accent : (summary.resolvedModelIDs.isEmpty ? .warning : .neutral),
                isMonospaced: true
            )
            Text(AppStrings.cognitiveNodeTitle(slot, manager: languageManager))
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
            Spacer(minLength: DSSpacing.xxs)
            if summary.isSessionOverride {
                DSBadge(
                    text: AppStrings.Orchestration.pipelineSlotSessionOverride(manager: languageManager),
                    tone: .info
                )
            }
            DSActivityRing(isActive: isSlotActive, tone: .accent)
        }
    }

    private func slotCardFooterRow(
        summary: PipelineSlotResolutionSummary,
        primaryModel: LLMModelDescriptor?
    ) -> some View {
        HStack(spacing: DSSpacing.xs) {
            if let primaryModel {
                Text(primaryModel.title)
                    .font(DSTypography.bodyMedium)
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                if summary.resolvedModelIDs.count > 1 {
                    DSBadge(
                        text: "\(Tokens.fallbackPrefix)\(summary.resolvedModelIDs.count - 1)",
                        tone: .info,
                        isMonospaced: true
                    )
                }
            } else if let degradation = summary.degradationHint {
                Text(degradationLabel(for: degradation))
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.statusWarning)
                    .lineLimit(1)
            } else {
                Text(AppStrings.Orchestration.modelsNotConnected(manager: languageManager))
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textMuted)
                    .lineLimit(1)
            }

            Spacer(minLength: .zero)

            Image(systemName: AppSymbols.chevronDown)
                .font(DSTypography.microBadge)
                .foregroundStyle(theme.textMuted)
        }
    }

    private func popoverModelRow(
        model: LLMModelDescriptor,
        slot: AgentModelModuleKind,
        summary: PipelineSlotResolutionSummary
    ) -> some View {
        let chainIndex = summary.resolvedModelIDs.firstIndex(of: model.id)
        let isEnabled = chainIndex != nil
        let showDefaultBadge = summary.showsDefaultFallbackBadge && model.isDefault

        return HStack(spacing: DSSpacing.xs) {
            DSPopoverOptionRow(
                title: model.title,
                subtitle: showDefaultBadge
                    ? AppStrings.Orchestration.pipelineSlotDefaultBadge(manager: languageManager)
                    : model.provider,
                systemImage: AppSymbols.cpu,
                isSelected: isEnabled,
                tone: isEnabled ? .accent : .neutral,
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
