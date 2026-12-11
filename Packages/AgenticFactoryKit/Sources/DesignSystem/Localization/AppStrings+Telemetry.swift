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
            static let ringsDetailsTooltip = "telemetry.rings.detailsTooltip"
            static let ringsSourceHTTP = "telemetry.rings.source.http"
            static let ringsSourceThrottle = "telemetry.rings.source.throttle"
            static let ringsSourceContext = "telemetry.rings.source.context"
            static let ringsSourceShare = "telemetry.rings.source.share"
            static let ringsEmptyModels = "telemetry.rings.emptyModels"
            static let ringsPinTooltip = "telemetry.rings.pinTooltip"
            static let ringsPopoverTitle = "telemetry.rings.popover.title"
            static let ringsPopoverQuotasSection = "telemetry.rings.popover.quotasSection"
            static let ringsPopoverRPMLabel = "telemetry.rings.popover.rpmLabel"
            static let ringsPopoverTPMLabel = "telemetry.rings.popover.tpmLabel"
            static let ringsPopoverRPDLabel = "telemetry.rings.popover.rpdLabel"
            static let ringsPopoverContextLabel = "telemetry.rings.popover.contextLabel"
            static let ringsPopoverCacheHitLabel = "telemetry.rings.popover.cacheHitLabel"
            static let ringsPopoverCostLabel = "telemetry.rings.popover.costLabel"
            static let ringsPopoverNoQuotas = "telemetry.rings.popover.noQuotasConfigured"
            static let ringsPopoverDailyResetFormat = "telemetry.rings.popover.dailyResetFormat"
            static let ringsPopoverResetDailyQuota = "telemetry.rings.popover.resetDailyQuotaButton"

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

            static let abGuardTitle = "telemetry.abGuard.title"
            static let abGuardRunButton = "telemetry.abGuard.runButton"
            static let abGuardRunningLabel = "telemetry.abGuard.runningLabel"
            static let abGuardSetBaselineButton = "telemetry.abGuard.setBaselineButton"
            static let abGuardBaselineSaved = "telemetry.abGuard.baselineSaved"
            static let abGuardVerdictImproved = "telemetry.abGuard.verdict.improved"
            static let abGuardVerdictNeutral = "telemetry.abGuard.verdict.neutral"
            static let abGuardVerdictRegression = "telemetry.abGuard.verdict.regression"
            static let abGuardVerdictNoBaseline = "telemetry.abGuard.verdict.noBaseline"
            static let abGuardPassDeltaLabel = "telemetry.abGuard.passDeltaLabel"
            static let abGuardTokenDeltaLabel = "telemetry.abGuard.tokenDeltaLabel"
            static let abGuardFixedRegressedFormat = "telemetry.abGuard.fixedRegressedFormat"
            static let abGuardSafetyRateFormat = "telemetry.abGuard.safetyRateFormat"
            static let abGuardEmptyHint = "telemetry.abGuard.emptyHint"

            static let ambientStatusScheduled = "telemetry.ambient.status.scheduled"
            static let ambientStatusRunning = "telemetry.ambient.status.running"
            static let ambientStatusPaused = "telemetry.ambient.status.paused"
            static let ambientStatusClean = "telemetry.ambient.status.clean"
            static let ambientStatusDrift = "telemetry.ambient.status.drift"
            static let ambientStatusFailed = "telemetry.ambient.status.failed"
        }

        package static func observatoryTitle(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.observatoryTitle, manager: manager)
        }

        package static func groupingByAgent(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.groupingByAgent, manager: manager)
        }

        package static func groupingByModel(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.groupingByModel, manager: manager)
        }

        package static func summaryLabel(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.summaryLabel, manager: manager)
        }

        package static func zeroStateHint(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(
                Keys.zeroStateHint,
                manager: manager
            )
        }

        package static func activeTurnBadge(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.activeTurnBadge, manager: manager)
        }

        package static func allTurnsButton(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.allTurnsButton, manager: manager)
        }

        package static func clearFilterButton(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.clearFilterButton, manager: manager)
        }

        package static func dashPlaceholder(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.dashPlaceholder, manager: manager)
        }

        package static func tooltipTotalTokens(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.tooltipTotalTokens, manager: manager)
        }

        package static func tooltipUncached(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.tooltipUncached, manager: manager)
        }

        package static func tooltipCacheRead(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.tooltipCacheRead, manager: manager)
        }

        package static func tooltipCacheWrite(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.tooltipCacheWrite, manager: manager)
        }

        package static func tooltipOutputReasoning(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.tooltipOutputReasoning, manager: manager)
        }

        package static func tooltipTTFT(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.tooltipTTFT, manager: manager)
        }

        package static func tooltipBreakdown(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.tooltipBreakdown, manager: manager)
        }

        package static func tooltipNotAvailable(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.tooltipNotAvailable, manager: manager)
        }

        package static func tooltipStepsOps(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.tooltipStepsOps, manager: manager)
        }

        package static func tooltipSystemPrompt(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.tooltipSystemPrompt, manager: manager)
        }

        package static func ringsSectionTitle(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.ringsSectionTitle, manager: manager)
        }

        package static func ringsCacheLabel(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.ringsCacheLabel, manager: manager)
        }

        package static func ringsCooldown(seconds: Int, manager: LanguageManager = .shared) -> String {
            AppStrings.trFormat(Keys.ringsCooldownFormat, manager: manager, seconds)
        }

        package static func ringsSourceHTTP(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.ringsSourceHTTP, manager: manager)
        }

        package static func ringsSourceThrottle(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.ringsSourceThrottle, manager: manager)
        }

        package static func ringsSourceContext(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.ringsSourceContext, manager: manager)
        }

        package static func ringsSourceShare(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.ringsSourceShare, manager: manager)
        }

        package static func ringsEmptyModels(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(
                Keys.ringsEmptyModels,
                manager: manager
            )
        }

        package static func ringsPinTooltip(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.ringsPinTooltip, manager: manager)
        }

        package static func ringsDetailsTooltip(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.ringsDetailsTooltip, manager: manager)
        }

        package static func ringsPopoverTitle(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.ringsPopoverTitle, manager: manager)
        }

        package static func ringsPopoverQuotasSection(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.ringsPopoverQuotasSection, manager: manager)
        }

        package static func ringsPopoverRPMLabel(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.ringsPopoverRPMLabel, manager: manager)
        }

        package static func ringsPopoverTPMLabel(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.ringsPopoverTPMLabel, manager: manager)
        }

        package static func ringsPopoverRPDLabel(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.ringsPopoverRPDLabel, manager: manager)
        }

        package static func ringsPopoverContextLabel(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.ringsPopoverContextLabel, manager: manager)
        }

        package static func ringsPopoverCacheHitLabel(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.ringsPopoverCacheHitLabel, manager: manager)
        }

        package static func ringsPopoverCostLabel(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.ringsPopoverCostLabel, manager: manager)
        }

        package static func ringsPopoverNoQuotas(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.ringsPopoverNoQuotas, manager: manager)
        }

        package static func ringsPopoverDailyReset(timeText: String, manager: LanguageManager = .shared) -> String {
            AppStrings.trFormat(Keys.ringsPopoverDailyResetFormat, manager: manager, timeText)
        }

        package static func ringsPopoverResetDailyQuota(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.ringsPopoverResetDailyQuota, manager: manager)
        }

        package static func economicsTitle(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.economicsTitle, manager: manager)
        }

        package static func economicsCostLabel(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.economicsCostLabel, manager: manager)
        }

        package static func economicsSavingsLabel(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.economicsSavingsLabel, manager: manager)
        }

        package static func economicsBurnRateLabel(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.economicsBurnRateLabel, manager: manager)
        }

        package static func economicsSystemPromptLabel(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.economicsSystemPromptLabel, manager: manager)
        }

        package static func economicsToolsUtilLabel(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.economicsToolsUtilLabel, manager: manager)
        }

        package static func cacheTitle(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.cacheTitle, manager: manager)
        }

        package static func cacheHotCold(hot: Int, cold: Int, manager: LanguageManager = .shared) -> String {
            AppStrings.trFormat(Keys.cacheHotColdFormat, manager: manager, hot, cold)
        }

        package static func cacheNoBusts(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.cacheNoBusts, manager: manager)
        }

        package static func perfTitle(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.perfTitle, manager: manager)
        }

        package static func perfStepsOpsLabel(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.perfStepsOpsLabel, manager: manager)
        }

        package static func perfTTFTAvgP95Label(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.perfTTFTAvgP95Label, manager: manager)
        }

        package static func perfLLMvsToolsLabel(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.perfLLMvsToolsLabel, manager: manager)
        }

        package static func perfToolSuccessLabel(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.perfToolSuccessLabel, manager: manager)
        }

        package static func perfStepsPerTurnLabel(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.perfStepsPerTurnLabel, manager: manager)
        }

        package static func perfFailoverErrorsUndoLabel(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.perfFailoverErrorsUndoLabel, manager: manager)
        }

        package static func traceTitle(turnLabel: String, stepsCount: Int,
                                       manager: LanguageManager = .shared) -> String {
            AppStrings.trFormat(
                Keys.traceTitleFormat,
                manager: manager,
                turnLabel,
                stepsCount
            )
        }

        package static func traceTools(emitted: Int, declared: Int, manager: LanguageManager = .shared) -> String {
            AppStrings.trFormat(Keys.traceToolsFormat, manager: manager, emitted, declared)
        }

        package static func traceFailoverBadge(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.traceFailoverBadge, manager: manager)
        }

        package static func traceInputChip(value: String, manager: LanguageManager = .shared) -> String {
            AppStrings.trFormat(Keys.traceInputChipFormat, manager: manager, value)
        }

        package static func traceCacheHitChip(percentage: Int, manager: LanguageManager = .shared) -> String {
            AppStrings.trFormat(Keys.traceCacheHitChipFormat, manager: manager, percentage)
        }

        package static func traceOutputChip(value: String, manager: LanguageManager = .shared) -> String {
            AppStrings.trFormat(Keys.traceOutputChipFormat, manager: manager, value)
        }

        package static func abGuardTitle(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.abGuardTitle, manager: manager)
        }

        package static func abGuardRunButton(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.abGuardRunButton, manager: manager)
        }

        package static func abGuardRunningLabel(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.abGuardRunningLabel, manager: manager)
        }

        package static func abGuardSetBaselineButton(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.abGuardSetBaselineButton, manager: manager)
        }

        package static func abGuardBaselineSaved(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.abGuardBaselineSaved, manager: manager)
        }

        package static func abGuardVerdictImproved(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.abGuardVerdictImproved, manager: manager)
        }

        package static func abGuardVerdictNeutral(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.abGuardVerdictNeutral, manager: manager)
        }

        package static func abGuardVerdictRegression(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.abGuardVerdictRegression, manager: manager)
        }

        package static func abGuardVerdictNoBaseline(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.abGuardVerdictNoBaseline, manager: manager)
        }

        package static func abGuardPassDeltaLabel(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.abGuardPassDeltaLabel, manager: manager)
        }

        package static func abGuardTokenDeltaLabel(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.abGuardTokenDeltaLabel, manager: manager)
        }

        package static func abGuardFixedRegressed(
            fixed: Int,
            regressed: Int,
            manager: LanguageManager = .shared
        ) -> String {
            AppStrings.trFormat(Keys.abGuardFixedRegressedFormat, manager: manager, fixed, regressed)
        }

        package static func abGuardSafetyRate(
            percentage: Int,
            casesCount: Int,
            manager: LanguageManager = .shared
        ) -> String {
            AppStrings.trFormat(Keys.abGuardSafetyRateFormat, manager: manager, percentage, casesCount)
        }

        package static func abGuardEmptyHint(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.abGuardEmptyHint, manager: manager)
        }

        package static func ambientStatusScheduled(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.ambientStatusScheduled, manager: manager)
        }

        package static func ambientStatusRunning(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.ambientStatusRunning, manager: manager)
        }

        package static func ambientStatusPaused(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.ambientStatusPaused, manager: manager)
        }

        package static func ambientStatusClean(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.ambientStatusClean, manager: manager)
        }

        package static func ambientStatusDrift(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.ambientStatusDrift, manager: manager)
        }

        package static func ambientStatusFailed(manager: LanguageManager = .shared) -> String {
            AppStrings.tr(Keys.ambientStatusFailed, manager: manager)
        }
    }
}
