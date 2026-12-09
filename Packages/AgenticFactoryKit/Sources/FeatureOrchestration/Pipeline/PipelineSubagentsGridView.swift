// ABOUTME: FeatureOrchestration/Pipeline/PipelineSubagentsGridView.swift
// ROLE: Дерево живого отряда нанятых агентов сессии (parent -> children) с бейджами #H-N и пустым состоянием без заглушек.
// BOUNDARIES: Чистый SwiftUI-слой над OrchestrationStore.pipelineAgentTree и ChatSessionStore.activeHandoffChips без I/O.
// CONTEXT: Заменяет статические заглушки ролей на динамическую иерархию нанятых специалистов в пульте Pipeline.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Иерархическое дерево живых нанятых агентов активной сессии в пульте `Pipeline`.
struct PipelineSubagentsGridView: View {
    @Environment(\.theme) private var theme
    @Environment(OrchestrationStore.self) private var orchestrationStore
    @Environment(ChatSessionStore.self) private var injectedChatSessionStore: ChatSessionStore?
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    @State private var inspectedActorCode: String?

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    var body: some View {
        let handoffChips = injectedChatSessionStore?.activeHandoffChips ?? []
        let tree = orchestrationStore.pipelineAgentTree(handoffChips: handoffChips)

        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            if !tree.hasNonRootHiredAgents {
                emptySquadView
            } else {
                VStack(alignment: .leading, spacing: DSSpacing.xs) {
                    ForEach(tree.roots) { rootNode in
                        PipelineAgentTreeNodeView(
                            node: rootNode,
                            depth: 0,
                            languageManager: languageManager,
                            inspectedAgentCode: $inspectedActorCode
                        )
                    }
                }
            }
        }
        .onChange(of: orchestrationStore.activeSessionID) { _, _ in
            inspectedActorCode = nil
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.pipelineSubagentGrid)
    }

    private var emptySquadView: some View {
        DSEmptyState(
            systemImage: AppSymbols.telemetryAgents,
            title: AppStrings.SquadHandoffs.pipelineEmptySquadTitle(manager: languageManager),
            subtitle: AppStrings.SquadHandoffs.pipelineEmptySquadSubtitle(manager: languageManager)
        )
        .frame(maxWidth: .infinity)
        .padding(DSSpacing.lg)
        .background(
            RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                .fill(theme.surfaceElevated)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                .strokeBorder(theme.borderSubtle, lineWidth: DSStroke.subtle)
        )
    }
}
