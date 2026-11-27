// ABOUTME: PresentationState/Projections/TelemetryObservatoryProjectionEngine+QuotaRings.swift
// ROLE: Расширение проектора телеметрии: расчёт узкого горлышка квот (RPM/TPM/RPD), 2–3 колец моделей и 3-барной разбивки.
// BOUNDARIES: Чистые nonisolated-функции без состояния, SwiftUI, Swift Charts, сетевых вызовов и I/O.
// CONTEXT: Формирует карточки Зоны 2 (TelemetryModelRingCardProjection) и детализацию TelemetryModelQuotaBreakdown.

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

    struct QuotaSignalCandidate {
        enum MetricPriority: Int {
            case rpm = 0
            case tpm = 1
            case rpd = 2

            var unit: String {
                switch self {
                case .rpm: FormatTokens.rpmUnit
                case .tpm: FormatTokens.tpmUnit
                case .rpd: FormatTokens.rpdUnit
                }
            }
        }

        private static let compactSlash = "/"

        let priority: MetricPriority
        let limit: Int
        let remaining: Int
        let used: Int
        let ratio: Double
        let source: LLMQuotaMeasurementSource
        let detailLabel: String

        var compactLabel: String {
            let remStr = MetricFormatters.formatCompactCount(remaining)
            let limStr = MetricFormatters.formatCompactCount(limit)
            return "\(remStr)\(Self.compactSlash)\(limStr) \(priority.unit)"
        }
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

    static func resolveOuterRingMetrics(
        signals: [QuotaSignalCandidate],
        metadata: LLMModelTelemetryMetadata?,
        steps: [AgentTelemetryStepRecord],
        modelTokens: Int,
        totalSessionTokens: Int
    ) -> OuterRingMetrics {
        // Приоритет 1: реальное узкое горлышко по квотам (Live HTTP + RPM/TPM/RPD из rateLimit и метаданных)
        if let bottleneck = resolveBottleneckQuotaCandidate(from: signals) {
            let percent = roundedPercent(for: bottleneck.ratio)
            return OuterRingMetrics(
                ratio: bottleneck.ratio,
                health: TelemetryRingHealthState.from(remainingRatio: bottleneck.ratio),
                source: bottleneck.source,
                primaryLabel: "\(percent)\(FormatTokens.percentSuffix)",
                detailLabel: bottleneck.detailLabel
            )
        }

        // Приоритет 2: явно заданный размер контекстного окна в метаданных модели (2 кольца без дубля)
        if let maxContext = metadata?.contextWindowTokens {
            let ratio = contextRemainingRatio(maxContext: maxContext, steps: steps)
            let remainingContext = max(0, maxContext - lastInputTokens(in: steps))
            let percent = roundedPercent(for: ratio)
            let remStr = MetricFormatters.formatCompactCount(remainingContext)
            let maxStr = MetricFormatters.formatCompactCount(maxContext)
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
            ? clampUnitRatio(Double(modelTokens) / Double(totalSessionTokens))
            : TelemetryObservatoryTokens.zeroRatio
        let percent = roundedPercent(for: ratio)
        let usedStr = MetricFormatters.formatCompactTokens(modelTokens)
        return OuterRingMetrics(
            ratio: ratio,
            health: .healthy,
            source: .sessionShareFallback,
            primaryLabel: "\(percent)\(FormatTokens.percentSuffix)",
            detailLabel: "\(usedStr) \(FormatTokens.tokensUnit)"
        )
    }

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

    private static func buildModelRingCard(_ context: ModelRingCardContext) -> TelemetryModelRingCardProjection {
        let metadata = context.metadataByModelKey[context.acc.modelKey]
        let usage = aggregateUsage(context.steps)
        let rateLimit = context.rateLimitsByModelKey[context.acc.modelKey]
        let signals = collectQuotaSignals(metadata: metadata, rateLimit: rateLimit)
        let outer = resolveOuterRingMetrics(
            signals: signals,
            metadata: metadata,
            steps: context.steps,
            modelTokens: usage.totalTokens,
            totalSessionTokens: context.totalSessionTokens
        )

        let (middleRatio, middleHealth) = resolveMiddleRingMetrics(
            outerSource: outer.source,
            metadata: metadata,
            steps: context.steps
        )

        let estimatedCost = estimateTotalCost(for: context.steps, metadataByModelKey: context.metadataByModelKey)
        let breakdown = buildQuotaBreakdown(
            signals: signals,
            metadata: metadata,
            steps: context.steps,
            rateLimit: rateLimit,
            cacheHitPercentage: usage.cacheHitPercentage,
            estimatedCostUSD: estimatedCost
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
            middleRingRatio: middleRatio,
            middleRingHealth: middleHealth,
            cacheHitRatio: usage.cacheHitRate,
            cacheHitPercentage: usage.cacheHitPercentage,
            totalTokensUsed: usage.totalTokens,
            estimatedCostUSD: estimatedCost,
            averageTTFTMilliseconds: averageTTFT(for: context.steps),
            cooldownRemainingSeconds: rateLimit?.cooldownRemainingSeconds(at: context.referenceDate),
            failoverCount: totalFailover,
            isActiveInSession: !context.steps.isEmpty,
            isPinned: context.isPinned,
            quotaBreakdown: breakdown
        )
    }

    // MARK: - Quota Signal Resolution & Breakdown

    static func collectQuotaSignals(
        metadata: LLMModelTelemetryMetadata?,
        rateLimit: LLMProviderRateLimitSnapshot?
    ) -> [QuotaSignalCandidate] {
        [
            makeRPMSignal(metadata: metadata, rateLimit: rateLimit),
            makeTPMSignal(metadata: metadata, rateLimit: rateLimit),
            makeRPDSignal(metadata: metadata, rateLimit: rateLimit)
        ].compactMap(\.self)
    }

    private static func makeRPMSignal(
        metadata: LLMModelTelemetryMetadata?,
        rateLimit: LLMProviderRateLimitSnapshot?
    ) -> QuotaSignalCandidate? {
        resolveMinuteQuotaSignal(
            priority: .rpm,
            metaLimit: metadata?.rateLimitRequestsPerMinute,
            rateLimit: rateLimit,
            snapshotBounds: { ($0.requestsLimit, $0.requestsRemaining) }
        )
    }

    private static func makeTPMSignal(
        metadata: LLMModelTelemetryMetadata?,
        rateLimit: LLMProviderRateLimitSnapshot?
    ) -> QuotaSignalCandidate? {
        resolveMinuteQuotaSignal(
            priority: .tpm,
            metaLimit: metadata?.rateLimitTokensPerMinute,
            rateLimit: rateLimit,
            snapshotBounds: { ($0.tokensLimit, $0.tokensRemaining) }
        )
    }

    private static func resolveMinuteQuotaSignal(
        priority: QuotaSignalCandidate.MetricPriority,
        metaLimit: Int?,
        rateLimit: LLMProviderRateLimitSnapshot?,
        snapshotBounds: (LLMProviderRateLimitSnapshot) -> (limit: Int?, remaining: Int?)
    ) -> QuotaSignalCandidate? {
        if let rateLimit {
            let bounds = snapshotBounds(rateLimit)
            if rateLimit.source == .providerHTTPHeaders,
               let limit = bounds.limit,
               let remaining = bounds.remaining {
                return makeCandidate(
                    priority: priority,
                    limit: limit,
                    remaining: remaining,
                    source: .providerHTTPHeaders
                )
            }
            if rateLimit.source == .localThrottleWindow,
               let snapshotLimit = bounds.limit,
               let snapshotRemaining = bounds.remaining {
                let resolvedLimit = metaLimit ?? snapshotLimit
                let used = max(0, snapshotLimit - snapshotRemaining)
                let remaining = max(0, resolvedLimit - used)
                return makeCandidate(
                    priority: priority,
                    limit: resolvedLimit,
                    remaining: remaining,
                    source: .localThrottleWindow
                )
            }
        }
        guard let metaLimit else { return nil }
        return makeCandidate(priority: priority, limit: metaLimit, remaining: metaLimit, source: .localThrottleWindow)
    }

    private static func makeRPDSignal(
        metadata: LLMModelTelemetryMetadata?,
        rateLimit: LLMProviderRateLimitSnapshot?
    ) -> QuotaSignalCandidate? {
        guard let metaLimit = metadata?.rateLimitRequestsPerDay else { return nil }
        if let rateLimit,
           let snapshotLimit = rateLimit.dailyRequestsLimit,
           let snapshotRemaining = rateLimit.dailyRequestsRemaining {
            let used = max(0, snapshotLimit - snapshotRemaining)
            let isExhaustedUnderCurrentLimit = rateLimit.isDailyQuotaExhausted && metaLimit <= snapshotLimit
            let remaining = isExhaustedUnderCurrentLimit ? 0 : max(0, metaLimit - used)
            return makeCandidate(priority: .rpd, limit: metaLimit, remaining: remaining, source: .localThrottleWindow)
        }
        return makeCandidate(priority: .rpd, limit: metaLimit, remaining: metaLimit, source: .localThrottleWindow)
    }

    private static func makeCandidate(
        priority: QuotaSignalCandidate.MetricPriority,
        limit: Int,
        remaining: Int,
        source: LLMQuotaMeasurementSource
    ) -> QuotaSignalCandidate {
        let safeLimit = max(1, limit)
        let clampedRemaining = min(safeLimit, max(0, remaining))
        let used = max(0, safeLimit - clampedRemaining)
        let ratio = clampUnitRatio(Double(clampedRemaining) / Double(safeLimit))
        let remText = MetricFormatters.formatCompactCount(clampedRemaining)
        let limText = MetricFormatters.formatCompactCount(safeLimit)
        return QuotaSignalCandidate(
            priority: priority,
            limit: safeLimit,
            remaining: clampedRemaining,
            used: used,
            ratio: ratio,
            source: source,
            detailLabel: "\(remText)\(FormatTokens.slashSeparator)\(limText) \(priority.unit)"
        )
    }

    static func resolveBottleneckQuotaCandidate(
        from signals: [QuotaSignalCandidate]
    ) -> QuotaSignalCandidate? {
        signals.min { lhs, rhs in
            if abs(lhs.ratio - rhs.ratio) > TelemetryObservatoryTokens.ratioTieEpsilon {
                return lhs.ratio < rhs.ratio
            }
            return lhs.priority.rawValue < rhs.priority.rawValue
        }
    }

    private static func resolveMiddleRingMetrics(
        outerSource: LLMQuotaMeasurementSource,
        metadata: LLMModelTelemetryMetadata?,
        steps: [AgentTelemetryStepRecord]
    ) -> (ratio: Double?, health: TelemetryRingHealthState?) {
        guard isQuotaSnapshotSource(outerSource),
              let maxContext = metadata?.contextWindowTokens else {
            return (nil, nil)
        }
        let ratio = contextRemainingRatio(maxContext: maxContext, steps: steps)
        return (ratio, TelemetryRingHealthState.from(remainingRatio: ratio))
    }

    private static func buildQuotaBreakdown(
        signals: [QuotaSignalCandidate],
        metadata: LLMModelTelemetryMetadata?,
        steps: [AgentTelemetryStepRecord],
        rateLimit: LLMProviderRateLimitSnapshot?,
        cacheHitPercentage: Int,
        estimatedCostUSD: Double?
    ) -> TelemetryModelQuotaBreakdown {
        let byPriority = Dictionary(uniqueKeysWithValues: signals.map { ($0.priority, $0) })
        let rpmBar = byPriority[.rpm].map { makeQuotaBar(used: $0.used, limit: $0.limit) }
        let tpmBar = byPriority[.tpm].map { makeQuotaBar(used: $0.used, limit: $0.limit) }
        let rpdBar = byPriority[.rpd].map { makeQuotaBar(used: $0.used, limit: $0.limit) }
        let contextBar = metadata?.contextWindowTokens.map { maxContext in
            makeQuotaBar(used: lastInputTokens(in: steps), limit: maxContext)
        }
        let canResetDaily = rpdBar.map { $0.used > 0 || rateLimit?.isDailyQuotaExhausted == true } ?? false

        return TelemetryModelQuotaBreakdown(
            rpm: rpmBar,
            tpm: tpmBar,
            rpd: rpdBar,
            contextWindow: contextBar,
            cacheHitPercentage: cacheHitPercentage,
            estimatedCostUSD: estimatedCostUSD,
            dailyResetAt: rpdBar != nil ? rateLimit?.dailyRequestsResetAt : nil,
            canResetDailyQuota: canResetDaily
        )
    }

    private static func makeQuotaBar(used: Int, limit: Int) -> TelemetryQuotaBarProjection {
        let safeLimit = max(1, limit)
        let safeUsed = max(0, used)
        let remaining = max(0, safeLimit - safeUsed)
        let remainingRatio = clampUnitRatio(Double(remaining) / Double(safeLimit))
        let usedText = MetricFormatters.formatCompactCount(safeUsed)
        let limitText = MetricFormatters.formatCompactCount(safeLimit)
        return TelemetryQuotaBarProjection(
            used: safeUsed,
            limit: safeLimit,
            remainingRatio: remainingRatio,
            health: TelemetryRingHealthState.fromUsage(used: safeUsed, limit: safeLimit),
            formattedUsedLimit: "\(usedText)\(FormatTokens.slashSeparator)\(limitText)"
        )
    }

    private static func isQuotaSnapshotSource(_ source: LLMQuotaMeasurementSource) -> Bool {
        source == .providerHTTPHeaders || source == .localThrottleWindow
    }

    static func lastInputTokens(in steps: [AgentTelemetryStepRecord]) -> Int {
        max(0, steps.last?.usage.inputTokens ?? 0)
    }

    static func contextRemainingRatio(maxContext: Int, steps: [AgentTelemetryStepRecord]) -> Double {
        let safeMax = max(1, maxContext)
        let remaining = max(0, safeMax - lastInputTokens(in: steps))
        return clampUnitRatio(Double(remaining) / Double(safeMax))
    }

    static func stepsByModelKey(
        in telemetryByAgent: [AgentActorTag: AgentSessionTelemetrySnapshot]
    ) -> [String: [AgentTelemetryStepRecord]] {
        var grouped: [String: [AgentTelemetryStepRecord]] = [:]
        for snapshot in telemetryByAgent.values {
            for turn in snapshot.turns {
                for step in turn.steps {
                    let key = LLMModelCapabilitiesTokens.makeModelKey(
                        provider: step.providerKind,
                        modelID: step.modelID
                    )
                    grouped[key, default: []].append(step)
                }
            }
        }
        for key in grouped.keys {
            grouped[key]?.sort(by: isChronologicallyBefore)
        }
        return grouped
    }

    static func chronologicalSteps(
        forModelKey modelKey: String,
        in telemetryByAgent: [AgentActorTag: AgentSessionTelemetrySnapshot]
    ) -> [AgentTelemetryStepRecord] {
        telemetryByAgent.values
            .flatMap(\.turns)
            .flatMap(\.steps)
            .filter {
                LLMModelCapabilitiesTokens.makeModelKey(provider: $0.providerKind, modelID: $0.modelID) == modelKey
            }
            .sorted(by: isChronologicallyBefore)
    }

    static func isChronologicallyBefore(_ lhs: AgentTelemetryStepRecord, _ rhs: AgentTelemetryStepRecord) -> Bool {
        if lhs.timestamp != rhs.timestamp {
            return lhs.timestamp < rhs.timestamp
        }
        if lhs.stepIndex != rhs.stepIndex {
            return lhs.stepIndex < rhs.stepIndex
        }
        return lhs.id.uuidString < rhs.id.uuidString
    }

    private static func roundedPercent(for ratio: Double) -> Int {
        Int((clampUnitRatio(ratio) * TelemetryObservatoryTokens.percentageScale).rounded())
    }

    private static func clampUnitRatio(_ ratio: Double) -> Double {
        min(TelemetryObservatoryTokens.fullRatio, max(TelemetryObservatoryTokens.zeroRatio, ratio))
    }
}
