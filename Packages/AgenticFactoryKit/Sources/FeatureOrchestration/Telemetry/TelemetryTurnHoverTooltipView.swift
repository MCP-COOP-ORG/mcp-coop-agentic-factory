// ABOUTME: FeatureOrchestration/Telemetry/TelemetryTurnHoverTooltipView.swift
// ROLE: Компактный ховер-тултип сегмента (DSBubbleTooltipSurface) и детальный клик-попап паспорта хода/Summary.
// BOUNDARIES: Чистые презентационные вьюхи поверх проекций Domain и примитивов DesignSystem; без вычислений и фейковых $.
// CONTEXT: Разделяет Hover (мини-тултип по конкретному подстолбику-сегменту) и Click (расширенный паспорт в DSPopoverContainer).

import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Данные для компактного ховер-тултипа одного подстолбика-сегмента графика.
struct TelemetrySegmentHoverPayload: Equatable {
    let segment: TelemetryBarSegment
}

/// Компактный Liquid Glass мини-тултип для ховера по конкретному сегменту столбика.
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
        let sharePct = Int((payload.segment.shareRatio * Tokens.percentScale).rounded())
        let shape = Capsule(style: .continuous)

        HStack(spacing: DSSpacing.xs) {
            Circle()
                .fill(TelemetryChartThemeMapper.seriesColor(
                    for: payload.segment.seriesKind,
                    colorMap: colorMap,
                    in: theme
                ))
                .frame(width: Tokens.dotSize, height: Tokens.dotSize)

            Text(payload.segment.displayName)
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)

            Text("\(AgentTelemetryTokens.formatCompactTokens(payload.segment.tokens)) (\(sharePct)%)")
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

/// Данные для расширенного клик-попапа хода или итогового столбика `Summary`.
struct TelemetryTooltipPayload: Equatable {
    let title: String
    let subtitle: String
    let totalTokens: Int
    let usage: LLMTokenUsage
    let estimatedCostUSD: Double?
    let cacheHitPercentage: Int
    let averageTTFTMilliseconds: Int
    let tokensPerSecond: Double
    let totalDurationMilliseconds: Int
    let stepsCount: Int
    let toolCallsCount: Int
    let averageSystemPromptTokens: Int
    let segments: [TelemetryBarSegment]

    static func from(turn: TelemetryTurnBarProjection) -> Self {
        Self(
            title: turn.label,
            subtitle: turn.promptPreview,
            totalTokens: turn.totalTokens,
            usage: turn.usage,
            estimatedCostUSD: turn.estimatedCostUSD,
            cacheHitPercentage: turn.cacheHitPercentage,
            averageTTFTMilliseconds: turn.averageTTFTMilliseconds,
            tokensPerSecond: turn.tokensPerSecond,
            totalDurationMilliseconds: turn.totalDurationMilliseconds,
            stepsCount: turn.stepsCount,
            toolCallsCount: turn.toolCallsCount,
            averageSystemPromptTokens: turn.averageSystemPromptTokens,
            segments: turn.segments
        )
    }

    static func from(summary: TelemetrySummaryBarProjection, title: String) -> Self {
        Self(
            title: title,
            subtitle: "",
            totalTokens: summary.totalTokens,
            usage: summary.usage,
            estimatedCostUSD: summary.estimatedCostUSD,
            cacheHitPercentage: summary.cacheHitPercentage,
            averageTTFTMilliseconds: summary.averageTTFTMilliseconds,
            tokensPerSecond: summary.tokensPerSecond,
            totalDurationMilliseconds: summary.totalDurationMilliseconds,
            stepsCount: summary.stepsCount,
            toolCallsCount: summary.totalToolCallsCount,
            averageSystemPromptTokens: summary.averageSystemPromptTokens,
            segments: summary.segments
        )
    }
}

/// Расширенный инженерный паспорт хода/Summary для открытия в `DSPopoverContainer(surface: .nativeGlass)` по клику.
struct TelemetryTurnHoverTooltipView: View {
    enum Tokens {
        static let popoverWidth: CGFloat = 296
        static let seriesDotSize: CGFloat = 7
        static let maxSegmentsShown = 5
    }

    @Environment(\.theme) private var theme
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    let payload: TelemetryTooltipPayload
    let colorMap: [String: Color]

    init(payload: TelemetryTooltipPayload, colorMap: [String: Color] = [:]) {
        self.payload = payload
        self.colorMap = colorMap
    }

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    var body: some View {
        DSPopoverContainer(width: Tokens.popoverWidth, surface: .nativeGlass) {
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                headerRow

                if !payload.subtitle.isEmpty {
                    Text(payload.subtitle)
                        .font(DSTypography.caption)
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(2)
                }

                DSDivider()

                tokenBreakdownGrid

                DSDivider()

                timingRow

                if !payload.segments.isEmpty {
                    DSDivider()
                    segmentsList
                }
            }
        }
    }

    private var headerRow: some View {
        HStack(spacing: DSSpacing.xs) {
            DSBadge(text: payload.title, tone: .accent, isMonospaced: true)
            Text(AgentTelemetryTokens.formatCompactTokens(payload.totalTokens))
                .font(DSTypography.monoBody)
                .foregroundStyle(theme.textPrimary)
            Spacer(minLength: DSSpacing.xs)
            let costText = TelemetryChartThemeMapper.formatOptionalCost(payload.estimatedCostUSD)
                ?? AppStrings.Telemetry.dashPlaceholder(manager: languageManager)
            Text(costText)
                .font(DSTypography.monoCaption)
                .foregroundStyle(
                    payload.estimatedCostUSD != nil
                        ? theme.telemetryPalette.savingsAccent
                        : theme.textMuted
                )
        }
    }

    private var tokenBreakdownGrid: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            metricRow(
                label: AppStrings.Telemetry.tooltipUncached(manager: languageManager),
                value: AgentTelemetryTokens.formatCompactTokens(payload.usage.uncachedInputTokens)
            )
            metricRow(
                label: AppStrings.Telemetry.tooltipCacheRead(manager: languageManager),
                value: "\(AgentTelemetryTokens.formatCompactTokens(payload.usage.cacheReadInputTokens)) (\(payload.cacheHitPercentage)%)"
            )
            metricRow(
                label: AppStrings.Telemetry.tooltipCacheWrite(manager: languageManager),
                value: AgentTelemetryTokens.formatCompactTokens(payload.usage.cacheCreationInputTokens)
            )
            metricRow(
                label: AppStrings.Telemetry.tooltipOutputReasoning(manager: languageManager),
                value: "\(AgentTelemetryTokens.formatCompactTokens(payload.usage.outputTokens)) / \(AgentTelemetryTokens.formatCompactTokens(payload.usage.reasoningOutputTokens))"
            )
            metricRow(
                label: AppStrings.Telemetry.tooltipStepsOps(manager: languageManager),
                value: "\(payload.stepsCount) / \(payload.toolCallsCount)"
            )
            metricRow(
                label: AppStrings.Telemetry.tooltipSystemPrompt(manager: languageManager),
                value: AgentTelemetryTokens.formatCompactTokens(payload.averageSystemPromptTokens)
            )
        }
    }

    private var timingRow: some View {
        HStack(spacing: DSSpacing.sm) {
            Text(
                "\(AppStrings.Telemetry.tooltipTTFT(manager: languageManager)): \(AgentTelemetryTokens.formatDuration(milliseconds: payload.averageTTFTMilliseconds))"
            )
            .font(DSTypography.monoCaption)
            .foregroundStyle(theme.textSecondary)
            Spacer(minLength: DSSpacing.xs)
            Text(TelemetryChartThemeMapper.formatSpeed(payload.tokensPerSecond))
                .font(DSTypography.monoCaption)
                .foregroundStyle(theme.accentTeal)
            Text(AgentTelemetryTokens.formatDuration(milliseconds: payload.totalDurationMilliseconds))
                .font(DSTypography.monoCaption)
                .foregroundStyle(theme.textMuted)
        }
    }

    private var segmentsList: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            Text(AppStrings.Telemetry.tooltipBreakdown(manager: languageManager))
                .font(DSTypography.microBadge)
                .foregroundStyle(theme.textMuted)
            ForEach(payload.segments.prefix(Tokens.maxSegmentsShown)) { segment in
                HStack(spacing: DSSpacing.xs) {
                    Circle()
                        .fill(TelemetryChartThemeMapper.seriesColor(
                            for: segment.seriesKind,
                            colorMap: colorMap,
                            in: theme
                        ))
                        .frame(width: Tokens.seriesDotSize, height: Tokens.seriesDotSize)
                    Text(segment.displayName)
                        .font(DSTypography.caption)
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                    Spacer(minLength: DSSpacing.xs)
                    Text(AgentTelemetryTokens.formatCompactTokens(segment.tokens))
                        .font(DSTypography.monoCaption)
                        .foregroundStyle(theme.textSecondary)
                }
            }
        }
    }

    private func metricRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(DSTypography.caption)
                .foregroundStyle(theme.textMuted)
            Spacer(minLength: DSSpacing.sm)
            Text(value)
                .font(DSTypography.monoCaption)
                .foregroundStyle(theme.textPrimary)
        }
    }
}
