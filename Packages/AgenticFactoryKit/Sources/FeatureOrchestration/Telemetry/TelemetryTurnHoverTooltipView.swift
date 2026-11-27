// ABOUTME: FeatureOrchestration/Telemetry/TelemetryTurnHoverTooltipView.swift
// ROLE: Компактный ховер-тултип слоя столбика телеметрии на Liquid Glass.
// BOUNDARIES: Чистая презентационная вьюха поверх TelemetrySegmentHoverPayload и DesignSystem; без вычислений и I/O.
// CONTEXT: Показывает название серии (или Total), число токенов и долю (%) при наведении курсора на столбик.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Данные для компактного ховер-тултипа одного слоя столбика графика.
struct TelemetrySegmentHoverPayload: Equatable {
    let displayName: String
    let tokens: Int
    let shareRatio: Double
    let seriesKind: TelemetrySeriesKind?
}

/// Компактный Liquid Glass мини-тултип для ховера по конкретному слою столбика.
struct TelemetrySegmentHoverTooltipView: View {
    enum Tokens {
        static let dotSize: CGFloat = 7
        static let percentScale: Double = SharedUnitTokens.percentageScale
        static let tintOpacity: Double = 0.65
    }

    @Environment(\.theme) private var theme

    let payload: TelemetrySegmentHoverPayload
    let colorMap: [String: Color]

    var body: some View {
        let sharePct = Int((payload.shareRatio * Tokens.percentScale).rounded())
        let shape = Capsule(style: .continuous)
        let dotColor = payload.seriesKind.map {
            TelemetryChartThemeMapper.seriesColor(for: $0, colorMap: colorMap, in: theme)
        } ?? TelemetryChartThemeMapper.totalLayerBaseColor(in: theme)

        HStack(spacing: DSSpacing.xs) {
            Circle()
                .fill(dotColor)
                .frame(width: Tokens.dotSize, height: Tokens.dotSize)

            Text(payload.displayName)
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)

            Text("\(AgentTelemetryTokens.formatCompactTokens(payload.tokens)) (\(sharePct)%)")
                .font(DSTypography.monoCaption)
                .foregroundStyle(theme.textSecondary)
                .lineLimit(1)
        }
        .fixedSize()
        .padding(.horizontal, DSSpacing.sm)
        .padding(.vertical, DSSpacing.xs)
        .background(shape.fill(theme.surfaceElevated.opacity(Tokens.tintOpacity)))
        .glassEffect(.regular.tint(theme.surfaceContent.opacity(Tokens.tintOpacity)), in: shape)
        .overlay(shape.stroke(theme.borderHover.opacity(DSOpacity.borderTint), lineWidth: DSStroke.subtle))
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.telemetryHoverTooltip)
    }
}
