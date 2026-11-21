// ABOUTME: Domain/ValueObjects/TelemetryObservatoryModels.swift
// ROLE: Иммутабельные модели проекций 3-зонной обсерватории телеметрии и типизированные пороги расчётов.
// BOUNDARIES: Чистые структуры Value Objects без SwiftUI, Swift Charts, сетевых транспортов и I/O.
// CONTEXT: Контракт данных между проектором Domain, PresentationState и 7 компонентами FeatureOrchestration/Telemetry.

package import Foundation

/// Типизированные пороги и константы расчёта метрик обсерватории телеметрии.
enum TelemetryObservatoryTokens: Sendable {
    static let turnLabelPrefix = "T"
    static let ringWarningThresholdRatio: Double = 0.30
    static let ringDangerThresholdRatio: Double = 0.10
    static let p95Quantile: Double = 0.95
    static let minimumGenerationDurationMilliseconds: Int = 1
    static let millisecondsPerSecond: Double = 1000.0
    static let percentageScale: Double = 100.0
    static let fullRatio: Double = 1.0
    static let zeroRatio: Double = 0.0
}

/// Режим сегментации столбцов графика ходов (Зона 1).
package enum TelemetryChartGroupingMode: String, CaseIterable, Identifiable, Sendable, Equatable, Hashable {
    case byAgent
    case byModel

    package var id: String {
        rawValue
    }
}

/// Тип серии графика для детерминированного выбора семантического цвета.
package enum TelemetrySeriesKind: Sendable, Equatable, Hashable {
    case agent(AgentActorTag)
    case model(modelKey: String, providerKind: String)
}

/// Состояние заполненности ресурса внешнего кольца модели.
package enum TelemetryRingHealthState: Sendable, Equatable, Hashable {
    case healthy
    case warning
    case critical

    package static func from(remainingRatio: Double) -> TelemetryRingHealthState {
        if remainingRatio <= TelemetryObservatoryTokens.ringDangerThresholdRatio {
            return .critical
        }
        if remainingRatio <= TelemetryObservatoryTokens.ringWarningThresholdRatio {
            return .warning
        }
        return .healthy
    }
}

/// Один цветной сегмент внутри столбика хода или столбика Summary.
package struct TelemetryBarSegment: Identifiable, Sendable, Equatable, Hashable {
    package let id: String
    package let seriesKey: String
    package let seriesKind: TelemetrySeriesKind
    package let displayName: String
    package let tokens: Int
    package let shareRatio: Double
    // periphery:ignore
    package let estimatedCostUSD: Double?

    package init(
        seriesKey: String,
        seriesKind: TelemetrySeriesKind,
        displayName: String,
        tokens: Int,
        shareRatio: Double,
        estimatedCostUSD: Double?
    ) {
        self.id = seriesKey
        self.seriesKey = seriesKey
        self.seriesKind = seriesKind
        self.displayName = displayName
        self.tokens = max(0, tokens)
        self.shareRatio = min(
            TelemetryObservatoryTokens.fullRatio,
            max(TelemetryObservatoryTokens.zeroRatio, shareRatio)
        )
        self.estimatedCostUSD = estimatedCostUSD
    }
}

/// Элемент интерактивной легенды верхнего графика.
package struct TelemetryLegendItem: Identifiable, Sendable, Equatable, Hashable {
    package let id: String
    package let seriesKey: String
    package let seriesKind: TelemetrySeriesKind
    package let displayName: String
    package let totalTokens: Int

    package init(
        seriesKey: String,
        seriesKind: TelemetrySeriesKind,
        displayName: String,
        totalTokens: Int
    ) {
        self.id = seriesKey
        self.seriesKey = seriesKey
        self.seriesKind = seriesKind
        self.displayName = displayName
        self.totalTokens = max(0, totalTokens)
    }
}

/// Проекция одного столбика пользовательского хода T1..TN.
package struct TelemetryTurnBarProjection: Identifiable, Sendable, Equatable, Hashable {
    package let id: UUID
    package let turnID: UUID
    // periphery:ignore
    package let turnIndex: Int
    package let label: String
    package let promptPreview: String
    package let isRunning: Bool
    package let totalTokens: Int
    package let usage: LLMTokenUsage
    package let estimatedCostUSD: Double?
    package let cacheHitPercentage: Int
    package let averageTTFTMilliseconds: Int
    package let tokensPerSecond: Double
    package let totalDurationMilliseconds: Int
    package let segments: [TelemetryBarSegment]
    package let stepsCount: Int
    package let toolCallsCount: Int
    // periphery:ignore
    package let failedStepsCount: Int
    package let averageSystemPromptTokens: Int
    package let isHighlightedByModelFilter: Bool

    package init(
        turnID: UUID,
        turnIndex: Int,
        label: String,
        promptPreview: String,
        isRunning: Bool,
        totalTokens: Int,
        usage: LLMTokenUsage,
        estimatedCostUSD: Double?,
        cacheHitPercentage: Int,
        averageTTFTMilliseconds: Int,
        tokensPerSecond: Double,
        totalDurationMilliseconds: Int,
        segments: [TelemetryBarSegment],
        stepsCount: Int,
        toolCallsCount: Int,
        failedStepsCount: Int,
        averageSystemPromptTokens: Int = 0,
        isHighlightedByModelFilter: Bool
    ) {
        self.id = turnID
        self.turnID = turnID
        self.turnIndex = turnIndex
        self.label = label
        self.promptPreview = promptPreview
        self.isRunning = isRunning
        self.totalTokens = max(0, totalTokens)
        self.usage = usage
        self.estimatedCostUSD = estimatedCostUSD
        self.cacheHitPercentage = max(0, min(100, cacheHitPercentage))
        self.averageTTFTMilliseconds = max(0, averageTTFTMilliseconds)
        self.tokensPerSecond = max(0, tokensPerSecond)
        self.totalDurationMilliseconds = max(0, totalDurationMilliseconds)
        self.segments = segments
        self.stepsCount = max(0, stepsCount)
        self.toolCallsCount = max(0, toolCallsCount)
        self.failedStepsCount = max(0, failedStepsCount)
        self.averageSystemPromptTokens = max(0, averageSystemPromptTokens)
        self.isHighlightedByModelFilter = isHighlightedByModelFilter
    }
}

/// Проекция закреплённого справа итогового столбика Summary.
package struct TelemetrySummaryBarProjection: Sendable, Equatable, Hashable {
    package let totalTokens: Int
    package let usage: LLMTokenUsage
    package let estimatedCostUSD: Double?
    package let cacheHitPercentage: Int
    package let averageTTFTMilliseconds: Int
    package let tokensPerSecond: Double
    package let totalDurationMilliseconds: Int
    package let segments: [TelemetryBarSegment]
    // periphery:ignore
    package let turnsCount: Int
    package let stepsCount: Int
    package let totalToolCallsCount: Int
    package let averageSystemPromptTokens: Int

    package init(
        totalTokens: Int,
        usage: LLMTokenUsage,
        estimatedCostUSD: Double?,
        cacheHitPercentage: Int,
        averageTTFTMilliseconds: Int,
        tokensPerSecond: Double,
        totalDurationMilliseconds: Int,
        segments: [TelemetryBarSegment],
        turnsCount: Int,
        stepsCount: Int,
        totalToolCallsCount: Int = 0,
        averageSystemPromptTokens: Int = 0
    ) {
        self.totalTokens = max(0, totalTokens)
        self.usage = usage
        self.estimatedCostUSD = estimatedCostUSD
        self.cacheHitPercentage = max(0, min(100, cacheHitPercentage))
        self.averageTTFTMilliseconds = max(0, averageTTFTMilliseconds)
        self.tokensPerSecond = max(0, tokensPerSecond)
        self.totalDurationMilliseconds = max(0, totalDurationMilliseconds)
        self.segments = segments
        self.turnsCount = max(0, turnsCount)
        self.stepsCount = max(0, stepsCount)
        self.totalToolCallsCount = max(0, totalToolCallsCount)
        self.averageSystemPromptTokens = max(0, averageSystemPromptTokens)
    }
}

/// Проекция карточки модели с концентрическими кольцами Apple Health (Зона 2).
package struct TelemetryModelRingCardProjection: Identifiable, Sendable, Equatable, Hashable {
    package let id: String
    package let modelKey: String
    // periphery:ignore
    package let modelID: String
    package let modelDisplayName: String
    // periphery:ignore
    package let providerKind: String
    package let boundSlots: [AgentModelModuleKind]
    package let outerRingRatio: Double
    package let outerRingHealth: TelemetryRingHealthState
    package let outerRingSource: LLMQuotaMeasurementSource
    package let outerRingPrimaryLabel: String
    package let outerRingDetailLabel: String
    package let cacheHitRatio: Double
    package let cacheHitPercentage: Int
    // periphery:ignore
    package let totalTokensUsed: Int
    // periphery:ignore
    package let estimatedCostUSD: Double?
    // periphery:ignore
    package let averageTTFTMilliseconds: Int
    package let cooldownRemainingSeconds: Int?
    // periphery:ignore
    package let failoverCount: Int
    package let isActiveInSession: Bool
    package let isPinned: Bool

    package init(
        modelKey: String,
        modelID: String,
        modelDisplayName: String,
        providerKind: String,
        boundSlots: [AgentModelModuleKind],
        outerRingRatio: Double,
        outerRingHealth: TelemetryRingHealthState,
        outerRingSource: LLMQuotaMeasurementSource,
        outerRingPrimaryLabel: String,
        outerRingDetailLabel: String,
        cacheHitRatio: Double,
        cacheHitPercentage: Int,
        totalTokensUsed: Int,
        estimatedCostUSD: Double?,
        averageTTFTMilliseconds: Int,
        cooldownRemainingSeconds: Int?,
        failoverCount: Int,
        isActiveInSession: Bool,
        isPinned: Bool = false
    ) {
        self.id = modelKey
        self.modelKey = modelKey
        self.modelID = modelID
        self.modelDisplayName = modelDisplayName
        self.providerKind = providerKind
        self.boundSlots = boundSlots
        self.outerRingRatio = min(
            TelemetryObservatoryTokens.fullRatio,
            max(TelemetryObservatoryTokens.zeroRatio, outerRingRatio)
        )
        self.outerRingHealth = outerRingHealth
        self.outerRingSource = outerRingSource
        self.outerRingPrimaryLabel = outerRingPrimaryLabel
        self.outerRingDetailLabel = outerRingDetailLabel
        self.cacheHitRatio = min(
            TelemetryObservatoryTokens.fullRatio,
            max(TelemetryObservatoryTokens.zeroRatio, cacheHitRatio)
        )
        self.cacheHitPercentage = max(0, min(100, cacheHitPercentage))
        self.totalTokensUsed = max(0, totalTokensUsed)
        self.estimatedCostUSD = estimatedCostUSD
        self.averageTTFTMilliseconds = max(0, averageTTFTMilliseconds)
        self.cooldownRemainingSeconds = cooldownRemainingSeconds
        self.failoverCount = max(0, failoverCount)
        self.isActiveInSession = isActiveInSession
        self.isPinned = isPinned
    }
}

/// Корневой неизменяемый снимок всей 3-зонной обсерватории телеметрии.
package struct TelemetryObservatorySnapshot: Sendable, Equatable, Hashable {
    package let groupingMode: TelemetryChartGroupingMode
    package let selectedTurnID: UUID?
    package let selectedModelKey: String?
    package let turns: [TelemetryTurnBarProjection]
    package let summary: TelemetrySummaryBarProjection
    package let legendItems: [TelemetryLegendItem]
    package let modelRings: [TelemetryModelRingCardProjection]
    package let economics: TelemetryEconomicsProjection
    package let fiveContourCache: TelemetryFiveContourCacheProjection
    package let performanceAndReliability: TelemetryPerformanceAndReliabilityProjection
    package let selectedTurnSteps: [TelemetryStepTraceRow]
    // periphery:ignore
    package let isEmptySession: Bool

    package init(
        groupingMode: TelemetryChartGroupingMode,
        selectedTurnID: UUID?,
        selectedModelKey: String?,
        turns: [TelemetryTurnBarProjection],
        summary: TelemetrySummaryBarProjection,
        legendItems: [TelemetryLegendItem],
        modelRings: [TelemetryModelRingCardProjection],
        economics: TelemetryEconomicsProjection,
        fiveContourCache: TelemetryFiveContourCacheProjection,
        performanceAndReliability: TelemetryPerformanceAndReliabilityProjection,
        selectedTurnSteps: [TelemetryStepTraceRow],
        isEmptySession: Bool
    ) {
        self.groupingMode = groupingMode
        self.selectedTurnID = selectedTurnID
        self.selectedModelKey = selectedModelKey
        self.turns = turns
        self.summary = summary
        self.legendItems = legendItems
        self.modelRings = modelRings
        self.economics = economics
        self.fiveContourCache = fiveContourCache
        self.performanceAndReliability = performanceAndReliability
        self.selectedTurnSteps = selectedTurnSteps
        self.isEmptySession = isEmptySession
    }
}
