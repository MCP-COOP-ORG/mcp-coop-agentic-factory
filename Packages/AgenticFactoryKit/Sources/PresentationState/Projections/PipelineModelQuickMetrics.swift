// ABOUTME: PresentationState/Projections/PipelineModelQuickMetrics.swift
// ROLE: Иммутабельная проекция быстрых числовых метрик, кулдауна и статуса фолбэка модели для плиток Pipeline.
// BOUNDARIES: Чистая Value-структура PresentationState без SwiftUI, AppKit, Engine* и фейковых значений-заглушек.
// CONTEXT: Формирует одну моноширинную строку метрик для слотов [THK]/[DEC]/[EXC] и краткий статус строк поповера цепочки.

package import Domain
package import Foundation
import CommonFoundation

/// Детерминированные числовые показатели и состояние ограничений модели в когнитивном пайплайне.
package struct PipelineModelQuickMetrics: Sendable, Equatable, Hashable {
    private enum Tokens {
        static let metricSeparator = " · "
        static let slashSeparator = "/"
        static let secondsSuffix = "s"
    }

    package let compactMetricsLine: String?
    package let cooldownRemainingSeconds: Int?
    package let isFallbackActive: Bool
    package let popoverStatusText: String?
    package let quotaHealth: TelemetryRingHealthState

    package static let empty = Self(
        compactMetricsLine: nil,
        cooldownRemainingSeconds: nil,
        isFallbackActive: false,
        popoverStatusText: nil,
        quotaHealth: .healthy
    )

    package init(
        compactMetricsLine: String?,
        cooldownRemainingSeconds: Int?,
        isFallbackActive: Bool,
        popoverStatusText: String?,
        quotaHealth: TelemetryRingHealthState = .healthy
    ) {
        self.compactMetricsLine = compactMetricsLine
        self.cooldownRemainingSeconds = cooldownRemainingSeconds
        self.isFallbackActive = isFallbackActive
        self.popoverStatusText = popoverStatusText
        self.quotaHealth = quotaHealth
    }

    /// Группирует и хронологически сортирует шаги телеметрии всех агентов по `modelKey` за один проход.
    package static func stepsByModelKey(
        in telemetryByAgent: [AgentActorTag: AgentSessionTelemetrySnapshot]
    ) -> [String: [AgentTelemetryStepRecord]] {
        TelemetryObservatoryProjectionEngine.stepsByModelKey(in: telemetryByAgent)
    }

    /// Вычисляет числовые метрики, статус кулдауна и фолбэка для конкретной модели из телеметрии сессии и rate-limits.
    package static func build(
        for model: LLMModelDescriptor,
        telemetryByAgent: [AgentActorTag: AgentSessionTelemetrySnapshot],
        rateLimitsByModelKey: [String: LLMProviderRateLimitSnapshot],
        referenceDate: Date = Date()
    ) -> PipelineModelQuickMetrics {
        let modelKey = LLMModelCapabilitiesTokens.makeModelKey(
            provider: model.provider,
            modelID: model.modelIdentifier
        )
        let steps = TelemetryObservatoryProjectionEngine.chronologicalSteps(
            forModelKey: modelKey,
            in: telemetryByAgent
        )
        return buildFromSteps(
            for: model,
            modelKey: modelKey,
            steps: steps,
            rateLimitsByModelKey: rateLimitsByModelKey,
            referenceDate: referenceDate
        )
    }

    /// Вычисляет быстрые метрики модели по предварительно сгруппированным и отсортированным шагам `pregroupedSteps`.
    package static func build(
        for model: LLMModelDescriptor,
        pregroupedSteps: [String: [AgentTelemetryStepRecord]],
        rateLimitsByModelKey: [String: LLMProviderRateLimitSnapshot],
        referenceDate: Date = Date()
    ) -> PipelineModelQuickMetrics {
        let modelKey = LLMModelCapabilitiesTokens.makeModelKey(
            provider: model.provider,
            modelID: model.modelIdentifier
        )
        return buildFromSteps(
            for: model,
            modelKey: modelKey,
            steps: pregroupedSteps[modelKey] ?? [],
            rateLimitsByModelKey: rateLimitsByModelKey,
            referenceDate: referenceDate
        )
    }

    private static func buildFromSteps(
        for model: LLMModelDescriptor,
        modelKey: String,
        steps: [AgentTelemetryStepRecord],
        rateLimitsByModelKey: [String: LLMProviderRateLimitSnapshot],
        referenceDate: Date
    ) -> PipelineModelQuickMetrics {
        let metadata = model.telemetryMetadata
        let rateLimit = rateLimitsByModelKey[modelKey]
        let signals = TelemetryObservatoryProjectionEngine.collectQuotaSignals(
            metadata: metadata,
            rateLimit: rateLimit
        )
        let bottleneck = TelemetryObservatoryProjectionEngine.resolveBottleneckQuotaCandidate(from: signals)
        let cooldownSeconds = rateLimit?.cooldownRemainingSeconds(at: referenceDate)
        let isDailyExhausted = metadata?.rateLimitRequestsPerDay != nil && (rateLimit?.isDailyQuotaExhausted == true)
        let isFallbackActive = (rateLimit?.failoverCount ?? 0) > 0
            || isDailyExhausted
            || (steps.last?.wasFailoverAttempt == true)

        let compactLine = buildCompactMetricsLine(
            bottleneck: bottleneck,
            maxContext: metadata?.contextWindowTokens,
            steps: steps
        )
        let popoverStatus = buildPopoverStatusText(
            cooldownSeconds: cooldownSeconds,
            bottleneck: bottleneck,
            maxContext: metadata?.contextWindowTokens
        )
        let health = resolveQuotaHealth(
            cooldownSeconds: cooldownSeconds,
            isDailyExhausted: isDailyExhausted,
            bottleneck: bottleneck,
            maxContext: metadata?.contextWindowTokens,
            steps: steps
        )

        return PipelineModelQuickMetrics(
            compactMetricsLine: compactLine,
            cooldownRemainingSeconds: cooldownSeconds,
            isFallbackActive: isFallbackActive,
            popoverStatusText: popoverStatus,
            quotaHealth: health
        )
    }

    private static func buildCompactMetricsLine(
        bottleneck: TelemetryObservatoryProjectionEngine.QuotaSignalCandidate?,
        maxContext: Int?,
        steps: [AgentTelemetryStepRecord]
    ) -> String? {
        let quotaSegment = bottleneck?.compactLabel
        let usage = TelemetryObservatoryProjectionEngine.aggregateUsage(steps)
        let lastInput = TelemetryObservatoryProjectionEngine.lastInputTokens(in: steps)

        let contextSegment: String? = maxContext.map { limit in
            let maxText = MetricFormatters.formatCompactCount(limit)
            if !steps.isEmpty, lastInput > 0 {
                return "\(MetricFormatters.formatCompactCount(lastInput))\(Tokens.slashSeparator)\(maxText)"
            }
            return maxText
        }

        let cacheSegment: String? = if !steps.isEmpty, usage.cacheHitPercentage > 0 {
            "\(usage.cacheHitPercentage)\(SharedUnitTokens.percentSuffix)"
        } else {
            nil
        }

        let parts: [String]
        if quotaSegment != nil || contextSegment != nil {
            parts = [quotaSegment, contextSegment, cacheSegment].compactMap(\.self)
        } else if !steps.isEmpty, usage.totalTokens > 0 {
            let tokensText = MetricFormatters.formatCompactCount(usage.totalTokens)
            parts = [tokensText, cacheSegment].compactMap(\.self)
        } else {
            return nil
        }

        return parts.isEmpty ? nil : parts.joined(separator: Tokens.metricSeparator)
    }

    private static func buildPopoverStatusText(
        cooldownSeconds: Int?,
        bottleneck: TelemetryObservatoryProjectionEngine.QuotaSignalCandidate?,
        maxContext: Int?
    ) -> String? {
        if let cooldownSeconds {
            return "\(cooldownSeconds)\(Tokens.secondsSuffix)"
        }
        if let bottleneck {
            return bottleneck.compactLabel
        }
        if let maxContext {
            return MetricFormatters.formatCompactCount(maxContext)
        }
        return nil
    }

    private static func resolveQuotaHealth(
        cooldownSeconds: Int?,
        isDailyExhausted: Bool,
        bottleneck: TelemetryObservatoryProjectionEngine.QuotaSignalCandidate?,
        maxContext: Int?,
        steps: [AgentTelemetryStepRecord]
    ) -> TelemetryRingHealthState {
        if cooldownSeconds != nil || isDailyExhausted {
            return .critical
        }
        if let bottleneck {
            return TelemetryRingHealthState.from(remainingRatio: bottleneck.ratio)
        }
        if let maxContext, !steps.isEmpty {
            let remaining = TelemetryObservatoryProjectionEngine.contextRemainingRatio(
                maxContext: maxContext,
                steps: steps
            )
            return TelemetryRingHealthState.from(remainingRatio: remaining)
        }
        return .healthy
    }
}
