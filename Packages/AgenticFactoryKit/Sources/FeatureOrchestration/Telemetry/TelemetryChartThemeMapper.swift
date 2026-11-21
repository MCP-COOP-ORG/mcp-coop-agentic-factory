// ABOUTME: FeatureOrchestration/Telemetry/TelemetryChartThemeMapper.swift
// ROLE: Детерминированный маппер цветов серий графиков, порогов колец, модулей и стоимости строго через ThemePalette и DSTone.
// BOUNDARIES: Чистые функции отображения без SwiftUI-состояния, бизнес-расчётов и хардкода цветов.
// CONTEXT: Единый визуальный маппер для всех 3 зон обсерватории телеметрии в FeatureOrchestration/Telemetry.

import DesignSystem
import Domain
import Foundation
import SwiftUI

/// Детерминированный маппер доменных серий и состояний телеметрии в семантические цвета `ThemePalette`.
enum TelemetryChartThemeMapper {
    private enum Tokens {
        static let usdFormatZero = "$0.00"
        static let usdFormatSmall = "$%.4f"
        static let usdFormatStandard = "$%.2f"
        static let smallCostThreshold = 0.01
        static let speedFormat = "%.0f tok/s"
        static let stepsPerTurnFormat = "%.1f"
    }

    /// Строит карту гарантированно контрастных цветов для всех серий текущего графика (без коллизий).
    static func seriesColorMap(for legendItems: [TelemetryLegendItem], in theme: ThemePalette) -> [String: Color] {
        let palette = theme.telemetryPalette.seriesColors
        var result: [String: Color] = [:]
        for (index, item) in legendItems.enumerated() {
            result[item.seriesKey] = palette[index % palette.count]
        }
        return result
    }

    /// Возвращает цвет серии графика (агента или модели) с учётом карты контрастных цветов графика.
    static func seriesColor(
        for kind: TelemetrySeriesKind,
        colorMap: [String: Color] = [:],
        in theme: ThemePalette
    ) -> Color {
        switch kind {
        case let .agent(actor):
            return colorMap[actor.code] ?? actorColor(for: actor, in: theme)
        case let .model(modelKey, _):
            return colorMap[modelKey] ?? modelColor(for: modelKey, in: theme)
        }
    }

    /// Детерминированный цвет для агента `[MA]` и `[SA-1..N]`.
    static func actorColor(for actor: AgentActorTag, in theme: ThemePalette) -> Color {
        switch actor {
        case .mainAgent:
            return theme.accentPrimary
        case let .subAgent(index):
            let palette = subagentPalette(in: theme)
            return palette[max(0, index - 1) % palette.count]
        }
    }

    private enum HashTokens {
        static let djb2Seed = 5_381
        static let djb2Shift = 5
    }

    /// Детерминированный цвет для модели по стабильному хешу `modelKey`.
    static func modelColor(for modelKey: String, in theme: ThemePalette) -> Color {
        let palette = theme.telemetryPalette.seriesColors
        let stableHash = modelKey.unicodeScalars.reduce(HashTokens.djb2Seed) { hash, scalar in
            ((hash << HashTokens.djb2Shift) &+ hash) &+ Int(scalar.value)
        }
        let index = abs(stableHash) % palette.count
        return palette[index]
    }

    /// Цвет внешнего кольца модели из `DSTelemetryPalette` по порогам остатка ресурса.
    static func ringOuterColor(for health: TelemetryRingHealthState, in theme: ThemePalette) -> Color {
        let palette = theme.telemetryPalette
        switch health {
        case .healthy:
            return palette.ringOuterNormal
        case .warning:
            return palette.ringOuterWarning
        case .critical:
            return palette.ringOuterCritical
        }
    }

    /// Семантический `DSTone` для внешнего кольца модели по порогам остатка ресурса.
    static func ringTone(for health: TelemetryRingHealthState) -> DSTone {
        switch health {
        case .healthy:
            return .success
        case .warning:
            return .warning
        case .critical:
            return .danger
        }
    }

    /// Цвет и `DSTone` для когнитивного модуля `[THK]`, `[DEC]`, `[EXC]`.
    static func moduleTone(for kind: AgentModelModuleKind) -> DSTone {
        switch kind {
        case .thinking:
            return .info
        case .decision:
            return .violet
        case .execution:
            return .teal
        }
    }

    /// `DSTone` для статуса завершения шага.
    static func finishStatusTone(for status: AgentTelemetryStepFinishStatus) -> DSTone {
        switch status {
        case .completed:
            return .success
        case .toolCalls:
            return .info
        case .failed:
            return .danger
        case .cancelled:
            return .warning
        }
    }

    /// Форматирует стоимость в USD, если тариф задан у модели (`nil` — скрывается в UI).
    static func formatOptionalCost(_ usd: Double?) -> String? {
        guard let usd else { return nil }
        if usd <= 0 {
            return Tokens.usdFormatZero
        }
        if usd < Tokens.smallCostThreshold {
            return String(format: Tokens.usdFormatSmall, usd)
        }
        return String(format: Tokens.usdFormatStandard, usd)
    }

    /// Форматирует стоимость в USD (или честный `N/A` при неизвестном тарифе).
    static func formatCost(_ usd: Double?, manager: LanguageManager) -> String {
        formatOptionalCost(usd) ?? AppStrings.Telemetry.tooltipNotAvailable(manager: manager)
    }

    /// Форматирует скорость генерации токенов.
    static func formatSpeed(_ tokensPerSecond: Double) -> String {
        String(format: Tokens.speedFormat, tokensPerSecond)
    }

    /// Форматирует среднее число шагов на ход.
    static func formatStepsPerTurn(_ value: Double) -> String {
        String(format: Tokens.stepsPerTurnFormat, value)
    }

    /// Подпись источника измерения внешнего кольца модели.
    static func quotaSourceLabel(for source: LLMQuotaMeasurementSource, manager: LanguageManager) -> String {
        switch source {
        case .providerHTTPHeaders:
            return AppStrings.Telemetry.ringsSourceHTTP(manager: manager)
        case .localThrottleWindow:
            return AppStrings.Telemetry.ringsSourceThrottle(manager: manager)
        case .contextWindowMetadata:
            return AppStrings.Telemetry.ringsSourceContext(manager: manager)
        case .sessionShareFallback:
            return AppStrings.Telemetry.ringsSourceShare(manager: manager)
        }
    }

    private static func subagentPalette(in theme: ThemePalette) -> [Color] {
        [
            theme.accentTeal,
            theme.accentViolet,
            theme.statusInfo,
            theme.statusSuccess,
            theme.statusWarning
        ]
    }
}
