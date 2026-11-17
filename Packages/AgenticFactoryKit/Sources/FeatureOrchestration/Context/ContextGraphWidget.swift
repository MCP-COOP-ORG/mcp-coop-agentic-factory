// ABOUTME: FeatureOrchestration/Context/ContextGraphWidget.swift
// ROLE: Autonomous widget for inspecting the fractal .context/ v3.0 architectural spanning tree, module boundaries, relations, and validation status.
// BOUNDARIES: Pure SwiftUI view reading OrchestrationStore; zero direct file I/O or AST scanning.
// CONTEXT: .context/entities/modules/mod-feature-orchestration.md

import DesignSystem
import Domain
import PresentationState
package import SwiftUI

/// Displays the `.context/` v3.0 spanning tree, validator warnings, token budget, and node detail inspector.
package struct ContextGraphWidget: View {
    @Environment(OrchestrationStore.self) private var orchestrationStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    @State private var selectedNodeID: String?

    package init() {}

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var selectedNode: ContextGraphNodeDescriptor? {
        guard let graph = orchestrationStore.contextGraph else { return nil }
        if let selectedNodeID, let matched = graph.nodesByID[selectedNodeID] {
            return matched
        }
        return graph.rootIndexNode ?? graph.orderedNodes.first
    }

    package var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.lg) {
                headerRow

                if let graph = orchestrationStore.contextGraph, !graph.isEmpty {
                    if !graph.untrackedSwiftRelativePaths.isEmpty {
                        DSBanner(
                            tone: .warning,
                            leadingSymbol: AppSymbols.statusWarning,
                            title: AppStrings.Orchestration.contextSectionTitle(manager: languageManager),
                            message: AppStrings.Orchestration.contextUntracked(
                                graph.untrackedSwiftRelativePaths.count,
                                manager: languageManager
                            )
                        )
                    }

                    VStack(spacing: DSSpacing.xxs) {
                        ForEach(graph.orderedNodes) { node in
                            nodeRow(node)
                        }
                    }

                    if let node = selectedNode {
                        nodeDetailCard(node)
                    }
                } else {
                    DSEmptyState(
                        systemImage: AppSymbols.contextGraph,
                        title: AppStrings.Orchestration.contextEmptyTitle(manager: languageManager),
                        subtitle: AppStrings.Orchestration.contextEmptySubtitle(manager: languageManager),
                        actionTitle: AppStrings.Orchestration.contextRefreshButton(manager: languageManager),
                        onAction: {
                            Task {
                                await orchestrationStore.refreshContextGraph()
                            }
                        }
                    )
                }
            }
            .padding(DSSpacing.lg)
        }
    }

    private var headerRow: some View {
        HStack(spacing: DSSpacing.sm) {
            Text(AppStrings.Orchestration.contextSectionTitle(manager: languageManager))
                .font(DSTypography.sectionTitle)
                .foregroundStyle(theme.textPrimary)

            if let graph = orchestrationStore.contextGraph, !graph.isEmpty {
                DSBadge(
                    text: AppStrings.Orchestration.contextTokens(
                        graph.totalMarkdownTokens,
                        manager: languageManager
                    ),
                    tone: .info,
                    isMonospaced: true
                )
            }

            Spacer()

            DSButton(
                title: AppStrings.Orchestration.contextRefreshButton(manager: languageManager),
                leadingSymbol: AppSymbols.refresh,
                variant: .secondary,
                size: .compact,
                isLoading: orchestrationStore.isLoading,
                accessibilityID: AppAccessibilityIDs.Orchestration.contextRefreshButton
            ) {
                Task {
                    await orchestrationStore.refreshContextGraph()
                }
            }
        }
    }

    private func nodeRow(_ node: ContextGraphNodeDescriptor) -> some View {
        let tone: DSTone = switch node.worstValidationStatus {
        case .error: .danger
        case .warning: .warning
        case nil: .neutral
        }

        return DSTreeRow(
            title: node.title,
            subtitle: AppStrings.Orchestration.contextTokens(node.markdownTokens, manager: languageManager),
            systemImage: AppSymbols.document,
            indentLevel: node.treeDepth,
            isSelected: selectedNode?.id == node.id,
            badgeText: node.kind.codeBadge,
            tone: tone,
            accessibilityID: AppAccessibilityIDs.Orchestration.contextNodeRow(node.id),
            onSelect: {
                selectedNodeID = node.id
            }
        )
    }

    private func boundaryChips(for boundary: ContextModuleBoundaryPassport) -> [String] {
        [boundary.unit, boundary.execution, boundary.visibility]
            .filter { !$0.isEmpty } + boundary.constraints
    }

    private func nodeDetailCard(_ node: ContextGraphNodeDescriptor) -> some View {
        DSSurfaceCard {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                HStack(spacing: DSSpacing.sm) {
                    DSBadge(text: node.kind.codeBadge, tone: .accent, isMonospaced: true)
                    Text(node.title)
                        .font(DSTypography.cardTitle)
                        .foregroundStyle(theme.textPrimary)
                    Spacer()
                    if !node.validationIssues.isEmpty {
                        DSBadge(
                            text: AppStrings.Orchestration.contextIssues(
                                node.validationIssues.count,
                                manager: languageManager
                            ),
                            tone: node.worstValidationStatus == .error ? .danger : .warning
                        )
                    }
                }

                Text(node.relativeDisplayPath)
                    .font(DSTypography.monoCaption)
                    .foregroundStyle(theme.textMuted)

                if let boundary = node.boundary, !boundary.isEmpty {
                    let chips = boundaryChips(for: boundary)
                    if !chips.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: DSSpacing.xs) {
                                ForEach(chips, id: \.self) { chip in
                                    DSChip(text: chip, tone: .accent)
                                }
                            }
                        }
                    }
                }

                if !node.summaryText.isEmpty {
                    Text(node.summaryText)
                        .font(DSTypography.body)
                        .foregroundStyle(theme.textSecondary)
                }

                if !node.tags.isEmpty {
                    VStack(alignment: .leading, spacing: DSSpacing.xs) {
                        Text(AppStrings.Orchestration.contextTagsHeader(manager: languageManager))
                            .font(DSTypography.captionMedium)
                            .foregroundStyle(theme.textPrimary)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: DSSpacing.xs) {
                                ForEach(node.tags, id: \.self) { tag in
                                    DSChip(text: tag, tone: .neutral)
                                }
                            }
                        }
                    }
                }

                if !node.relations.isEmpty {
                    VStack(alignment: .leading, spacing: DSSpacing.xs) {
                        Text(AppStrings.Orchestration.contextRelationsHeader(manager: languageManager))
                            .font(DSTypography.captionMedium)
                            .foregroundStyle(theme.textPrimary)

                        ForEach(node.relations, id: \.formattedTooltipLine) { edge in
                            HStack(spacing: DSSpacing.xs) {
                                DSBadge(
                                    text: edge.kind.rawValue,
                                    tone: edge.isBroken ? .danger : .info,
                                    isMonospaced: true
                                )
                                Text(edge.rawTarget)
                                    .font(DSTypography.monoCaption)
                                    .foregroundStyle(edge.isBroken ? theme.statusError : theme.textSecondary)
                            }
                        }
                    }
                }
            }
        }
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.contextDetailCard)
    }
}
