// ABOUTME: FeatureOrchestration/Telemetry/TelemetrySessionAnalyticsDeckView.swift
// ROLE: Нижняя зона обсерватории — 3 карточки равной высоты (Токены и харнесс, Кэш и префикс, Исполнение и надёжность).
// BOUNDARIES: Чистая SwiftUI-вьюха поверх готовых проекций Domain и палитры DSTelemetryPalette; 0 фейковых $ и заглушек.
// CONTEXT: Зона 3 обсерватории телеметрии; выводит реальные сигналы для оптимизации харнесса (System Prompt, Tools, Cache Bust).

import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Нижняя сетка из 3 постоянных аналитических карточек равной высоты.
struct TelemetrySessionAnalyticsDeckView: View {
    private enum Tokens {
        static let progressBarHeight: CGFloat = 6
    }

    @Environment(\.theme) private var theme
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    let snapshot: TelemetryObservatorySnapshot

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    var body: some View {
        let palette = theme.telemetryPalette
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: DSSpacing.md) {
                tokensAndHarnessCard(palette: palette)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                cachingHealthCard(palette: palette)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                executionAndReliabilityCard
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: DSSpacing.md) {
                tokensAndHarnessCard(palette: palette)
                cachingHealthCard(palette: palette)
                executionAndReliabilityCard
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.telemetryAnalyticsDeck)
    }

    // MARK: - Card 1: Tokens & Harness

    private func tokensAndHarnessCard(palette: DSTelemetryPalette) -> some View {
        let econ = snapshot.economics
        let dash = AppStrings.Telemetry.dashPlaceholder(manager: languageManager)
        let costText = TelemetryChartThemeMapper.formatOptionalCost(econ.estimatedTotalCostUSD)
        let savingsText = TelemetryChartThemeMapper.formatOptionalCost(econ.estimatedCacheSavingsUSD)
        return DSSurfaceCard(padding: DSSpacing.sm) {
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                cardHeader(
                    title: AppStrings.Telemetry.economicsTitle(manager: languageManager),
                    systemImage: AppSymbols.telemetryChart
                )

                economicsMetricsRow(
                    econ: econ,
                    costText: costText,
                    savingsText: savingsText,
                    dash: dash,
                    palette: palette
                )
                economicsPromptLines(econ: econ)
                DSDivider()
                moduleShareBar(econ.moduleBreakdown)
                economicsModuleBreakdownList(econ.moduleBreakdown)

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func economicsMetricsRow(
        econ: TelemetryEconomicsProjection,
        costText: String?,
        savingsText: String?,
        dash: String,
        palette: DSTelemetryPalette
    ) -> some View {
        HStack(spacing: DSSpacing.sm) {
            keyMetric(
                label: AppStrings.Telemetry.tooltipTotalTokens(manager: languageManager),
                value: AgentTelemetryTokens.formatCompactTokens(econ.totalUsage.totalTokens),
                valueColor: theme.textPrimary
            )
            keyMetric(
                label: AppStrings.Telemetry.economicsCostLabel(manager: languageManager),
                value: costText ?? dash,
                valueColor: costText != nil ? theme.textPrimary : theme.textMuted
            )
            keyMetric(
                label: AppStrings.Telemetry.economicsSavingsLabel(manager: languageManager),
                value: savingsText ?? dash,
                valueColor: savingsText != nil ? palette.savingsAccent : theme.textMuted
            )
            keyMetric(
                label: AppStrings.Telemetry.economicsBurnRateLabel(manager: languageManager),
                value: AgentTelemetryTokens.formatCompactTokens(econ.averageTokensPerTurn),
                valueColor: theme.textSecondary
            )
        }
    }

    private func economicsPromptLines(econ: TelemetryEconomicsProjection) -> some View {
        let usage = econ.totalUsage
        return VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            metricLine(
                label: AppStrings.Telemetry.economicsSystemPromptLabel(manager: languageManager),
                value: "\(AgentTelemetryTokens.formatCompactTokens(econ.averageSystemPromptTokens)) (\(econ.systemPromptSharePercentage)%)"
            )
            metricLine(
                label: AppStrings.Telemetry.economicsToolsUtilLabel(manager: languageManager),
                value: "\(econ.totalEmittedTools) / \(econ.totalDeclaredTools)"
            )
            metricLine(
                label: AppStrings.Telemetry.tooltipUncached(manager: languageManager),
                value: AgentTelemetryTokens.formatCompactTokens(usage.uncachedInputTokens)
            )
            metricLine(
                label: AppStrings.Telemetry.tooltipOutputReasoning(manager: languageManager),
                value: "\(AgentTelemetryTokens.formatCompactTokens(usage.outputTokens)) / \(AgentTelemetryTokens.formatCompactTokens(usage.reasoningOutputTokens))"
            )
        }
    }

    private func economicsModuleBreakdownList(_ breakdown: [TelemetryModuleShare]) -> some View {
        HStack(spacing: DSSpacing.sm) {
            ForEach(breakdown) { item in
                HStack(spacing: DSSpacing.xxs) {
                    DSBadge(
                        text: AppStrings.cognitiveNodeTitle(item.moduleKind, manager: languageManager),
                        systemImage: AppSymbols.cognitiveNodeSymbol(for: item.moduleKind),
                        tone: TelemetryChartThemeMapper.moduleTone(for: item.moduleKind)
                    )
                    Text(AgentTelemetryTokens.formatCompactTokens(item.tokens))
                        .font(DSTypography.monoCaption)
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                    if let itemCost = TelemetryChartThemeMapper.formatOptionalCost(item.estimatedCostUSD) {
                        Text(itemCost)
                            .font(DSTypography.monoCaption)
                            .foregroundStyle(theme.textSecondary)
                            .lineLimit(1)
                    }
                }
                if item.id != breakdown.last?.id {
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private func moduleShareBar(_ shares: [TelemetryModuleShare]) -> some View {
        GeometryReader { proxy in
            HStack(spacing: 1) {
                let total = max(1, shares.reduce(0) { $0 + $1.tokens })
                if shares.allSatisfy({ $0.tokens == 0 }) {
                    RoundedRectangle(cornerRadius: DSRadius.xs, style: .continuous)
                        .fill(theme.borderSubtle.opacity(DSOpacity.borderTint))
                } else {
                    ForEach(shares) { item in
                        let width = max(0, proxy.size.width * (CGFloat(item.tokens) / CGFloat(total)))
                        if width > 0 {
                            RoundedRectangle(cornerRadius: DSRadius.xs, style: .continuous)
                                .fill(theme
                                    .toneColor(for: TelemetryChartThemeMapper.moduleTone(for: item.moduleKind)))
                                .frame(width: width)
                        }
                    }
                }
            }
        }
        .frame(height: Tokens.progressBarHeight)
    }

    // MARK: - Card 2: Caching & Prefix Health

    private func cachingHealthCard(palette: DSTelemetryPalette) -> some View {
        let cache = snapshot.fiveContourCache
        let serverHitPct = snapshot.economics.totalUsage.cacheHitPercentage
        return DSSurfaceCard(padding: DSSpacing.sm) {
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                HStack {
                    cardHeader(
                        title: AppStrings.Telemetry.cacheTitle(manager: languageManager),
                        systemImage: AppSymbols.telemetryCache
                    )
                    Spacer(minLength: DSSpacing.xs)
                    DSBadge(
                        text: "\(serverHitPct)%",
                        tone: .info,
                        isMonospaced: true
                    )
                }

                cachingContourRows(cache: cache, palette: palette)
                DSDivider()
                cachingReadWriteLine(usage: snapshot.economics.totalUsage)
                cachingHotColdFooter(cache: cache)

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func cachingContourRows(
        cache: TelemetryFiveContourCacheProjection,
        palette: DSTelemetryPalette
    ) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            contourRow(
                label: AppStrings.Orchestration.telemetryContourPinnedPrompt(manager: languageManager),
                value: "\(cache.pinnedStepsCount)/\(cache.totalStepsCount)",
                ratio: cache
                    .totalStepsCount > 0 ? Double(cache.pinnedStepsCount) / Double(cache.totalStepsCount) : 0,
                barColor: contourBarColor(.pinnedPrompt, in: palette)
            )
            contourRow(
                label: AppStrings.Orchestration.telemetryContourBranch(manager: languageManager),
                value: AgentTelemetryTokens.formatCompactTokens(cache.branchIsolatedSavedTokens),
                ratio: cacheRatio(cache.branchIsolatedSavedTokens, total: cache.totalSavedTokens),
                barColor: contourBarColor(.branchIsolation, in: palette)
            )
            contourRow(
                label: AppStrings.Orchestration.telemetryContourProgressive(manager: languageManager),
                value: AgentTelemetryTokens.formatCompactTokens(cache.progressiveDisclosureSavedTokens),
                ratio: cacheRatio(cache.progressiveDisclosureSavedTokens, total: cache.totalSavedTokens),
                barColor: contourBarColor(.progressiveDisclosure, in: palette)
            )
            contourRow(
                label: AppStrings.Orchestration.telemetryContourReadCache(manager: languageManager),
                value: "\(AgentTelemetryTokens.formatCompactTokens(cache.readCacheSavedTokens)) (\(cache.readCacheHitsCount))",
                ratio: cacheRatio(cache.readCacheSavedTokens, total: cache.totalSavedTokens),
                barColor: contourBarColor(.readCache, in: palette)
            )
            contourRow(
                label: AppStrings.Orchestration.telemetryContourCompaction(manager: languageManager),
                value: "\(AgentTelemetryTokens.formatCompactTokens(cache.compactionSavedTokens)) (\(cache.compactedMessagesCount))",
                ratio: cacheRatio(cache.compactionSavedTokens, total: cache.totalSavedTokens),
                barColor: contourBarColor(.compaction, in: palette)
            )
        }
    }

    private func cachingReadWriteLine(usage: LLMTokenUsage) -> some View {
        metricLine(
            label: "\(AppStrings.Telemetry.tooltipCacheRead(manager: languageManager)) / \(AppStrings.Telemetry.tooltipCacheWrite(manager: languageManager))",
            value: "\(AgentTelemetryTokens.formatCompactTokens(usage.cacheReadInputTokens)) (\(usage.cacheHitPercentage)%) / \(AgentTelemetryTokens.formatCompactTokens(usage.cacheCreationInputTokens))"
        )
    }

    private func cachingHotColdFooter(cache: TelemetryFiveContourCacheProjection) -> some View {
        HStack {
            Text(AppStrings.Telemetry.cacheHotCold(
                hot: cache.hotWindowStepsCount,
                cold: cache.coldWindowStepsCount,
                manager: languageManager
            ))
            .font(DSTypography.monoCaption)
            .foregroundStyle(theme.textSecondary)

            Spacer(minLength: DSSpacing.xs)

            if cache.bustReasonCounts.isEmpty {
                Text(AppStrings.Telemetry.cacheNoBusts(manager: languageManager))
                    .font(DSTypography.microBadge)
                    .foregroundStyle(theme.textMuted)
            } else if let topBust = cache.bustReasonCounts.sorted(by: { $0.value > $1.value }).first {
                DSBadge(
                    text: "\(topBust.key.rawValue) (\(topBust.value))",
                    tone: .warning,
                    isMonospaced: true
                )
            }
        }
    }

    private enum ContourColorSlot: Int {
        case pinnedPrompt = 0
        case branchIsolation = 1
        case progressiveDisclosure = 2
        case readCache = 4
        case compaction = 6
    }

    private func contourBarColor(_ slot: ContourColorSlot, in palette: DSTelemetryPalette) -> Color {
        palette.contourColor(at: slot.rawValue)
    }

    private func contourRow(label: String, value: String, ratio: Double, barColor: Color) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            HStack {
                Text(label)
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
                Spacer(minLength: DSSpacing.xs)
                Text(value)
                    .font(DSTypography.monoCaption)
                    .foregroundStyle(theme.textPrimary)
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: DSRadius.xs, style: .continuous)
                        .fill(theme.borderSubtle.opacity(DSOpacity.borderTint))
                    RoundedRectangle(cornerRadius: DSRadius.xs, style: .continuous)
                        .fill(barColor)
                        .frame(width: max(0, proxy.size.width * min(1, max(0, ratio))))
                }
            }
            .frame(height: Tokens.progressBarHeight)
        }
    }

    // MARK: - Card 3: Execution & Reliability

    private var executionAndReliabilityCard: some View {
        let perf = snapshot.performanceAndReliability
        let dash = AppStrings.Telemetry.dashPlaceholder(manager: languageManager)
        let toolDurationText = perf.toolDurationMilliseconds
            .map { AgentTelemetryTokens.formatDuration(milliseconds: $0) } ?? dash
        let toolSuccessText = perf.toolSuccessRatePercentage.map { "\($0)%" } ?? dash

        return DSSurfaceCard(padding: DSSpacing.sm) {
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                HStack {
                    cardHeader(
                        title: AppStrings.Telemetry.perfTitle(manager: languageManager),
                        systemImage: AppSymbols.telemetrySpeed
                    )
                    Spacer(minLength: DSSpacing.xs)
                    DSBadge(
                        text: TelemetryChartThemeMapper.formatSpeed(perf.averageTokensPerSecond),
                        tone: .info,
                        isMonospaced: true
                    )
                }

                VStack(alignment: .leading, spacing: DSSpacing.xs) {
                    metricLine(
                        label: AppStrings.Telemetry.perfStepsOpsLabel(manager: languageManager),
                        value: "\(perf.stepsCount) / \(perf.totalEmittedTools)"
                    )
                    metricLine(
                        label: AppStrings.Telemetry.perfTTFTAvgP95Label(manager: languageManager),
                        value: "\(AgentTelemetryTokens.formatDuration(milliseconds: perf.averageTTFTMilliseconds)) / \(AgentTelemetryTokens.formatDuration(milliseconds: perf.p95TTFTMilliseconds))"
                    )
                    metricLine(
                        label: AppStrings.Telemetry.perfLLMvsToolsLabel(manager: languageManager),
                        value: "\(AgentTelemetryTokens.formatDuration(milliseconds: perf.llmDurationMilliseconds)) / \(toolDurationText)"
                    )
                    metricLine(
                        label: AppStrings.Telemetry.perfToolSuccessLabel(manager: languageManager),
                        value: toolSuccessText
                    )
                    metricLine(
                        label: AppStrings.Telemetry.perfStepsPerTurnLabel(manager: languageManager),
                        value: TelemetryChartThemeMapper.formatStepsPerTurn(perf.averageStepsPerTurn)
                    )
                    metricLine(
                        label: AppStrings.Telemetry.perfFailoverErrorsUndoLabel(manager: languageManager),
                        value: "\(perf.failoverCount) / \(perf.failedStepsCount) / \(perf.undoRollbacksCount)"
                    )
                }

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    // MARK: - Shared Card Building Blocks

    private func cardHeader(title: String, systemImage: String) -> some View {
        HStack(spacing: DSSpacing.xs) {
            Image(systemName: systemImage)
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textSecondary)
            Text(title)
                .font(DSTypography.bodyMedium)
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
        }
    }

    private func keyMetric(label: String, value: String, valueColor: Color) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            Text(label)
                .font(DSTypography.microBadge)
                .foregroundStyle(theme.textMuted)
                .lineLimit(1)
            Text(value)
                .font(DSTypography.monoBody)
                .foregroundStyle(valueColor)
                .lineLimit(1)
        }
    }

    private func metricLine(label: String, value: String) -> some View {
        HStack(spacing: DSSpacing.xs) {
            Text(label)
                .font(DSTypography.caption)
                .foregroundStyle(theme.textMuted)
                .lineLimit(1)
            Spacer(minLength: DSSpacing.xs)
            Text(value)
                .font(DSTypography.monoCaption)
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
        }
    }

    private func cacheRatio(_ value: Int, total: Int) -> Double {
        guard total > 0 else { return 0 }
        return Double(value) / Double(total)
    }
}
