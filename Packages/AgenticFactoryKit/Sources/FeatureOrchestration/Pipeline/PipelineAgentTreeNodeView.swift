// ABOUTME: FeatureOrchestration/Pipeline/PipelineAgentTreeNodeView.swift
// ROLE: Рекурсивный узел иерархии parent -> children для живых нанятых агентов сессии в пульте Pipeline.
// BOUNDARIES: Чистое SwiftUI-представление поверх OrchestrationStore и PipelineAgentTreeNode без импортов Engine*.
// CONTEXT: Рендерит отступ по глубине дерева, статус жизненного цикла, изоляцию, входящие/исходящие #H-N и роспуск.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Рекурсивный узел дерева живых нанятых агентов отряда (`parent -> children`).
struct PipelineAgentTreeNodeView: View {
    private enum Tokens {
        static let maxVisibleHandoffBadges = 4
        static let inboundPrefix = "← "
        static let outboundPrefix = "→ "
    }

    @Environment(\.theme) private var theme
    @Environment(OrchestrationStore.self) private var orchestrationStore

    @Environment(\.openAgentHarness) private var openAgentHarness

    let node: PipelineAgentTreeNode
    let depth: Int
    let languageManager: LanguageManager
    @Binding var inspectedAgentCode: String?

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            nodeCard
            ForEach(node.children) { child in
                PipelineAgentTreeNodeView(
                    node: child,
                    depth: depth + 1,
                    languageManager: languageManager,
                    inspectedAgentCode: $inspectedAgentCode
                )
            }
        }
    }

    private var nodeCard: some View {
        let descriptor = node.descriptor
        let isInspectorPresented = inspectedAgentCode == descriptor.id.code
        let leadingIndent = CGFloat(max(0, depth)) * DSControlMetrics.treeIndentStep

        return HStack(spacing: DSSpacing.sm) {
            Button {
                if let openAgentHarness {
                    openAgentHarness(descriptor.id)
                } else {
                    inspectedAgentCode = isInspectorPresented ? nil : descriptor.id.code
                }
            } label: {
                nodeSummaryContent(for: descriptor)
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
            .pointingHandCursor()

            inspectorButton(for: descriptor, isPresented: isInspectorPresented)

            if !descriptor.isRoot {
                dismissButton(for: descriptor)
            }
        }
        .padding(.horizontal, DSSpacing.sm)
        .padding(.vertical, DSSpacing.xs)
        .background(
            RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                .fill(isInspectorPresented ? theme.surfaceSelected : theme.surfaceElevated)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                .strokeBorder(
                    isInspectorPresented ? theme.accentPrimary : theme.borderSubtle,
                    lineWidth: DSStroke.subtle
                )
        )
        .padding(.leading, leadingIndent)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.pipelineAgentTreeNode(descriptor.id.code))
        .popover(
            isPresented: Binding(
                get: { inspectedAgentCode == descriptor.id.code },
                set: { isPresented in
                    if !isPresented, inspectedAgentCode == descriptor.id.code {
                        inspectedAgentCode = nil
                    }
                }
            ),
            arrowEdge: .trailing
        ) {
            PipelineSubagentInspectorPopoverView(entry: makeInspectorEntry(for: descriptor))
        }
    }

    private func nodeSummaryContent(for descriptor: AgentInstanceDescriptor) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            HStack(spacing: DSSpacing.xs) {
                DSAgentAvatar(
                    label: theme.actorAvatarLabel(for: descriptor.id),
                    tone: theme.tone(for: descriptor.id),
                    size: .compact,
                    isActive: descriptor.lifecycleState.isWorking
                )

                Text(descriptor.displayName)
                    .font(DSTypography.cardTitle)
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)

                DSBadge(text: descriptor.id.displayLabel, tone: .neutral, isMonospaced: true)

                DSBadge(
                    text: AppStrings.SquadHandoffs.departmentTitle(descriptor.department, manager: languageManager),
                    tone: .neutral
                )

                DSBadge(
                    text: AppStrings.SquadHandoffs.workspaceIsolationModeTitle(
                        descriptor.isolationMode,
                        manager: languageManager
                    ),
                    tone: descriptor.isolationMode == .isolatedCoW ? .info : .neutral
                )

                Spacer(minLength: .zero)

                DSBadge(
                    text: AppStrings.SquadHandoffs.lifecycleStateTitle(
                        descriptor.lifecycleState,
                        manager: languageManager
                    ),
                    tone: descriptor.lifecycleState.pipelineTone
                )
            }

            if !node.inboundHandoffs.isEmpty || !node.outboundHandoffs.isEmpty {
                handoffBadgesRow
            }
        }
        .contentShape(.rect)
    }

    private var handoffBadgesRow: some View {
        HStack(spacing: DSSpacing.xs) {
            ForEach(node.inboundHandoffs.prefix(Tokens.maxVisibleHandoffBadges)) { chip in
                DSBadge(
                    text: "\(Tokens.inboundPrefix)\(chip.id.displayTag)",
                    tone: chip.status.dsTone,
                    isMonospaced: true
                )
            }
            ForEach(node.outboundHandoffs.prefix(Tokens.maxVisibleHandoffBadges)) { chip in
                DSBadge(
                    text: "\(Tokens.outboundPrefix)\(chip.id.displayTag)",
                    tone: chip.status.dsTone,
                    isMonospaced: true
                )
            }
            Spacer(minLength: .zero)
        }
        .padding(.leading, DSControlMetrics.largeIconSlot)
    }

    private func inspectorButton(for descriptor: AgentInstanceDescriptor, isPresented: Bool) -> some View {
        Button {
            inspectedAgentCode = isPresented ? nil : descriptor.id.code
        } label: {
            DSButtonLabel(leadingSymbol: AppSymbols.infoOutline)
        }
        .buttonStyle(.ds(.bare(
            tone: .neutral,
            size: .s,
            behavior: DSButtonBehavior(
                isActive: isPresented,
                tooltip: AppStrings.SquadHandoffs.pipelineInspectorTooltip(manager: languageManager)
            )
        )))
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.pipelineAgentInspectorButton(descriptor.id.code))
    }

    private func dismissButton(for descriptor: AgentInstanceDescriptor) -> some View {
        Button {
            Task {
                await orchestrationStore.dismissAgent(descriptor.id)
            }
        } label: {
            DSButtonLabel(leadingSymbol: AppSymbols.dismissAgent)
        }
        .buttonStyle(.ds(.bare(
            tone: .danger,
            size: .s,
            behavior: DSButtonBehavior(
                tooltip: AppStrings.SquadHandoffs.pipelineDismissTooltip(manager: languageManager)
            )
        )))
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.pipelineAgentDismissButton(descriptor.id.code))
    }

    private func makeInspectorEntry(for descriptor: AgentInstanceDescriptor) -> PipelineSubagentGridEntry {
        if let existing = orchestrationStore.orderedSubagentEntries.first(where: { $0.actorTag == descriptor.id }) {
            return existing
        }
        return PipelineSubagentGridEntry(
            actorTag: descriptor.id,
            displayName: descriptor.displayName,
            isPinned: orchestrationStore.isHarnessAgentPinned(descriptor.id),
            lifecycleState: descriptor.lifecycleState.asSubagentLifecycleState,
            roleSpec: orchestrationStore.roleSpecsByTag[descriptor.id],
            workingContext: orchestrationStore.subagentWorkingContexts[descriptor.id] ?? .empty
        )
    }
}

private extension AgentLifecycleState {
    var pipelineTone: DSTone {
        switch self {
        case .working: .accent
        case .standby: .success
        case .stalled: .warning
        case .dismissed: .neutral
        }
    }
}
