// ABOUTME: Domain/ValueObjects/TelemetryObservatoryAnalyticsModels.swift
// ROLE: Модели проекций нижней зоны обсерватории (экономика, 5 контуров кэша, производительность и трассировка шагов).
// BOUNDARIES: Чистые Value Objects без SwiftUI, Swift Charts, сетевых транспортов и I/O.
// CONTEXT: Дополняет TelemetryObservatoryModels.swift для соблюдения модульного потолка размера файлов в Domain.

package import Foundation

/// Вклад когнитивного модуля [THK] / [DEC] / [EXC] в расход токенов и стоимость.
package struct TelemetryModuleShare: Identifiable, Sendable, Equatable, Hashable {
    package let id: AgentModelModuleKind
    package let moduleKind: AgentModelModuleKind
    package let tokens: Int
    // periphery:ignore
    package let shareRatio: Double
    package let estimatedCostUSD: Double?
    // periphery:ignore
    package let stepsCount: Int

    package init(
        moduleKind: AgentModelModuleKind,
        tokens: Int,
        shareRatio: Double,
        estimatedCostUSD: Double?,
        stepsCount: Int
    ) {
        self.id = moduleKind
        self.moduleKind = moduleKind
        self.tokens = max(0, tokens)
        self.shareRatio = min(
            TelemetryObservatoryTokens.fullRatio,
            max(TelemetryObservatoryTokens.zeroRatio, shareRatio)
        )
        self.estimatedCostUSD = estimatedCostUSD
        self.stepsCount = max(0, stepsCount)
    }
}

/// Вклад агента [MA] / [SA-*] в расход токенов и стоимость.
package struct TelemetryAgentShare: Identifiable, Sendable, Equatable, Hashable {
    package let id: String
    // periphery:ignore
    package let agentActor: AgentActorTag
    package let tokens: Int
    // periphery:ignore
    package let shareRatio: Double
    // periphery:ignore
    package let estimatedCostUSD: Double?
    // periphery:ignore
    package let stepsCount: Int

    package init(
        agentActor: AgentActorTag,
        tokens: Int,
        shareRatio: Double,
        estimatedCostUSD: Double?,
        stepsCount: Int
    ) {
        self.id = agentActor.id
        self.agentActor = agentActor
        self.tokens = max(0, tokens)
        self.shareRatio = min(
            TelemetryObservatoryTokens.fullRatio,
            max(TelemetryObservatoryTokens.zeroRatio, shareRatio)
        )
        self.estimatedCostUSD = estimatedCostUSD
        self.stepsCount = max(0, stepsCount)
    }
}

/// Агрегат токенов, системного промпта и утилизации харнесса (Зона 3, блок 1).
package struct TelemetryEconomicsProjection: Sendable, Equatable, Hashable {
    package let totalUsage: LLMTokenUsage
    package let estimatedTotalCostUSD: Double?
    package let estimatedCacheSavingsUSD: Double?
    // periphery:ignore
    package let totalLocallySavedTokens: Int
    package let averageTokensPerTurn: Int
    package let averageSystemPromptTokens: Int
    package let systemPromptSharePercentage: Int
    package let totalDeclaredTools: Int
    package let totalEmittedTools: Int
    package let moduleBreakdown: [TelemetryModuleShare]
    // periphery:ignore
    package let agentBreakdown: [TelemetryAgentShare]

    package init(
        totalUsage: LLMTokenUsage,
        estimatedTotalCostUSD: Double?,
        estimatedCacheSavingsUSD: Double?,
        totalLocallySavedTokens: Int,
        averageTokensPerTurn: Int,
        averageSystemPromptTokens: Int = 0,
        systemPromptSharePercentage: Int = 0,
        totalDeclaredTools: Int = 0,
        totalEmittedTools: Int = 0,
        moduleBreakdown: [TelemetryModuleShare],
        agentBreakdown: [TelemetryAgentShare]
    ) {
        self.totalUsage = totalUsage
        self.estimatedTotalCostUSD = estimatedTotalCostUSD
        self.estimatedCacheSavingsUSD = estimatedCacheSavingsUSD
        self.totalLocallySavedTokens = max(0, totalLocallySavedTokens)
        self.averageTokensPerTurn = max(0, averageTokensPerTurn)
        self.averageSystemPromptTokens = max(0, averageSystemPromptTokens)
        self.systemPromptSharePercentage = max(0, min(100, systemPromptSharePercentage))
        self.totalDeclaredTools = max(0, totalDeclaredTools)
        self.totalEmittedTools = max(0, totalEmittedTools)
        self.moduleBreakdown = moduleBreakdown
        self.agentBreakdown = agentBreakdown
    }
}

/// Агрегат 5 контуров кэширования и диагностики Cache Bust (Зона 3, блок 2).
package struct TelemetryFiveContourCacheProjection: Sendable, Equatable, Hashable {
    package let totalStepsCount: Int
    package let pinnedStepsCount: Int
    package let hotWindowStepsCount: Int
    package let coldWindowStepsCount: Int
    package let branchIsolatedSavedTokens: Int
    package let progressiveDisclosureSavedTokens: Int
    package let readCacheHitsCount: Int
    package let readCacheSavedTokens: Int
    package let compactedMessagesCount: Int
    package let compactionSavedTokens: Int
    // periphery:ignore
    package let serverCacheReadTokens: Int
    package let totalSavedTokens: Int
    package let bustReasonCounts: [AgentCacheBustReason: Int]

    package init(
        totalStepsCount: Int,
        pinnedStepsCount: Int,
        hotWindowStepsCount: Int,
        coldWindowStepsCount: Int,
        branchIsolatedSavedTokens: Int,
        progressiveDisclosureSavedTokens: Int,
        readCacheHitsCount: Int,
        readCacheSavedTokens: Int,
        compactedMessagesCount: Int,
        compactionSavedTokens: Int,
        serverCacheReadTokens: Int,
        totalSavedTokens: Int,
        bustReasonCounts: [AgentCacheBustReason: Int]
    ) {
        self.totalStepsCount = max(0, totalStepsCount)
        self.pinnedStepsCount = max(0, pinnedStepsCount)
        self.hotWindowStepsCount = max(0, hotWindowStepsCount)
        self.coldWindowStepsCount = max(0, coldWindowStepsCount)
        self.branchIsolatedSavedTokens = max(0, branchIsolatedSavedTokens)
        self.progressiveDisclosureSavedTokens = max(0, progressiveDisclosureSavedTokens)
        self.readCacheHitsCount = max(0, readCacheHitsCount)
        self.readCacheSavedTokens = max(0, readCacheSavedTokens)
        self.compactedMessagesCount = max(0, compactedMessagesCount)
        self.compactionSavedTokens = max(0, compactionSavedTokens)
        self.serverCacheReadTokens = max(0, serverCacheReadTokens)
        self.totalSavedTokens = max(0, totalSavedTokens)
        self.bustReasonCounts = bustReasonCounts
    }
}

/// Агрегат производительности и надёжности выполнения (Зона 3, блок 3).
package struct TelemetryPerformanceAndReliabilityProjection: Sendable, Equatable, Hashable {
    package let stepsCount: Int
    package let averageTTFTMilliseconds: Int
    package let p95TTFTMilliseconds: Int
    package let averageTokensPerSecond: Double
    package let llmDurationMilliseconds: Int
    package let toolDurationMilliseconds: Int?
    package let averageStepsPerTurn: Double
    // periphery:ignore
    package let totalDeclaredTools: Int
    package let totalEmittedTools: Int
    // periphery:ignore
    package let toolFailuresCount: Int?
    package let toolSuccessRatePercentage: Int?
    package let failoverCount: Int
    package let failedStepsCount: Int
    // periphery:ignore
    package let cancelledStepsCount: Int
    package let undoRollbacksCount: Int

    package init(
        stepsCount: Int = 0,
        averageTTFTMilliseconds: Int,
        p95TTFTMilliseconds: Int,
        averageTokensPerSecond: Double,
        llmDurationMilliseconds: Int,
        toolDurationMilliseconds: Int?,
        averageStepsPerTurn: Double,
        totalDeclaredTools: Int,
        totalEmittedTools: Int,
        toolFailuresCount: Int?,
        toolSuccessRatePercentage: Int?,
        failoverCount: Int,
        failedStepsCount: Int,
        cancelledStepsCount: Int,
        undoRollbacksCount: Int
    ) {
        self.stepsCount = max(0, stepsCount)
        self.averageTTFTMilliseconds = max(0, averageTTFTMilliseconds)
        self.p95TTFTMilliseconds = max(0, p95TTFTMilliseconds)
        self.averageTokensPerSecond = max(0, averageTokensPerSecond)
        self.llmDurationMilliseconds = max(0, llmDurationMilliseconds)
        self.toolDurationMilliseconds = toolDurationMilliseconds.map { max(0, $0) }
        self.averageStepsPerTurn = max(0, averageStepsPerTurn)
        self.totalDeclaredTools = max(0, totalDeclaredTools)
        self.totalEmittedTools = max(0, totalEmittedTools)
        self.toolFailuresCount = toolFailuresCount.map { max(0, $0) }
        self.toolSuccessRatePercentage = toolSuccessRatePercentage.map { max(0, min(100, $0)) }
        self.failoverCount = max(0, failoverCount)
        self.failedStepsCount = max(0, failedStepsCount)
        self.cancelledStepsCount = max(0, cancelledStepsCount)
        self.undoRollbacksCount = max(0, undoRollbacksCount)
    }
}

/// Детальная строка трассировки одного шага [THK]/[DEC]/[EXC] при выбранном ходе.
package struct TelemetryStepTraceRow: Identifiable, Sendable, Equatable, Hashable {
    package let id: UUID
    // periphery:ignore
    package let stepIndex: Int
    package let agentActor: AgentActorTag
    package let moduleKind: AgentModelModuleKind
    package let engineeringMode: AgentEngineeringMode
    package let modelDisplayName: String
    // periphery:ignore
    package let providerKind: String
    package let usage: LLMTokenUsage
    package let ttftMilliseconds: Int
    // periphery:ignore
    package let durationMilliseconds: Int
    package let tokensPerSecond: Double
    package let declaredToolCount: Int
    package let toolCallsEmittedCount: Int
    // periphery:ignore
    package let toolFailuresCount: Int
    // periphery:ignore
    package let toolExecutionDurationMilliseconds: Int
    package let finishStatus: AgentTelemetryStepFinishStatus
    package let cacheBustReason: AgentCacheBustReason
    package let wasFailoverAttempt: Bool
    // periphery:ignore
    package let estimatedCostUSD: Double?

    package init(
        id: UUID,
        stepIndex: Int,
        agentActor: AgentActorTag,
        moduleKind: AgentModelModuleKind,
        engineeringMode: AgentEngineeringMode,
        modelDisplayName: String,
        providerKind: String,
        usage: LLMTokenUsage,
        ttftMilliseconds: Int,
        durationMilliseconds: Int,
        tokensPerSecond: Double,
        declaredToolCount: Int,
        toolCallsEmittedCount: Int,
        toolFailuresCount: Int,
        toolExecutionDurationMilliseconds: Int,
        finishStatus: AgentTelemetryStepFinishStatus,
        cacheBustReason: AgentCacheBustReason,
        wasFailoverAttempt: Bool,
        estimatedCostUSD: Double?
    ) {
        self.id = id
        self.stepIndex = stepIndex
        self.agentActor = agentActor
        self.moduleKind = moduleKind
        self.engineeringMode = engineeringMode
        self.modelDisplayName = modelDisplayName
        self.providerKind = providerKind
        self.usage = usage
        self.ttftMilliseconds = max(0, ttftMilliseconds)
        self.durationMilliseconds = max(0, durationMilliseconds)
        self.tokensPerSecond = max(0, tokensPerSecond)
        self.declaredToolCount = max(0, declaredToolCount)
        self.toolCallsEmittedCount = max(0, toolCallsEmittedCount)
        self.toolFailuresCount = max(0, toolFailuresCount)
        self.toolExecutionDurationMilliseconds = max(0, toolExecutionDurationMilliseconds)
        self.finishStatus = finishStatus
        self.cacheBustReason = cacheBustReason
        self.wasFailoverAttempt = wasFailoverAttempt
        self.estimatedCostUSD = estimatedCostUSD
    }
}
