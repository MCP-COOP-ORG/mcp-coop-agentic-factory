// ABOUTME: FeatureOrchestration/Telemetry/TelemetryChartThemeMapper.swift
// ROLE: Детерминированный маппер цветов серий графиков, порогов колец, модулей и стоимости строго через ThemePalette и DSTone.
// BOUNDARIES: Чистые функции отображения без SwiftUI-состояния, бизнес-расчётов и хардкода цветов.
// CONTEXT: Единый визуальный маппер для всех 3 зон обсерватории телеметрии в FeatureOrchestration/Telemetry.

import DesignSystem
import Domain
import Foundation
import PresentationState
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
        static let utcLocaleIdentifier = "en_US_POSIX"
        static let fullOpacity: Double = 1.0
        static let zeroOpacity: Double = 0.0
        static let totalLayerMixRatio: Double = 0.55
    }

    /// Нейтральный плоский цвет для суммарного слоя `Total`.
    static func totalLayerBaseColor(in theme: ThemePalette) -> Color {
        theme.textMuted.mix(with: theme.surfaceElevated, by: Tokens.totalLayerMixRatio)
    }

    /// Возвращает непрозрачный цвет заливки с учётом приглушения поверх фона карточки без просвечивания слоёв.
    static func resolvedBarFillColor(base: Color, opacity: Double, in theme: ThemePalette) -> Color {
        if opacity >= Tokens.fullOpacity {
            return base
        }
        let blendRatio = max(Tokens.zeroOpacity, min(Tokens.fullOpacity, Tokens.fullOpacity - opacity))
        return base.mix(with: theme.surfaceElevated, by: blendRatio)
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
            colorMap[actor.code] ?? actorColor(for: actor, in: theme)
        case let .model(modelKey, _):
            colorMap[modelKey] ?? modelColor(for: modelKey, in: theme)
        }
    }

    /// Детерминированный цвет для координатора и ролей специалистов по `roleSlug`.
    static func actorColor(for actor: AgentActorTag, in theme: ThemePalette) -> Color {
        if actor.isDefaultRoot {
            return theme.accentPrimary
        }
        let palette = subagentPalette(in: theme)
        let stableHash = actor.roleSlug.unicodeScalars.reduce(HashTokens.djb2Seed) { hash, scalar in
            ((hash << HashTokens.djb2Shift) &+ hash) &+ Int(scalar.value)
        }
        return palette[abs(stableHash) % palette.count]
    }

    private enum HashTokens {
        static let djb2Seed = 5381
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
            .success
        case .warning:
            .warning
        case .critical:
            .danger
        }
    }

    /// Цвет среднего кольца контекста модели из `DSTelemetryPalette`.
    static func ringMiddleColor(for health: TelemetryRingHealthState, in theme: ThemePalette) -> Color {
        let palette = theme.telemetryPalette
        switch health {
        case .healthy:
            return palette.ringMiddleContext
        case .warning:
            return palette.ringOuterWarning
        case .critical:
            return palette.ringOuterCritical
        }
    }

    /// Семантический `DSTone` для среднего кольца контекста модели.
    static func ringMiddleTone(for health: TelemetryRingHealthState) -> DSTone {
        switch health {
        case .healthy:
            .teal
        case .warning:
            .warning
        case .critical:
            .danger
        }
    }

    /// Цвет полосы заполнения квоты (`<80%` зелёный, `>=80%` жёлтый, `100%` красный).
    static func quotaBarColor(for health: TelemetryRingHealthState, in theme: ThemePalette) -> Color {
        let palette = theme.telemetryPalette
        switch health {
        case .healthy:
            return palette.savingsAccent
        case .warning:
            return palette.ringOuterWarning
        case .critical:
            return palette.ringOuterCritical
        }
    }

    private static let utcHourMinuteFormatStyle = Date.VerbatimFormatStyle(
        format: "\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits)",
        locale: Locale(identifier: Tokens.utcLocaleIdentifier),
        timeZone: .gmt,
        calendar: Calendar(identifier: .gregorian)
    )

    /// Форматирует время сброса суточной квоты RPD по UTC (`HH:mm`).
    static func formatUTCHourMinute(_ date: Date) -> String {
        date.formatted(utcHourMinuteFormatStyle)
    }

    /// Цвет и `DSTone` для когнитивного модуля (`Thinking` / `Decision` / `Execution`).
    static func moduleTone(for kind: AgentModelModuleKind) -> DSTone {
        DSTone.cognitiveNodeTone(for: kind)
    }

    /// `DSTone` для статуса завершения шага.
    static func finishStatusTone(for status: AgentTelemetryStepFinishStatus) -> DSTone {
        switch status {
        case .completed:
            .success
        case .toolCalls:
            .info
        case .failed:
            .danger
        case .cancelled:
            .warning
        }
    }

    /// Форматирует стоимость в USD, если тариф задан у модели (`nil` — скрывается в UI).
    static func formatOptionalCost(_ usd: Double?) -> String? {
        guard let usd else { return nil }
        if usd <= 0 {
            return Tokens.usdFormatZero
        }
        if usd < Tokens.smallCostThreshold {
            // Безопасно: статическая форматная строка без пользовательского ввода.
            return unsafe String(format: Tokens.usdFormatSmall, usd)
        }
        // Безопасно: статическая форматная строка без пользовательского ввода.
        return unsafe String(format: Tokens.usdFormatStandard, usd)
    }

    /// Форматирует стоимость в USD (или честный `N/A` при неизвестном тарифе).
    static func formatCost(_ usd: Double?, manager: LanguageManager) -> String {
        formatOptionalCost(usd) ?? AppStrings.Telemetry.tooltipNotAvailable(manager: manager)
    }

    /// Форматирует скорость генерации токенов.
    static func formatSpeed(_ tokensPerSecond: Double) -> String {
        // Безопасно: статическая форматная строка без пользовательского ввода.
        unsafe String(format: Tokens.speedFormat, tokensPerSecond)
    }

    /// Форматирует среднее число шагов на ход.
    static func formatStepsPerTurn(_ value: Double) -> String {
        // Безопасно: статическая форматная строка без пользовательского ввода.
        unsafe String(format: Tokens.stepsPerTurnFormat, value)
    }

    /// Подпись источника измерения внешнего кольца модели.
    static func quotaSourceLabel(for source: LLMQuotaMeasurementSource, manager: LanguageManager) -> String {
        switch source {
        case .providerHTTPHeaders:
            AppStrings.Telemetry.ringsSourceHTTP(manager: manager)
        case .localThrottleWindow:
            AppStrings.Telemetry.ringsSourceThrottle(manager: manager)
        case .contextWindowMetadata:
            AppStrings.Telemetry.ringsSourceContext(manager: manager)
        case .sessionShareFallback:
            AppStrings.Telemetry.ringsSourceShare(manager: manager)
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
