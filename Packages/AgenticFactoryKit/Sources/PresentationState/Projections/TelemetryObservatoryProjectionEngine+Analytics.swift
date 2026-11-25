// ABOUTME: PresentationState/Projections/TelemetryObservatoryProjectionEngine+Analytics.swift
// ROLE: Расширение проектора телеметрии: агрегация токенов/харнесса, 5 контуров кэша, надёжности и трассировки шагов.
// BOUNDARIES: Чистые nonisolated-функции без состояния, SwiftUI, Swift Charts, сетевых вызовов, хардкода тарифов и I/O.
// CONTEXT: Вынесено из TelemetryObservatoryProjectionEngine.swift для соблюдения потолка размера файлов в Domain.

package import Domain
import CommonFoundation
import Foundation

extension TelemetryObservatoryProjectionEngine {
    struct OuterRingMetrics {
        let ratio: Double
        let health: TelemetryRingHealthState
        let source: LLMQuotaMeasurementSource
        let primaryLabel: String
        let detailLabel: String
    }

    static func resolveOuterRingMetrics(
        metadata: LLMModelTelemetryMetadata?,
        steps: [AgentTelemetryStepRecord],
        modelTokens: Int,
        totalSessionTokens: Int,
        rateLimit: LLMProviderRateLimitSnapshot?
    ) -> OuterRingMetrics {
        // Приоритет 1: живые HTTP-заголовки или локальное окно троттлера
        if let rateLimitMetrics = resolveRateLimitOuterRingMetrics(rateLimit: rateLimit) {
            return rateLimitMetrics
        }

        // Приоритет 2: явно заданный размер контекстного окна в метаданных модели
        if let maxContext = metadata?.contextWindowTokens {
            let usedContext = steps.last?.usage.inputTokens ?? 0
            let remainingContext = max(0, maxContext - usedContext)
            let ratio = min(1.0, max(0.0, Double(remainingContext) / Double(maxContext)))
            let percent = Int((ratio * TelemetryObservatoryTokens.percentageScale).rounded())
            let remStr = MetricFormatters.formatCompactTokens(remainingContext)
            let maxStr = MetricFormatters.formatCompactTokens(maxContext)
            return OuterRingMetrics(
                ratio: ratio,
                health: TelemetryRingHealthState.from(remainingRatio: ratio),
                source: .contextWindowMetadata,
                primaryLabel: "\(percent)\(FormatTokens.percentSuffix)",
                detailLabel: "\(remStr)\(FormatTokens.slashSeparator)\(maxStr) \(FormatTokens.contextUnit)"
            )
        }

        // Приоритет 3: честная доля модели в токенах текущей сессии (0 фейковых лимитов)
        let ratio = totalSessionTokens > 0
            ? min(1.0, max(0.0, Double(modelTokens) / Double(totalSessionTokens)))
            : 0.0
        let percent = Int((ratio * TelemetryObservatoryTokens.percentageScale).rounded())
        let usedStr = MetricFormatters.formatCompactTokens(modelTokens)
        return OuterRingMetrics(
            ratio: ratio,
            health: .healthy,
            source: .sessionShareFallback,
            primaryLabel: "\(percent)\(FormatTokens.percentSuffix)",
            detailLabel: "\(usedStr) \(FormatTokens.tokensUnit)"
        )
    }

    private static func resolveRateLimitOuterRingMetrics(
        rateLimit: LLMProviderRateLimitSnapshot?
    ) -> OuterRingMetrics? {
        guard let rateLimit,
              rateLimit.source == .providerHTTPHeaders || rateLimit.source == .localThrottleWindow else {
            return nil
        }

        if let limit = rateLimit.requestsLimit,
           let remaining = rateLimit.requestsRemaining {
            let ratio = min(1.0, max(0.0, Double(remaining) / Double(limit)))
            let percent = Int((ratio * TelemetryObservatoryTokens.percentageScale).rounded())
            return OuterRingMetrics(
                ratio: ratio,
                health: TelemetryRingHealthState.from(remainingRatio: ratio),
                source: rateLimit.source,
                primaryLabel: "\(percent)\(FormatTokens.percentSuffix)",
                detailLabel: "\(remaining)\(FormatTokens.slashSeparator)\(limit) \(FormatTokens.rpmUnit)"
            )
        }

        if let limit = rateLimit.tokensLimit,
           let remaining = rateLimit.tokensRemaining {
            let ratio = min(1.0, max(0.0, Double(remaining) / Double(limit)))
            let percent = Int((ratio * TelemetryObservatoryTokens.percentageScale).rounded())
            let remStr = MetricFormatters.formatCompactTokens(remaining)
            let limStr = MetricFormatters.formatCompactTokens(limit)
            return OuterRingMetrics(
                ratio: ratio,
                health: TelemetryRingHealthState.from(remainingRatio: ratio),
                source: rateLimit.source,
                primaryLabel: "\(percent)\(FormatTokens.percentSuffix)",
                detailLabel: "\(remStr)\(FormatTokens.slashSeparator)\(limStr) \(FormatTokens.tpmUnit)"
            )
        }

        return nil
    }

    static func buildEconomics(
        steps: [AgentTelemetryStepRecord],
        turnsCount: Int,
        metadataByModelKey: [String: LLMModelTelemetryMetadata]
    ) -> TelemetryEconomicsProjection {
        let totalUsage = aggregateUsage(steps)
        let totalTokens = totalUsage.totalTokens
        let locallySaved = steps.reduce(0) { $0 + $1.cacheAnalytics.totalLocallySavedTokens }
        let avgPerTurn = turnsCount > 0 ? totalTokens / turnsCount : 0
        let avgSysPrompt = averageSystemPromptTokens(for: steps)
        let avgInputTokens = steps.isEmpty ? 0 : totalUsage.inputTokens / steps.count
        let sysPromptSharePct: Int = avgInputTokens > 0
            ?
            Int((min(1.0, Double(avgSysPrompt) / Double(avgInputTokens)) * TelemetryObservatoryTokens
                    .percentageScale).rounded())
            : 0
        let totalDeclared = steps.reduce(0) { $0 + $1.declaredToolCount }
        let totalEmitted = steps.reduce(0) { $0 + $1.toolCallsEmittedCount }

        let moduleBreakdown: [TelemetryModuleShare] = AgentModelModuleKind.allCases.map { kind in
            let moduleSteps = steps.filter { $0.moduleKind == kind }
            let tokens = moduleSteps.reduce(0) { $0 + $1.usage.totalTokens }
            let ratio = totalTokens > 0 ? Double(tokens) / Double(totalTokens) : 0
            return TelemetryModuleShare(
                moduleKind: kind,
                tokens: tokens,
                shareRatio: ratio,
                estimatedCostUSD: estimateTotalCost(for: moduleSteps, metadataByModelKey: metadataByModelKey),
                stepsCount: moduleSteps.count
            )
        }

        var stepsByActor: [AgentActorTag: [AgentTelemetryStepRecord]] = [:]
        for step in steps {
            stepsByActor[step.agentActor, default: []].append(step)
        }
        let agentBreakdown = stepsByActor.map { actor, actorSteps in
            let tokens = actorSteps.reduce(0) { $0 + $1.usage.totalTokens }
            let ratio = totalTokens > 0 ? Double(tokens) / Double(totalTokens) : 0
            return TelemetryAgentShare(
                agentActor: actor,
                tokens: tokens,
                shareRatio: ratio,
                estimatedCostUSD: estimateTotalCost(for: actorSteps, metadataByModelKey: metadataByModelKey),
                stepsCount: actorSteps.count
            )
        }
        .sorted { $0.tokens > $1.tokens }

        return TelemetryEconomicsProjection(
            totalUsage: totalUsage,
            estimatedTotalCostUSD: estimateTotalCost(for: steps, metadataByModelKey: metadataByModelKey),
            estimatedCacheSavingsUSD: estimateCacheSavings(for: steps, metadataByModelKey: metadataByModelKey),
            totalLocallySavedTokens: locallySaved,
            averageTokensPerTurn: avgPerTurn,
            averageSystemPromptTokens: avgSysPrompt,
            systemPromptSharePercentage: sysPromptSharePct,
            totalDeclaredTools: totalDeclared,
            totalEmittedTools: totalEmitted,
            moduleBreakdown: moduleBreakdown,
            agentBreakdown: agentBreakdown
        )
    }

    static func buildFiveContourCache(steps: [AgentTelemetryStepRecord]) -> TelemetryFiveContourCacheProjection {
        let pinned = steps.filter(\.cacheAnalytics.isSystemPromptPinned).count
        let hot = steps.filter { $0.cacheAnalytics.windowState == .hot }.count
        let cold = steps.count - hot
        let branchSaved = steps.reduce(0) { $0 + $1.cacheAnalytics.branchIsolatedSavedTokens }
        let progressiveSaved = steps.reduce(0) { $0 + $1.cacheAnalytics.progressiveDisclosureSavedTokens }
        let readHits = steps.reduce(0) { $0 + $1.cacheAnalytics.readCacheHitsCount }
        let readSaved = steps.reduce(0) { $0 + $1.cacheAnalytics.readCacheSavedTokens }
        let compactedMsgs = steps.reduce(0) { $0 + $1.cacheAnalytics.compactedMessagesCount }
        let compactionSaved = steps.reduce(0) { $0 + $1.cacheAnalytics.compactionSavedTokens }
        let serverRead = steps.reduce(0) { $0 + $1.usage.cacheReadInputTokens }

        var bustCounts: [AgentCacheBustReason: Int] = [:]
        for step in steps where step.cacheAnalytics.cacheBustReason != .none {
            bustCounts[step.cacheAnalytics.cacheBustReason, default: 0] += 1
        }

        let totalSaved = serverRead + branchSaved + progressiveSaved + readSaved + compactionSaved
        return TelemetryFiveContourCacheProjection(
            totalStepsCount: steps.count,
            pinnedStepsCount: pinned,
            hotWindowStepsCount: hot,
            coldWindowStepsCount: cold,
            branchIsolatedSavedTokens: branchSaved,
            progressiveDisclosureSavedTokens: progressiveSaved,
            readCacheHitsCount: readHits,
            readCacheSavedTokens: readSaved,
            compactedMessagesCount: compactedMsgs,
            compactionSavedTokens: compactionSaved,
            serverCacheReadTokens: serverRead,
            totalSavedTokens: totalSaved,
            bustReasonCounts: bustCounts
        )
    }

    static func buildPerformanceAndReliability(
        steps: [AgentTelemetryStepRecord],
        turnsCount: Int,
        rateLimitsByModelKey: [String: LLMProviderRateLimitSnapshot],
        undoRollbacksCount: Int
    ) -> TelemetryPerformanceAndReliabilityProjection {
        let avgTTFT = averageTTFT(for: steps)
        let p95TTFT = percentileTTFT(for: steps, quantile: TelemetryObservatoryTokens.p95Quantile)
        let avgTPS = computeTokensPerSecond(for: steps)
        let llmDuration = steps.reduce(0) { $0 + $1.durationMilliseconds }

        let measuredToolDurations = steps.compactMap(\.toolExecutionDurationMilliseconds)
        let toolDuration: Int? = measuredToolDurations.isEmpty ? nil : measuredToolDurations.reduce(0, +)

        let avgSteps = turnsCount > 0 ? Double(steps.count) / Double(turnsCount) : 0
        let declared = steps.reduce(0) { $0 + $1.declaredToolCount }
        let emitted = steps.reduce(0) { $0 + $1.toolCallsEmittedCount }

        let measuredToolFailures = steps.compactMap(\.toolFailuresCount)
        let toolFailures: Int? = measuredToolFailures.isEmpty ? nil : measuredToolFailures.reduce(0, +)
        let toolSuccessRate: Int? = if let toolFailures, emitted > 0 {
            Int((Double(max(0, emitted - toolFailures)) / Double(emitted) * TelemetryObservatoryTokens.percentageScale)
                .rounded())
        } else {
            nil
        }

        let stepFailovers = steps.filter { $0.wasFailoverAttempt == true }.count
        let rateLimitFailovers = rateLimitsByModelKey.values.reduce(0) { $0 + $1.failoverCount }
        let failedSteps = steps.filter { $0.finishStatus == .failed }.count
        let cancelledSteps = steps.filter { $0.finishStatus == .cancelled }.count

        return TelemetryPerformanceAndReliabilityProjection(
            stepsCount: steps.count,
            averageTTFTMilliseconds: avgTTFT,
            p95TTFTMilliseconds: p95TTFT,
            averageTokensPerSecond: avgTPS,
            llmDurationMilliseconds: llmDuration,
            toolDurationMilliseconds: toolDuration,
            averageStepsPerTurn: avgSteps,
            totalDeclaredTools: declared,
            totalEmittedTools: emitted,
            toolFailuresCount: toolFailures,
            toolSuccessRatePercentage: toolSuccessRate,
            failoverCount: max(stepFailovers, rateLimitFailovers),
            failedStepsCount: failedSteps,
            cancelledStepsCount: cancelledSteps,
            undoRollbacksCount: undoRollbacksCount
        )
    }

    static func buildStepTraceRows(
        for steps: [AgentTelemetryStepRecord],
        metadataByModelKey: [String: LLMModelTelemetryMetadata]
    ) -> [TelemetryStepTraceRow] {
        steps.map { step in
            TelemetryStepTraceRow(
                id: step.id,
                stepIndex: step.stepIndex,
                agentActor: step.agentActor,
                moduleKind: step.moduleKind,
                engineeringMode: step.engineeringMode,
                modelDisplayName: step.modelDisplayName,
                providerKind: step.providerKind,
                usage: step.usage,
                ttftMilliseconds: step.ttftMilliseconds,
                durationMilliseconds: step.durationMilliseconds,
                tokensPerSecond: computeTokensPerSecond(for: [step]),
                declaredToolCount: step.declaredToolCount,
                toolCallsEmittedCount: step.toolCallsEmittedCount,
                toolFailuresCount: step.toolFailuresCount ?? 0,
                toolExecutionDurationMilliseconds: step.toolExecutionDurationMilliseconds ?? 0,
                finishStatus: step.finishStatus,
                cacheBustReason: step.cacheAnalytics.cacheBustReason,
                wasFailoverAttempt: step.wasFailoverAttempt ?? false,
                estimatedCostUSD: estimateTotalCost(for: [step], metadataByModelKey: metadataByModelKey)
            )
        }
    }

    static func aggregateUsage(_ steps: [AgentTelemetryStepRecord]) -> LLMTokenUsage {
        steps.reduce(.zero) { $0 + $1.usage }
    }

    static func averageSystemPromptTokens(for steps: [AgentTelemetryStepRecord]) -> Int {
        guard !steps.isEmpty else { return 0 }
        return steps.reduce(0) { $0 + $1.systemPromptTokens } / steps.count
    }

    static func estimateTotalCost(
        for steps: [AgentTelemetryStepRecord],
        metadataByModelKey: [String: LLMModelTelemetryMetadata]
    ) -> Double? {
        guard !steps.isEmpty else { return nil }
        var total = 0.0
        var hasKnownPricing = false
        for step in steps {
            let key = LLMModelCapabilitiesTokens.makeModelKey(provider: step.providerKind, modelID: step.modelID)
            if let pricing = metadataByModelKey[key]?.pricingPerMillionTokens {
                total += pricing.estimateCostUSD(for: step.usage)
                hasKnownPricing = true
            }
        }
        return hasKnownPricing ? total : nil
    }

    static func estimateCacheSavings(
        for steps: [AgentTelemetryStepRecord],
        metadataByModelKey: [String: LLMModelTelemetryMetadata]
    ) -> Double? {
        guard !steps.isEmpty else { return nil }
        var total = 0.0
        var hasKnownPricing = false
        for step in steps {
            let key = LLMModelCapabilitiesTokens.makeModelKey(provider: step.providerKind, modelID: step.modelID)
            if let pricing = metadataByModelKey[key]?.pricingPerMillionTokens {
                total += pricing.estimateCacheSavingsUSD(for: step.usage)
                hasKnownPricing = true
            }
        }
        return hasKnownPricing ? total : nil
    }

    static func averageTTFT(for steps: [AgentTelemetryStepRecord]) -> Int {
        guard !steps.isEmpty else { return 0 }
        return steps.reduce(0) { $0 + $1.ttftMilliseconds } / steps.count
    }

    static func percentileTTFT(for steps: [AgentTelemetryStepRecord], quantile: Double) -> Int {
        guard !steps.isEmpty else { return 0 }
        let sorted = steps.map(\.ttftMilliseconds).sorted()
        let index = min(sorted.count - 1, max(0, Int(ceil(Double(sorted.count) * quantile)) - 1))
        return sorted[index]
    }

    static func computeTokensPerSecond(for steps: [AgentTelemetryStepRecord]) -> Double {
        let totalOutput = steps.reduce(0) { $0 + $1.usage.outputTokens }
        guard totalOutput > 0 else { return 0 }
        let generationMs = steps.reduce(0) { partial, step in
            let netMs = max(
                TelemetryObservatoryTokens.minimumGenerationDurationMilliseconds,
                step.durationMilliseconds - step.ttftMilliseconds
            )
            return partial + netMs
        }
        let seconds = Double(max(TelemetryObservatoryTokens.minimumGenerationDurationMilliseconds, generationMs))
            / TelemetryObservatoryTokens.millisecondsPerSecond
        return Double(totalOutput) / seconds
    }

    // MARK: - Zone 2: Model Rings

    static func buildModelRings(
        allSteps: [AgentTelemetryStepRecord],
        boundModelsBySlot: [AgentModelModuleKind: LLMModelDescriptor],
        metadataByModelKey: [String: LLMModelTelemetryMetadata],
        rateLimitsByModelKey: [String: LLMProviderRateLimitSnapshot],
        layout: ModelRingLayoutOptions
    ) -> [TelemetryModelRingCardProjection] {
        let (modelsByKey, stepsByModelKey) = collectModelsAndSteps(
            allSteps: allSteps,
            boundModelsBySlot: boundModelsBySlot
        )

        let totalSessionTokens = allSteps.reduce(0) { $0 + $1.usage.totalTokens }
        let pinnedSet = Set(layout.pinnedModelKeys)

        let defaultSorted = modelsByKey.values.map { acc in
            buildModelRingCard(
                ModelRingCardContext(
                    acc: acc,
                    steps: stepsByModelKey[acc.modelKey] ?? [],
                    totalSessionTokens: totalSessionTokens,
                    metadataByModelKey: metadataByModelKey,
                    rateLimitsByModelKey: rateLimitsByModelKey,
                    isPinned: pinnedSet.contains(acc.modelKey),
                    referenceDate: layout.referenceDate
                )
            )
        }
        .sorted { lhs, rhs in
            if lhs.isActiveInSession != rhs.isActiveInSession {
                return lhs.isActiveInSession && !rhs.isActiveInSession
            }
            if lhs.boundSlots.isEmpty != rhs.boundSlots.isEmpty {
                return !lhs.boundSlots.isEmpty && rhs.boundSlots.isEmpty
            }
            return lhs.modelDisplayName.localizedCaseInsensitiveCompare(rhs.modelDisplayName) == .orderedAscending
        }

        let catalogKeys = defaultSorted.map(\.modelKey)
        let resolvedOrder = TelemetryModelOrderEngine.orderedKeys(
            catalogKeys: catalogKeys,
            orderedKeys: layout.orderedModelKeys,
            pinnedKeys: layout.pinnedModelKeys
        )
        let byKey = Dictionary(uniqueKeysWithValues: defaultSorted.map { ($0.modelKey, $0) })
        return resolvedOrder.compactMap { byKey[$0] }
    }

    private struct ModelRingCardContext {
        let acc: ModelSlotAccumulator
        let steps: [AgentTelemetryStepRecord]
        let totalSessionTokens: Int
        let metadataByModelKey: [String: LLMModelTelemetryMetadata]
        let rateLimitsByModelKey: [String: LLMProviderRateLimitSnapshot]
        let isPinned: Bool
        let referenceDate: Date
    }

    private static func buildModelRingCard(_ context: ModelRingCardContext) -> TelemetryModelRingCardProjection {
        let metadata = context.metadataByModelKey[context.acc.modelKey]
        let usage = aggregateUsage(context.steps)
        let rateLimit = context.rateLimitsByModelKey[context.acc.modelKey]
        let outer = resolveOuterRingMetrics(
            metadata: metadata,
            steps: context.steps,
            modelTokens: usage.totalTokens,
            totalSessionTokens: context.totalSessionTokens,
            rateLimit: rateLimit
        )
        let failoverFromSteps = context.steps.filter { $0.wasFailoverAttempt == true }.count
        let totalFailover = max(rateLimit?.failoverCount ?? 0, failoverFromSteps)

        return TelemetryModelRingCardProjection(
            modelKey: context.acc.modelKey,
            modelID: context.acc.modelID,
            modelDisplayName: context.acc.modelDisplayName,
            providerKind: context.acc.providerKind,
            boundSlots: context.acc.boundSlots,
            outerRingRatio: outer.ratio,
            outerRingHealth: outer.health,
            outerRingSource: outer.source,
            outerRingPrimaryLabel: outer.primaryLabel,
            outerRingDetailLabel: outer.detailLabel,
            cacheHitRatio: usage.cacheHitRate,
            cacheHitPercentage: usage.cacheHitPercentage,
            totalTokensUsed: usage.totalTokens,
            estimatedCostUSD: estimateTotalCost(for: context.steps, metadataByModelKey: context.metadataByModelKey),
            averageTTFTMilliseconds: averageTTFT(for: context.steps),
            cooldownRemainingSeconds: rateLimit?.cooldownRemainingSeconds(at: context.referenceDate),
            failoverCount: totalFailover,
            isActiveInSession: !context.steps.isEmpty,
            isPinned: context.isPinned
        )
    }
}
