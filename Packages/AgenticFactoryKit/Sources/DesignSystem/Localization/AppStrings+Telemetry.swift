// ABOUTME: DesignSystem/Localization/AppStrings+Telemetry.swift
// ROLE: Типизированные локализованные строки EN/RU для 3-зонной обсерватории телеметрии.
// BOUNDARIES: Чистый слой локализации DesignSystem поверх AppStrings.tr/trFormat без логики расчётов и импортов Engine*.
// CONTEXT: Обеспечивает единый словарь заголовков, метрик харнесса, тултипов и статусов для всех компонентов FeatureOrchestration/Telemetry.

import Foundation

package extension AppStrings {
    /// Локализованные строки для 3-зонной обсерватории телеметрии.
    enum Telemetry {
        private enum Keys {
            static let observatoryTitle = "telemetry.observatory.title"
            static let groupingByAgent = "telemetry.grouping.byAgent"
            static let groupingByModel = "telemetry.grouping.byModel"
            static let summaryLabel = "telemetry.chart.summaryLabel"
            static let zeroStateHint = "telemetry.chart.zeroStateHint"
            static let activeTurnBadge = "telemetry.chart.activeTurnBadge"
            static let allTurnsButton = "telemetry.trace.allTurnsButton"
            static let clearFilterButton = "telemetry.filter.clearButton"
            static let dashPlaceholder = "telemetry.common.dashPlaceholder"

            static let tooltipTotalTokens = "telemetry.tooltip.totalTokens"
            static let tooltipUncached = "telemetry.tooltip.uncached"
            static let tooltipCacheRead = "telemetry.tooltip.cacheRead"
            static let tooltipCacheWrite = "telemetry.tooltip.cacheWrite"
            static let tooltipOutputReasoning = "telemetry.tooltip.outputReasoning"
            static let tooltipTTFT = "telemetry.tooltip.ttft"
            static let tooltipBreakdown = "telemetry.tooltip.breakdown"
            static let tooltipNotAvailable = "telemetry.tooltip.notAvailable"
            static let tooltipStepsOps = "telemetry.tooltip.stepsOps"
            static let tooltipSystemPrompt = "telemetry.tooltip.systemPrompt"

            static let ringsSectionTitle = "telemetry.rings.sectionTitle"
            static let ringsCacheLabel = "telemetry.rings.cacheLabel"
            static let ringsCooldownFormat = "telemetry.rings.cooldownFormat"
            static let ringsSourceHTTP = "telemetry.rings.source.http"
            static let ringsSourceThrottle = "telemetry.rings.source.throttle"
            static let ringsSourceContext = "telemetry.rings.source.context"
            static let ringsSourceShare = "telemetry.rings.source.share"
            static let ringsEmptyModels = "telemetry.rings.emptyModels"
            static let ringsPinTooltip = "telemetry.rings.pinTooltip"

            static let economicsTitle = "telemetry.analytics.economicsTitle"
            static let economicsCostLabel = "telemetry.analytics.economicsCostLabel"
            static let economicsSavingsLabel = "telemetry.analytics.economicsSavingsLabel"
            static let economicsBurnRateLabel = "telemetry.analytics.economicsBurnRateLabel"
            static let economicsSystemPromptLabel = "telemetry.analytics.economicsSystemPromptLabel"
            static let economicsToolsUtilLabel = "telemetry.analytics.economicsToolsUtilLabel"

            static let cacheTitle = "telemetry.analytics.cacheTitle"
            static let cacheHotColdFormat = "telemetry.analytics.cacheHotColdFormat"
            static let cacheNoBusts = "telemetry.analytics.cacheNoBusts"

            static let perfTitle = "telemetry.analytics.perfTitle"
            static let perfStepsOpsLabel = "telemetry.analytics.perfStepsOpsLabel"
            static let perfTTFTAvgP95Label = "telemetry.analytics.perfTTFTAvgP95Label"
            static let perfLLMvsToolsLabel = "telemetry.analytics.perfLLMvsToolsLabel"
            static let perfToolSuccessLabel = "telemetry.analytics.perfToolSuccessLabel"
            static let perfStepsPerTurnLabel = "telemetry.analytics.perfStepsPerTurnLabel"
            static let perfFailoverErrorsUndoLabel = "telemetry.analytics.perfFailoverErrorsUndoLabel"

            static let traceTitleFormat = "telemetry.trace.titleFormat"
            static let traceToolsFormat = "telemetry.trace.toolsFormat"
            static let traceFailoverBadge = "telemetry.trace.failoverBadge"
            static let traceInputChipFormat = "telemetry.trace.inputChipFormat"
            static let traceCacheHitChipFormat = "telemetry.trace.cacheHitChipFormat"
            static let traceOutputChipFormat = "telemetry.trace.outputChipFormat"
        }

        package static func observatoryTitle(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.observatoryTitle, default: "Telemetry Observatory", manager: manager)
        }

        package static func groupingByAgent(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.groupingByAgent, default: "Agents", manager: manager)
        }

        package static func groupingByModel(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.groupingByModel, default: "Models", manager: manager)
        }

        package static func summaryLabel(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.summaryLabel, default: "Summary", manager: manager)
        }

        package static func zeroStateHint(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(
                Keys.zeroStateHint,
                default: "Send a prompt to start live turn & token telemetry",
                manager: manager
            )
        }

        package static func activeTurnBadge(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.activeTurnBadge, default: "LIVE", manager: manager)
        }

        package static func allTurnsButton(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.allTurnsButton, default: "All Turns", manager: manager)
        }

        package static func clearFilterButton(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.clearFilterButton, default: "Clear Filter", manager: manager)
        }

        package static func dashPlaceholder(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.dashPlaceholder, default: "—", manager: manager)
        }

        package static func tooltipTotalTokens(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.tooltipTotalTokens, default: "Total", manager: manager)
        }

        package static func tooltipUncached(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.tooltipUncached, default: "Uncached", manager: manager)
        }

        package static func tooltipCacheRead(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.tooltipCacheRead, default: "Cache Read", manager: manager)
        }

        package static func tooltipCacheWrite(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.tooltipCacheWrite, default: "Cache Write", manager: manager)
        }

        package static func tooltipOutputReasoning(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.tooltipOutputReasoning, default: "Out / Reason", manager: manager)
        }

        package static func tooltipTTFT(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.tooltipTTFT, default: "TTFT", manager: manager)
        }

        package static func tooltipBreakdown(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.tooltipBreakdown, default: "Series Breakdown", manager: manager)
        }

        package static func tooltipNotAvailable(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.tooltipNotAvailable, default: "N/A", manager: manager)
        }

        package static func tooltipStepsOps(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.tooltipStepsOps, default: "Steps / Ops", manager: manager)
        }

        package static func tooltipSystemPrompt(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.tooltipSystemPrompt, default: "Sys. Prompt", manager: manager)
        }

        package static func ringsSectionTitle(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.ringsSectionTitle, default: "Models & Quota Rings", manager: manager)
        }

        package static func ringsCacheLabel(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.ringsCacheLabel, default: "Cache", manager: manager)
        }

        package static func ringsCooldown(seconds: Int, manager: LanguageManager = .shared) -> String {
            AppStrings.trFormat(Keys.ringsCooldownFormat, default: "Cooldown %llds", manager: manager, seconds)
        }

        package static func ringsSourceHTTP(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.ringsSourceHTTP, default: "Live HTTP Quota", manager: manager)
        }

        package static func ringsSourceThrottle(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.ringsSourceThrottle, default: "Local Throttle", manager: manager)
        }

        package static func ringsSourceContext(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.ringsSourceContext, default: "Context Window", manager: manager)
        }

        package static func ringsSourceShare(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.ringsSourceShare, default: "Session Share", manager: manager)
        }

        package static func ringsEmptyModels(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(
                Keys.ringsEmptyModels,
                default: "No models bound to [THK]/[DEC]/[EXC] slots",
                manager: manager
            )
        }

        package static func ringsPinTooltip(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.ringsPinTooltip, default: "Pin or unpin model", manager: manager)
        }

        package static func economicsTitle(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.economicsTitle, default: "Tokens & Harness", manager: manager)
        }

        package static func economicsCostLabel(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.economicsCostLabel, default: "Session Cost", manager: manager)
        }

        package static func economicsSavingsLabel(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.economicsSavingsLabel, default: "Cache Saved", manager: manager)
        }

        package static func economicsBurnRateLabel(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.economicsBurnRateLabel, default: "Burn / Turn", manager: manager)
        }

        package static func economicsSystemPromptLabel(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.economicsSystemPromptLabel, default: "System Prompt", manager: manager)
        }

        package static func economicsToolsUtilLabel(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.economicsToolsUtilLabel, default: "Harness Tools", manager: manager)
        }

        package static func cacheTitle(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.cacheTitle, default: "Caching & Prefix Health", manager: manager)
        }

        package static func cacheHotCold(hot: Int, cold: Int, manager: LanguageManager = .shared) -> String {
            AppStrings.trFormat(Keys.cacheHotColdFormat, default: "Hot %lld / Cold %lld", manager: manager, hot, cold)
        }

        package static func cacheNoBusts(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.cacheNoBusts, default: "No cache busts", manager: manager)
        }

        package static func perfTitle(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.perfTitle, default: "Execution & Reliability", manager: manager)
        }

        package static func perfStepsOpsLabel(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.perfStepsOpsLabel, default: "Steps / Ops", manager: manager)
        }

        package static func perfTTFTAvgP95Label(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.perfTTFTAvgP95Label, default: "TTFT Avg / P95", manager: manager)
        }

        package static func perfLLMvsToolsLabel(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.perfLLMvsToolsLabel, default: "LLM vs Tools", manager: manager)
        }

        package static func perfToolSuccessLabel(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.perfToolSuccessLabel, default: "Tool Success", manager: manager)
        }

        package static func perfStepsPerTurnLabel(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.perfStepsPerTurnLabel, default: "Steps / Turn", manager: manager)
        }

        package static func perfFailoverErrorsUndoLabel(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.perfFailoverErrorsUndoLabel, default: "Failover / Err / Undo", manager: manager)
        }

        package static func traceTitle(turnLabel: String, stepsCount: Int,
                                       manager: LanguageManager = .shared) -> String {
            AppStrings.trFormat(
                Keys.traceTitleFormat,
                default: "Turn %@ Steps (%lld)",
                manager: manager,
                turnLabel,
                stepsCount
            )
        }

        package static func traceTools(emitted: Int, declared: Int, manager: LanguageManager = .shared) -> String {
            AppStrings.trFormat(Keys.traceToolsFormat, default: "Tools %lld/%lld", manager: manager, emitted, declared)
        }

        package static func traceFailoverBadge(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.traceFailoverBadge, default: "FAILOVER", manager: manager)
        }

        package static func traceInputChip(value: String, manager: LanguageManager = .shared) -> String {
            AppStrings.trFormat(Keys.traceInputChipFormat, default: "In %@", manager: manager, value)
        }

        package static func traceCacheHitChip(percentage: Int, manager: LanguageManager = .shared) -> String {
            AppStrings.trFormat(Keys.traceCacheHitChipFormat, default: "Hit %lld%%", manager: manager, percentage)
        }

        package static func traceOutputChip(value: String, manager: LanguageManager = .shared) -> String {
            AppStrings.trFormat(Keys.traceOutputChipFormat, default: "Out %@", manager: manager, value)
        }
    }
}
