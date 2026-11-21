// ABOUTME: Domain/ValueObjects/TelemetryObservatoryProjectionEngine.swift
// ROLE: Детерминированный чистый проектор 3-зонной обсерватории телеметрии из записей сессии и live-квот.
// BOUNDARIES: Чистая nonisolated-функция без состояния, SwiftUI, Swift Charts, сетевых вызовов и I/O.
// CONTEXT: Единый источник истины для расчётов графиков, колец моделей, стоимости, 5 контуров кэша и трассировки шагов.

package import Foundation
import CommonFoundation

/// Детерминированный движок агрегации телеметрии в снимок 3-зонной обсерватории.
package enum TelemetryObservatoryProjectionEngine: Sendable {
    enum FormatTokens {
        static let percentSuffix = "%"
        static let slashSeparator = " / "
        static let contextUnit = "ctx"
        static let rpmUnit = "RPM"
        static let tpmUnit = "TPM"
        static let tokensUnit = "tok"
    }

    private struct TurnAccumulator {
        let turnID: UUID
        let turnIndex: Int
        var promptPreview: String
        var isRunning: Bool
        var steps: [AgentTelemetryStepRecord]
    }

    private struct ModelSlotAccumulator {
        let modelKey: String
        let modelID: String
        let modelDisplayName: String
        let providerKind: String
        var boundSlots: [AgentModelModuleKind]
    }

    /// Проецирует телеметрию всех агентов, привязки моделей и live rate-limits в неизменяемый снимок обсерватории.
    package static func project(
        telemetryByAgent: [AgentActorTag: AgentSessionTelemetrySnapshot],
        boundModelsBySlot: [AgentModelModuleKind: LLMModelDescriptor],
        allModels: [LLMModelDescriptor] = [],
        rateLimitsByModelKey: [String: LLMProviderRateLimitSnapshot],
        groupingMode: TelemetryChartGroupingMode,
        selectedTurnID: UUID?,
        selectedModelKey: String?,
        pinnedModelKeys: [String] = [],
        orderedModelKeys: [String] = [],
        undoRollbacksCount: Int,
        referenceDate: Date = Date()
    ) -> TelemetryObservatorySnapshot {
        let metadataByModelKey = buildMetadataMap(
            boundModelsBySlot: boundModelsBySlot,
            allModels: allModels
        )
        let mergedTurns = mergeTurnsByIndex(telemetryByAgent: telemetryByAgent)
        let resolvedSelectedTurnID = resolveSelectedTurnID(selectedTurnID, in: mergedTurns)

        let turnProjections = mergedTurns.map { turn in
            buildTurnProjection(
                turn,
                groupingMode: groupingMode,
                selectedModelKey: selectedModelKey,
                metadataByModelKey: metadataByModelKey
            )
        }

        let allSteps = mergedTurns.flatMap(\.steps)
        let summary = buildSummaryProjection(
            turns: mergedTurns,
            allSteps: allSteps,
            groupingMode: groupingMode,
            metadataByModelKey: metadataByModelKey
        )
        let legendItems = summary.segments.map { segment in
            TelemetryLegendItem(
                seriesKey: segment.seriesKey,
                seriesKind: segment.seriesKind,
                displayName: segment.displayName,
                totalTokens: segment.tokens
            )
        }

        let modelRings = buildModelRings(
            allSteps: allSteps,
            boundModelsBySlot: boundModelsBySlot,
            metadataByModelKey: metadataByModelKey,
            rateLimitsByModelKey: rateLimitsByModelKey,
            pinnedModelKeys: pinnedModelKeys,
            orderedModelKeys: orderedModelKeys,
            referenceDate: referenceDate
        )

        let scopedTurn = resolvedSelectedTurnID.flatMap { id in
            mergedTurns.first(where: { $0.turnID == id })
        }
        let baseScopedSteps = scopedTurn?.steps ?? allSteps
        let analyticsSteps: [AgentTelemetryStepRecord] = if let selectedModelKey {
            baseScopedSteps.filter {
                LLMModelCapabilitiesTokens
                    .makeModelKey(provider: $0.providerKind, modelID: $0.modelID) == selectedModelKey
            }
        } else {
            baseScopedSteps
        }
        let analyticsTurnsCount = scopedTurn != nil
            ? (analyticsSteps.isEmpty ? 0 : 1)
            : Set(analyticsSteps.map(\.turnIndex)).count

        let economics = buildEconomics(
            steps: analyticsSteps,
            turnsCount: analyticsTurnsCount,
            metadataByModelKey: metadataByModelKey
        )
        let fiveContourCache = buildFiveContourCache(steps: analyticsSteps)
        let perfAndReliability = buildPerformanceAndReliability(
            steps: analyticsSteps,
            turnsCount: analyticsTurnsCount,
            rateLimitsByModelKey: rateLimitsByModelKey,
            undoRollbacksCount: undoRollbacksCount
        )
        let selectedTurnSteps = scopedTurn != nil
            ? buildStepTraceRows(for: analyticsSteps, metadataByModelKey: metadataByModelKey)
            : []

        return TelemetryObservatorySnapshot(
            groupingMode: groupingMode,
            selectedTurnID: resolvedSelectedTurnID,
            selectedModelKey: selectedModelKey,
            turns: turnProjections,
            summary: summary,
            legendItems: legendItems,
            modelRings: modelRings,
            economics: economics,
            fiveContourCache: fiveContourCache,
            performanceAndReliability: perfAndReliability,
            selectedTurnSteps: selectedTurnSteps,
            isEmptySession: allSteps.isEmpty
        )
    }

    // MARK: - Turn Merging & Series Segmentation

    private static func mergeTurnsByIndex(
        telemetryByAgent: [AgentActorTag: AgentSessionTelemetrySnapshot]
    ) -> [TurnAccumulator] {
        var byIndex: [Int: TurnAccumulator] = [:]

        // Сортируем ключи, чтобы [MA] всегда обрабатывался первым и задавал канонический turnID и promptPreview.
        let orderedActors = telemetryByAgent.keys.sorted { lhs, rhs in
            if lhs == .mainAgent {
                return true
            }
            if rhs == .mainAgent {
                return false
            }
            return lhs.code < rhs.code
        }

        for actor in orderedActors {
            guard let snapshot = telemetryByAgent[actor] else { continue }
            for turn in snapshot.turns {
                if var existing = byIndex[turn.turnIndex] {
                    if existing.promptPreview.isEmpty, !turn.promptPreview.isEmpty {
                        existing.promptPreview = turn.promptPreview
                    }
                    existing.isRunning = existing.isRunning || turn.isRunning
                    existing.steps.append(contentsOf: turn.steps)
                    byIndex[turn.turnIndex] = existing
                } else {
                    byIndex[turn.turnIndex] = TurnAccumulator(
                        turnID: turn.id,
                        turnIndex: turn.turnIndex,
                        promptPreview: turn.promptPreview,
                        isRunning: turn.isRunning,
                        steps: turn.steps
                    )
                }
            }
        }

        return byIndex.values
            .sorted { $0.turnIndex < $1.turnIndex }
            .map { acc in
                var copy = acc
                copy.steps.sort { lhs, rhs in
                    if lhs.timestamp != rhs.timestamp {
                        return lhs.timestamp < rhs.timestamp
                    }
                    if lhs.stepIndex != rhs.stepIndex {
                        return lhs.stepIndex < rhs.stepIndex
                    }
                    return lhs.id.uuidString < rhs.id.uuidString
                }
                return copy
            }
    }

    private static func buildMetadataMap(
        boundModelsBySlot: [AgentModelModuleKind: LLMModelDescriptor],
        allModels: [LLMModelDescriptor]
    ) -> [String: LLMModelTelemetryMetadata] {
        var result: [String: LLMModelTelemetryMetadata] = [:]
        for descriptor in allModels + Array(boundModelsBySlot.values) {
            if let metadata = descriptor.telemetryMetadata {
                let key = LLMModelCapabilitiesTokens.makeModelKey(
                    provider: descriptor.provider,
                    modelID: descriptor.modelIdentifier
                )
                result[key] = metadata
            }
        }
        return result
    }

    private static func resolveSelectedTurnID(_ candidate: UUID?, in turns: [TurnAccumulator]) -> UUID? {
        guard let candidate else { return nil }
        if let direct = turns.first(where: { $0.turnID == candidate }) {
            return direct.turnID
        }
        return turns.first(where: { $0.steps.contains(where: { $0.turnID == candidate }) })?.turnID
    }

    private static func buildTurnProjection(
        _ turn: TurnAccumulator,
        groupingMode: TelemetryChartGroupingMode,
        selectedModelKey: String?,
        metadataByModelKey: [String: LLMModelTelemetryMetadata]
    ) -> TelemetryTurnBarProjection {
        let usage = aggregateUsage(turn.steps)
        let totalTokens = usage.totalTokens
        let segments = buildSegments(
            for: turn.steps,
            totalTokens: totalTokens,
            groupingMode: groupingMode,
            metadataByModelKey: metadataByModelKey
        )
        let cost = estimateTotalCost(for: turn.steps, metadataByModelKey: metadataByModelKey)
        let avgTTFT = averageTTFT(for: turn.steps)
        let tokPerSec = computeTokensPerSecond(for: turn.steps)
        let durationMs = turn.steps.reduce(0) { $0 + $1.durationMilliseconds }
        let toolCalls = turn.steps.reduce(0) { $0 + $1.toolCallsEmittedCount }
        let failedSteps = turn.steps.filter { $0.finishStatus == .failed }.count
        let avgSysPrompt = averageSystemPromptTokens(for: turn.steps)

        let isHighlighted: Bool = if let selectedModelKey {
            turn.steps.contains {
                LLMModelCapabilitiesTokens
                    .makeModelKey(provider: $0.providerKind, modelID: $0.modelID) == selectedModelKey
            }
        } else {
            true
        }

        return TelemetryTurnBarProjection(
            turnID: turn.turnID,
            turnIndex: turn.turnIndex,
            label: "\(TelemetryObservatoryTokens.turnLabelPrefix)\(turn.turnIndex)",
            promptPreview: turn.promptPreview,
            isRunning: turn.isRunning,
            totalTokens: totalTokens,
            usage: usage,
            estimatedCostUSD: cost,
            cacheHitPercentage: usage.cacheHitPercentage,
            averageTTFTMilliseconds: avgTTFT,
            tokensPerSecond: tokPerSec,
            totalDurationMilliseconds: durationMs,
            segments: segments,
            stepsCount: turn.steps.count,
            toolCallsCount: toolCalls,
            failedStepsCount: failedSteps,
            averageSystemPromptTokens: avgSysPrompt,
            isHighlightedByModelFilter: isHighlighted
        )
    }

    private static func buildSummaryProjection(
        turns: [TurnAccumulator],
        allSteps: [AgentTelemetryStepRecord],
        groupingMode: TelemetryChartGroupingMode,
        metadataByModelKey: [String: LLMModelTelemetryMetadata]
    ) -> TelemetrySummaryBarProjection {
        let usage = aggregateUsage(allSteps)
        let totalTokens = usage.totalTokens
        let segments = buildSegments(
            for: allSteps,
            totalTokens: totalTokens,
            groupingMode: groupingMode,
            metadataByModelKey: metadataByModelKey
        )
        return TelemetrySummaryBarProjection(
            totalTokens: totalTokens,
            usage: usage,
            estimatedCostUSD: estimateTotalCost(for: allSteps, metadataByModelKey: metadataByModelKey),
            cacheHitPercentage: usage.cacheHitPercentage,
            averageTTFTMilliseconds: averageTTFT(for: allSteps),
            tokensPerSecond: computeTokensPerSecond(for: allSteps),
            totalDurationMilliseconds: allSteps.reduce(0) { $0 + $1.durationMilliseconds },
            segments: segments,
            turnsCount: turns.count,
            stepsCount: allSteps.count,
            totalToolCallsCount: allSteps.reduce(0) { $0 + $1.toolCallsEmittedCount },
            averageSystemPromptTokens: averageSystemPromptTokens(for: allSteps)
        )
    }

    private static func buildSegments(
        for steps: [AgentTelemetryStepRecord],
        totalTokens: Int,
        groupingMode: TelemetryChartGroupingMode,
        metadataByModelKey: [String: LLMModelTelemetryMetadata]
    ) -> [TelemetryBarSegment] {
        var grouped: [String: (kind: TelemetrySeriesKind, name: String, steps: [AgentTelemetryStepRecord])] = [:]

        for step in steps {
            let key: String
            let kind: TelemetrySeriesKind
            let name: String
            switch groupingMode {
            case .byAgent:
                key = step.agentActor.code
                kind = .agent(step.agentActor)
                name = step.agentActor.bracketedBadge
            case .byModel:
                key = LLMModelCapabilitiesTokens.makeModelKey(provider: step.providerKind, modelID: step.modelID)
                kind = .model(modelKey: key, providerKind: step.providerKind)
                name = step.modelDisplayName
            }

            if var entry = grouped[key] {
                entry.steps.append(step)
                grouped[key] = entry
            } else {
                grouped[key] = (kind, name, [step])
            }
        }

        return grouped.map { key, entry in
            let tokens = entry.steps.reduce(0) { $0 + $1.usage.totalTokens }
            let ratio = totalTokens > 0 ? Double(tokens) / Double(totalTokens) : 0
            return TelemetryBarSegment(
                seriesKey: key,
                seriesKind: entry.kind,
                displayName: entry.name,
                tokens: tokens,
                shareRatio: ratio,
                estimatedCostUSD: estimateTotalCost(for: entry.steps, metadataByModelKey: metadataByModelKey)
            )
        }
        .sorted { lhs, rhs in
            if lhs.tokens != rhs.tokens {
                return lhs.tokens > rhs.tokens
            }
            return lhs.seriesKey < rhs.seriesKey
        }
    }

    // MARK: - Zone 2: Model Rings

    private static func buildModelRings(
        allSteps: [AgentTelemetryStepRecord],
        boundModelsBySlot: [AgentModelModuleKind: LLMModelDescriptor],
        metadataByModelKey: [String: LLMModelTelemetryMetadata],
        rateLimitsByModelKey: [String: LLMProviderRateLimitSnapshot],
        pinnedModelKeys: [String],
        orderedModelKeys: [String],
        referenceDate: Date
    ) -> [TelemetryModelRingCardProjection] {
        var modelsByKey: [String: ModelSlotAccumulator] = [:]

        for slot in AgentModelModuleKind.allCases {
            guard let descriptor = boundModelsBySlot[slot] else { continue }
            let key = LLMModelCapabilitiesTokens.makeModelKey(
                provider: descriptor.provider,
                modelID: descriptor.modelIdentifier
            )
            if var existing = modelsByKey[key] {
                if !existing.boundSlots.contains(slot) {
                    existing.boundSlots.append(slot)
                }
                modelsByKey[key] = existing
            } else {
                modelsByKey[key] = ModelSlotAccumulator(
                    modelKey: key,
                    modelID: descriptor.modelIdentifier,
                    modelDisplayName: descriptor.title,
                    providerKind: descriptor.provider,
                    boundSlots: [slot]
                )
            }
        }

        var stepsByModelKey: [String: [AgentTelemetryStepRecord]] = [:]
        for step in allSteps {
            let key = LLMModelCapabilitiesTokens.makeModelKey(provider: step.providerKind, modelID: step.modelID)
            stepsByModelKey[key, default: []].append(step)
            if modelsByKey[key] == nil {
                modelsByKey[key] = ModelSlotAccumulator(
                    modelKey: key,
                    modelID: step.modelID,
                    modelDisplayName: step.modelDisplayName,
                    providerKind: step.providerKind,
                    boundSlots: []
                )
            }
        }

        let totalSessionTokens = allSteps.reduce(0) { $0 + $1.usage.totalTokens }
        let pinnedSet = Set(pinnedModelKeys)

        let defaultSorted = modelsByKey.values.map { acc -> TelemetryModelRingCardProjection in
            let steps = stepsByModelKey[acc.modelKey] ?? []
            let metadata = metadataByModelKey[acc.modelKey]
            let usage = aggregateUsage(steps)
            let rateLimit = rateLimitsByModelKey[acc.modelKey]
            let outer = resolveOuterRingMetrics(
                metadata: metadata,
                steps: steps,
                modelTokens: usage.totalTokens,
                totalSessionTokens: totalSessionTokens,
                rateLimit: rateLimit
            )
            let failoverFromSteps = steps.filter { $0.wasFailoverAttempt == true }.count
            let totalFailover = max(rateLimit?.failoverCount ?? 0, failoverFromSteps)

            return TelemetryModelRingCardProjection(
                modelKey: acc.modelKey,
                modelID: acc.modelID,
                modelDisplayName: acc.modelDisplayName,
                providerKind: acc.providerKind,
                boundSlots: acc.boundSlots,
                outerRingRatio: outer.ratio,
                outerRingHealth: outer.health,
                outerRingSource: outer.source,
                outerRingPrimaryLabel: outer.primaryLabel,
                outerRingDetailLabel: outer.detailLabel,
                cacheHitRatio: usage.cacheHitRate,
                cacheHitPercentage: usage.cacheHitPercentage,
                totalTokensUsed: usage.totalTokens,
                estimatedCostUSD: estimateTotalCost(for: steps, metadataByModelKey: metadataByModelKey),
                averageTTFTMilliseconds: averageTTFT(for: steps),
                cooldownRemainingSeconds: rateLimit?.cooldownRemainingSeconds(at: referenceDate),
                failoverCount: totalFailover,
                isActiveInSession: !steps.isEmpty,
                isPinned: pinnedSet.contains(acc.modelKey)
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
            orderedKeys: orderedModelKeys,
            pinnedKeys: pinnedModelKeys
        )
        let byKey = Dictionary(uniqueKeysWithValues: defaultSorted.map { ($0.modelKey, $0) })
        return resolvedOrder.compactMap { byKey[$0] }
    }
}
