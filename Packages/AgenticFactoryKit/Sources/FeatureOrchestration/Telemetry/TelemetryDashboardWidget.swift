// ABOUTME: FeatureOrchestration/Telemetry/TelemetryDashboardWidget.swift
// ROLE: Autonomous widget for 3-level LLM token usage and 5-contour KV-cache analytics.
// BOUNDARIES: Pure SwiftUI view reading OrchestrationStore telemetry snapshots; zero Engine* or persistence imports.
// CONTEXT: spec/swift6-modular-architecture-sdd.md (Section 4, FeatureOrchestration)

import DesignSystem
import Domain
import PresentationState
package import SwiftUI

private enum Symbols {
    static let chart = "chart.bar.xaxis"
    static let gauge = "gauge.with.dots.needle.67percent"
}

/// Displays session-wide and per-agent LLM token consumption alongside 5-contour KV-cache savings.
package struct TelemetryDashboardWidget: View {
    @Environment(OrchestrationStore.self) private var orchestrationStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    package init() {}

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var sortedAgents: [AgentActorTag] {
        orchestrationStore.telemetryByAgent.keys.sorted { $0.code < $1.code }
    }

    package var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.lg) {
                Text(AppStrings.Orchestration.telemetrySectionTitle(manager: languageManager))
                    .font(DSTypography.sectionTitle)
                    .foregroundStyle(theme.textPrimary)

                if let snapshot = orchestrationStore.sessionTelemetry {
                    sessionSummaryCard(snapshot)
                    contoursCard(snapshot)

                    if !sortedAgents.isEmpty {
                        agentsBreakdownSection
                    }
                } else {
                    DSEmptyState(
                        systemImage: Symbols.chart,
                        title: AppStrings.Orchestration.telemetryEmptyTitle(manager: languageManager),
                        subtitle: AppStrings.Orchestration.telemetryEmptySubtitle(manager: languageManager)
                    )
                }
            }
            .padding(DSSpacing.lg)
        }
    }

    private func sessionSummaryCard(_ snapshot: AgentSessionTelemetrySnapshot) -> some View {
        let usage = snapshot.totalUsage
        return DSSurfaceCard {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                HStack(spacing: DSSpacing.sm) {
                    Image(systemName: Symbols.gauge)
                        .foregroundStyle(theme.accentPrimary)
                    Text(AppStrings.actorBadge(snapshot.agentActor))
                        .font(DSTypography.monoCaption)
                        .foregroundStyle(theme.textSecondary)
                    Spacer()
                    DSBadge(
                        text: AgentTelemetryTokens.formatDuration(milliseconds: snapshot.totalDurationMilliseconds),
                        tone: .info,
                        isMonospaced: true
                    )
                }

                HStack(spacing: DSSpacing.lg) {
                    metricCell(
                        title: AppStrings.Orchestration.telemetryInputTokens(manager: languageManager),
                        value: AgentTelemetryTokens.formatCompactTokens(usage.inputTokens)
                    )
                    metricCell(
                        title: AppStrings.Orchestration.telemetryOutputTokens(manager: languageManager),
                        value: AgentTelemetryTokens.formatCompactTokens(usage.outputTokens)
                    )
                    metricCell(
                        title: AppStrings.Orchestration.telemetryCacheRead(manager: languageManager),
                        value: "\(AgentTelemetryTokens.formatCompactTokens(usage.cacheReadInputTokens)) (\(usage.cacheHitPercentage)%)"
                    )
                    metricCell(
                        title: AppStrings.Orchestration.telemetryCacheCreation(manager: languageManager),
                        value: AgentTelemetryTokens.formatCompactTokens(usage.cacheCreationInputTokens)
                    )
                }

                HStack(spacing: DSSpacing.xs) {
                    Text(AppStrings.Orchestration.telemetrySavedLocallyPrefix(manager: languageManager))
                        .font(DSTypography.caption)
                        .foregroundStyle(theme.textSecondary)
                    DSBadge(
                        text: AgentTelemetryTokens.formatCompactTokens(snapshot.totalLocallySavedTokens),
                        tone: .success,
                        isMonospaced: true
                    )
                }
            }
        }
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.telemetrySummaryCard)
    }

    private func metricCell(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            Text(title)
                .font(DSTypography.caption)
                .foregroundStyle(theme.textMuted)
            Text(value)
                .font(DSTypography.monoBody)
                .foregroundStyle(theme.textPrimary)
        }
    }

    private func contoursCard(_ snapshot: AgentSessionTelemetrySnapshot) -> some View {
        let allSteps = snapshot.turns.flatMap(\.steps)
        let pinnedSteps = allSteps.filter(\.cacheAnalytics.isSystemPromptPinned).count
        let branchSaved = allSteps.reduce(0) { $0 + $1.cacheAnalytics.branchIsolatedSavedTokens }
        let progressiveSaved = allSteps.reduce(0) { $0 + $1.cacheAnalytics.progressiveDisclosureSavedTokens }
        let readCacheSaved = allSteps.reduce(0) { $0 + $1.cacheAnalytics.readCacheSavedTokens }
        let compactionSaved = allSteps.reduce(0) { $0 + $1.cacheAnalytics.compactionSavedTokens }

        return DSSurfaceCard {
            VStack(alignment: .leading, spacing: DSSpacing.sm) {
                Text(AppStrings.Orchestration.telemetryContoursHeader(manager: languageManager))
                    .font(DSTypography.cardTitle)
                    .foregroundStyle(theme.textPrimary)

                contourRow(
                    title: AppStrings.Orchestration.telemetryContourPinnedPrompt(manager: languageManager),
                    value: "\(pinnedSteps) / \(allSteps.count)"
                )
                contourRow(
                    title: AppStrings.Orchestration.telemetryContourBranch(manager: languageManager),
                    value: AgentTelemetryTokens.formatCompactTokens(branchSaved)
                )
                contourRow(
                    title: AppStrings.Orchestration.telemetryContourProgressive(manager: languageManager),
                    value: AgentTelemetryTokens.formatCompactTokens(progressiveSaved)
                )
                contourRow(
                    title: AppStrings.Orchestration.telemetryContourReadCache(manager: languageManager),
                    value: AgentTelemetryTokens.formatCompactTokens(readCacheSaved)
                )
                contourRow(
                    title: AppStrings.Orchestration.telemetryContourCompaction(manager: languageManager),
                    value: AgentTelemetryTokens.formatCompactTokens(compactionSaved)
                )
            }
        }
    }

    private func contourRow(title: String, value: String) -> some View {
        HStack {
            Text(title)
                .font(DSTypography.caption)
                .foregroundStyle(theme.textSecondary)
            Spacer()
            Text(value)
                .font(DSTypography.monoCaption)
                .foregroundStyle(theme.textPrimary)
        }
    }

    private var agentsBreakdownSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            ForEach(sortedAgents) { actorTag in
                if let agentSnapshot = orchestrationStore.telemetryByAgent[actorTag] {
                    let tileModel = DSInfoTileModel(
                        id: AgentTelemetryTokens.summaryTileID(for: actorTag),
                        codeBadge: actorTag.bracketedBadge,
                        title: AppStrings.actorRoleTitle(actorTag, manager: languageManager),
                        tone: agentSnapshot.isAnyTurnRunning ? .success : .neutral,
                        isActive: agentSnapshot.isAnyTurnRunning,
                        tags: [
                            DSInfoTileTag(
                                id: "input",
                                label: AgentTelemetryTokens.formatCompactTokens(agentSnapshot.totalUsage.inputTokens),
                                tone: .info
                            ),
                            DSInfoTileTag(
                                id: "output",
                                label: AgentTelemetryTokens.formatCompactTokens(agentSnapshot.totalUsage.outputTokens),
                                tone: .neutral
                            ),
                            DSInfoTileTag(
                                id: "saved",
                                label: AgentTelemetryTokens.formatCompactTokens(agentSnapshot.totalLocallySavedTokens),
                                tone: .success
                            )
                        ]
                    )

                    DSInfoTile(
                        model: tileModel,
                        isSelected: orchestrationStore.selectedAgentTag == actorTag,
                        accessibilityID: AppAccessibilityIDs.Orchestration.telemetryAgentTile(actorTag.code),
                        onSelect: {
                            orchestrationStore.selectAgent(actorTag)
                        }
                    )
                }
            }
        }
    }
}
