// ABOUTME: Domain/ValueObjects/TelemetryObservatoryProjectionEngine.swift
// ROLE: Детерминированный чистый проектор 3-зонной обсерватории телеметрии из записей сессии и live-квот.
// BOUNDARIES: Чистая nonisolated-функция без состояния, SwiftUI, Swift Charts, сетевых вызовов и I/O.
// CONTEXT: Единый источник истины для расчётов графиков, колец моделей, стоимости, 5 контуров кэша и трассировки шагов.

package import Foundation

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

    /// Проецирует телеметрию всех агентов, привязки моделей и live rate-limits в неизменяемый снимок обсерватории.
    // swiftlint:disable:next function_parameter_count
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
        let legendItems = buildLegendItems(from: summary.segments)

        let ringLayout = ModelRingLayoutOptions(
            pinnedModelKeys: pinnedModelKeys,
            orderedModelKeys: orderedModelKeys,
            referenceDate: referenceDate
        )
        let modelRings = buildModelRings(
            allSteps: allSteps,
            boundModelsBySlot: boundModelsBySlot,
            metadataByModelKey: metadataByModelKey,
            rateLimitsByModelKey: rateLimitsByModelKey,
            layout: ringLayout
        )

        let scopedTurn = resolvedSelectedTurnID.flatMap { id in
            mergedTurns.first(where: { $0.turnID == id })
        }
        return assembleSnapshot(
            groupingMode: groupingMode,
            resolvedSelectedTurnID: resolvedSelectedTurnID,
            selectedModelKey: selectedModelKey,
            turnProjections: turnProjections,
            summary: summary,
            legendItems: legendItems,
            modelRings: modelRings,
            scopedTurn: scopedTurn,
            allSteps: allSteps,
            metadataByModelKey: metadataByModelKey,
            rateLimitsByModelKey: rateLimitsByModelKey,
            undoRollbacksCount: undoRollbacksCount
        )
    }

    // swiftlint:disable:next function_parameter_count
    private static func assembleSnapshot(
        groupingMode: TelemetryChartGroupingMode,
        resolvedSelectedTurnID: UUID?,
        selectedModelKey: String?,
        turnProjections: [TelemetryTurnBarProjection],
        summary: TelemetrySummaryBarProjection,
        legendItems: [TelemetryLegendItem],
        modelRings: [TelemetryModelRingCardProjection],
        scopedTurn: TurnAccumulator?,
        allSteps: [AgentTelemetryStepRecord],
        metadataByModelKey: [String: LLMModelTelemetryMetadata],
        rateLimitsByModelKey: [String: LLMProviderRateLimitSnapshot],
        undoRollbacksCount: Int
    ) -> TelemetryObservatorySnapshot {
        let analyticsSteps = filterAnalyticsSteps(
            scopedTurn: scopedTurn,
            allSteps: allSteps,
            selectedModelKey: selectedModelKey
        )
        let analyticsTurnsCount = scopedTurn != nil
            ? (analyticsSteps.isEmpty ? 0 : 1)
            : Set(analyticsSteps.map(\.turnIndex)).count

        return TelemetryObservatorySnapshot(
            groupingMode: groupingMode,
            selectedTurnID: resolvedSelectedTurnID,
            selectedModelKey: selectedModelKey,
            turns: turnProjections,
            summary: summary,
            legendItems: legendItems,
            modelRings: modelRings,
            economics: buildEconomics(
                steps: analyticsSteps,
                turnsCount: analyticsTurnsCount,
                metadataByModelKey: metadataByModelKey
            ),
            fiveContourCache: buildFiveContourCache(steps: analyticsSteps),
            performanceAndReliability: buildPerformanceAndReliability(
                steps: analyticsSteps,
                turnsCount: analyticsTurnsCount,
                rateLimitsByModelKey: rateLimitsByModelKey,
                undoRollbacksCount: undoRollbacksCount
            ),
            selectedTurnSteps: scopedTurn != nil
                ? buildStepTraceRows(for: analyticsSteps, metadataByModelKey: metadataByModelKey)
                : [],
            isEmptySession: allSteps.isEmpty
        )
    }

    private static func filterAnalyticsSteps(
        scopedTurn: TurnAccumulator?,
        allSteps: [AgentTelemetryStepRecord],
        selectedModelKey: String?
    ) -> [AgentTelemetryStepRecord] {
        let baseScopedSteps = scopedTurn?.steps ?? allSteps
        guard let selectedModelKey else { return baseScopedSteps }
        return baseScopedSteps.filter {
            LLMModelCapabilitiesTokens
                .makeModelKey(provider: $0.providerKind, modelID: $0.modelID) == selectedModelKey
        }
    }

    private static func buildLegendItems(from segments: [TelemetryBarSegment]) -> [TelemetryLegendItem] {
        segments.map { segment in
            TelemetryLegendItem(
                seriesKey: segment.seriesKey,
                seriesKind: segment.seriesKind,
                displayName: segment.displayName,
                totalTokens: segment.tokens
            )
        }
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

    struct ModelRingLayoutOptions {
        let pinnedModelKeys: [String]
        let orderedModelKeys: [String]
        let referenceDate: Date
    }

    struct ModelSlotAccumulator {
        let modelKey: String
        let modelID: String
        let modelDisplayName: String
        let providerKind: String
        var boundSlots: [AgentModelModuleKind]
    }

    static func collectModelsAndSteps(
        allSteps: [AgentTelemetryStepRecord],
        boundModelsBySlot: [AgentModelModuleKind: LLMModelDescriptor]
    ) -> ([String: ModelSlotAccumulator], [String: [AgentTelemetryStepRecord]]) {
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

        return (modelsByKey, stepsByModelKey)
    }
}
