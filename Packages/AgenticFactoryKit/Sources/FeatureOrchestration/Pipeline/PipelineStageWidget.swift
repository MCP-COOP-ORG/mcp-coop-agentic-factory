// ABOUTME: FeatureOrchestration/Pipeline/PipelineStageWidget.swift
// ROLE: Autonomous widget for cognitive model slots ([THK]/[DEC]/[EXC]) and subagent lifecycle observability.
// BOUNDARIES: Pure SwiftUI view reading OrchestrationStore, SettingsStore, and ModalRouter; zero subagent chat switching.
// CONTEXT: spec/swift6-modular-architecture-sdd.md (Section 4, FeatureOrchestration)

import DesignSystem
import Domain
import PresentationState
package import SwiftUI

/// Displays cognitive pipeline model slots with fallback stack popovers and subagent lifecycle controls.
package struct PipelineStageWidget: View {
    @Environment(OrchestrationStore.self) private var orchestrationStore
    @Environment(SettingsStore.self) private var settingsStore
    @Environment(ModalRouter.self) private var modalRouter
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    @State private var activePopoverSlot: AgentModelModuleKind?

    package init() {}

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var availableSubagents: [AgentActorTag] {
        let catalogSubagents = orchestrationStore.agentCatalog.agents
            .map(\.actorTag)
            .filter(\.isSubAgent)
        if !catalogSubagents.isEmpty {
            return catalogSubagents
        }
        return AgentActorTag.sampleMultiAgentSquad.filter(\.isSubAgent)
    }

    package var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.xl) {
                pipelineSlotsSection
                DSDivider()
                subagentsSection
            }
            .padding(DSSpacing.lg)
        }
    }

    private var pipelineSlotsSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.md) {
            Text(AppStrings.Orchestration.pipelineSectionTitle(manager: languageManager))
                .font(DSTypography.sectionTitle)
                .foregroundStyle(theme.textPrimary)

            VStack(spacing: DSSpacing.sm) {
                ForEach(AgentModelModuleKind.allCases) { slot in
                    pipelineSlotTile(for: slot)
                }
            }
        }
    }

    private func pipelineSlotTile(for slot: AgentModelModuleKind) -> some View {
        let chain = orchestrationStore.modelChain(for: .mainAgent, slot: slot)
        let primaryModel = chain.first.flatMap { id in
            settingsStore.models.first(where: { $0.id == id })
        }
        let primaryLabel = primaryModel?.title
            ?? AppStrings.Orchestration.modelsNotConnected(manager: languageManager)

        var tags: [DSInfoTileTag] = [
            DSInfoTileTag(
                id: "primary",
                label: primaryLabel,
                systemImage: AppSymbols.cpu,
                tone: primaryModel != nil ? .accent : .neutral
            )
        ]
        if chain.count > 1 {
            tags.append(
                DSInfoTileTag(
                    id: "fallback",
                    label: "\(AppStrings.Orchestration.modelsFallbackSuffix(manager: languageManager)): \(chain.count - 1)",
                    tone: .info
                )
            )
        }

        let tileModel = DSInfoTileModel(
            id: slot.tileID(for: AgentActorTag.mainAgentCode),
            codeBadge: slot.bracketedBadge,
            title: AppStrings.cognitiveNodeTitle(slot, manager: languageManager),
            tone: chain.isEmpty ? .neutral : .accent,
            isPinned: true,
            isActive: !chain.isEmpty,
            activeCount: chain.isEmpty ? nil : chain.count,
            tags: tags,
            trailingSymbol: AppSymbols.chevronDown
        )

        return DSInfoTile(
            model: tileModel,
            isSelected: activePopoverSlot == slot,
            accessibilityID: AppAccessibilityIDs.Orchestration.pipelineSlotTile(slot.rawValue),
            onSelect: {
                activePopoverSlot = (activePopoverSlot == slot) ? nil : slot
            }
        )
        .popover(
            isPresented: Binding(
                get: { activePopoverSlot == slot },
                set: { isPresented in
                    if !isPresented && activePopoverSlot == slot {
                        activePopoverSlot = nil
                    }
                }
            ),
            arrowEdge: .trailing
        ) {
            slotModelPopover(for: slot, chain: chain)
        }
    }

    private func slotModelPopover(for slot: AgentModelModuleKind, chain: [UUID]) -> some View {
        DSPopoverContainer {
            VStack(alignment: .leading, spacing: DSSpacing.sm) {
                Text(AppStrings.cognitiveNodeTitle(slot, manager: languageManager))
                    .font(DSTypography.cardTitle)
                    .foregroundStyle(theme.textPrimary)

                Text(AppStrings.Orchestration.modelsPopoverSubtitle(manager: languageManager))
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textSecondary)

                DSDivider()

                if settingsStore.models.isEmpty {
                    Text(AppStrings.Orchestration.modelsNotConnected(manager: languageManager))
                        .font(DSTypography.caption)
                        .foregroundStyle(theme.textMuted)
                        .padding(.vertical, DSSpacing.xs)
                } else {
                    ForEach(settingsStore.models) { model in
                        let isAssigned = chain.contains(model.id)
                        let roleBadge: String = {
                            if chain.first == model.id {
                                return "\(model.provider) · \(AppStrings.Orchestration.modelsPrimarySuffix(manager: languageManager))"
                            }
                            if isAssigned {
                                return "\(model.provider) · \(AppStrings.Orchestration.modelsFallbackSuffix(manager: languageManager))"
                            }
                            return model.provider
                        }()

                        DSPopoverOptionRow(
                            title: model.title,
                            subtitle: roleBadge,
                            systemImage: AppSymbols.cpu,
                            isSelected: isAssigned,
                            tone: isAssigned ? .accent : .neutral,
                            accessibilityID: AppAccessibilityIDs.Orchestration.pipelineModelOption(model.id.uuidString)
                        ) {
                            Task {
                                if isAssigned {
                                    await orchestrationStore.removeModelFromSlot(
                                        modelID: model.id,
                                        slot: slot,
                                        for: .mainAgent
                                    )
                                } else {
                                    await orchestrationStore.assignModelToSlot(
                                        modelID: model.id,
                                        slot: slot,
                                        for: .mainAgent
                                    )
                                }
                            }
                        }
                    }
                }

                DSDivider()

                DSButton(
                    title: AppStrings.Orchestration.modelsPopoverAddModel(manager: languageManager),
                    leadingSymbol: AppSymbols.plus,
                    variant: .ghost,
                    size: .compact,
                    accessibilityID: AppAccessibilityIDs.Orchestration.pipelineAddModelButton
                ) {
                    activePopoverSlot = nil
                    modalRouter.present(.settings)
                }
            }
        }
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.pipelineSlotPopover(slot.rawValue))
    }

    private var subagentsSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.md) {
            Text(AppStrings.Orchestration.subagentsSectionTitle(manager: languageManager))
                .font(DSTypography.sectionTitle)
                .foregroundStyle(theme.textPrimary)

            VStack(spacing: DSSpacing.sm) {
                ForEach(availableSubagents) { actorTag in
                    subagentTile(for: actorTag)
                }
            }

            if orchestrationStore.selectedAgentTag.isSubAgent {
                subagentInspectorCard(for: orchestrationStore.selectedAgentTag)
            }
        }
    }

    private func subagentTile(for actorTag: AgentActorTag) -> some View {
        let state = orchestrationStore.lifecycleState(for: actorTag)
        let manifest = orchestrationStore.agentCatalog.manifest(for: actorTag)
        let title = manifest?.name ?? AppStrings.actorRoleTitle(actorTag, manager: languageManager)
        let tone = toneForLifecycle(state)

        let tileModel = DSInfoTileModel(
            id: actorTag.id,
            codeBadge: actorTag.bracketedBadge,
            title: title,
            tone: tone,
            isPinned: false,
            isActive: state.isWorking,
            tags: [
                DSInfoTileTag(
                    id: "lifecycle",
                    label: AppStrings.subagentStateTitle(state, manager: languageManager),
                    tone: tone
                )
            ]
        )

        return DSInfoTile(
            model: tileModel,
            isSelected: orchestrationStore.selectedAgentTag == actorTag,
            accessibilityID: AppAccessibilityIDs.Orchestration.subagentCard(actorTag.code),
            onSelect: {
                orchestrationStore.selectAgent(actorTag)
            }
        )
    }

    private func subagentInspectorCard(for actorTag: AgentActorTag) -> some View {
        let state = orchestrationStore.lifecycleState(for: actorTag)
        let context = orchestrationStore.subagentWorkingContexts[actorTag] ?? .empty
        let tone = toneForLifecycle(state)

        return DSSurfaceCard {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                HStack(spacing: DSSpacing.sm) {
                    DSBadge(text: actorTag.bracketedBadge, tone: .accent, isMonospaced: true)
                    Text(AppStrings.actorRoleTitle(actorTag, manager: languageManager))
                        .font(DSTypography.cardTitle)
                        .foregroundStyle(theme.textPrimary)
                    Spacer()
                    DSBadge(
                        text: AppStrings.subagentStateTitle(state, manager: languageManager),
                        tone: tone
                    )
                }

                Text(AppStrings.Orchestration.subagentControlSubtitle(manager: languageManager))
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textSecondary)

                DSDivider()

                VStack(alignment: .leading, spacing: DSSpacing.xs) {
                    Text(AppStrings.Orchestration.subagentBriefTitle(manager: languageManager))
                        .font(DSTypography.captionMedium)
                        .foregroundStyle(theme.textPrimary)

                    Text(
                        context.activeBrief
                            ?? AppStrings.Orchestration.subagentNoBrief(manager: languageManager)
                    )
                    .font(DSTypography.body)
                    .foregroundStyle(context.activeBrief == nil ? theme.textMuted : theme.textSecondary)
                }

                if !context.touchedFiles.isEmpty {
                    VStack(alignment: .leading, spacing: DSSpacing.xs) {
                        ForEach(context.touchedFiles) { file in
                            HStack(spacing: DSSpacing.sm) {
                                Image(systemName: AppSymbols.document)
                                    .font(DSTypography.caption)
                                    .foregroundStyle(theme.textMuted)
                                Text(file.relativePath)
                                    .font(DSTypography.monoCaption)
                                    .foregroundStyle(theme.textPrimary)
                                    .lineLimit(1)
                                Spacer()
                                DSBadge(
                                    text: file.wasModified
                                        ? AppStrings.Orchestration.subagentModifiedTag(manager: languageManager)
                                        : AppStrings.Orchestration.subagentReadTag(manager: languageManager),
                                    tone: file.wasModified ? .warning : .neutral
                                )
                            }
                        }
                    }
                }

                HStack(spacing: DSSpacing.sm) {
                    DSButton(
                        title: AppStrings.Orchestration.subagentSleepResetButton(manager: languageManager),
                        leadingSymbol: AppSymbols.undo,
                        variant: .secondary,
                        size: .compact,
                        accessibilityID: AppAccessibilityIDs.Orchestration.subagentSleepButton
                    ) {
                        Task {
                            await orchestrationStore.setSubagentOverride(.sleeping, for: actorTag)
                        }
                    }

                    DSButton(
                        title: AppStrings.Orchestration.subagentStopButton(manager: languageManager),
                        leadingSymbol: AppSymbols.stop,
                        variant: .destructive,
                        size: .compact,
                        accessibilityID: AppAccessibilityIDs.Orchestration.subagentStopButton
                    ) {
                        Task {
                            await orchestrationStore.setSubagentOverride(.stopped, for: actorTag)
                        }
                    }
                }
            }
        }
    }

    private func toneForLifecycle(_ state: SubagentLifecycleState) -> DSTone {
        switch state {
        case .working:
            return .success
        case .standby:
            return .info
        case .sleeping:
            return .neutral
        case .stopped:
            return .warning
        }
    }
}
