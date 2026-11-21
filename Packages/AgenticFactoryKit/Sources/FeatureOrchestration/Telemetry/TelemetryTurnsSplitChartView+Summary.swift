// ABOUTME: FeatureOrchestration/Telemetry/TelemetryTurnsSplitChartView+Summary.swift
// ROLE: Правый закреплённый график Summary, оверлей мини-тултипа по курсору и хелперы сегментов сплит-графика.
// BOUNDARIES: Чистое расширение SwiftUI-вьюхи с локальным internal import Charts; запрещены импорты Engine* и I/O.
// CONTEXT: Выделено из TelemetryTurnsSplitChartView.swift для сохранения запаса по размеру файла (< 500 строк) и когезивности SRP.

internal import Charts
import DesignSystem
import Domain
import SwiftUI

extension TelemetryTurnsSplitChartView {
    func pinnedSummaryChart(colorMap: [String: Color]) -> some View {
        let summaryLabel = AppStrings.Telemetry.summaryLabel(manager: languageManager)
        let summaryYMax = Int(ceil(Double(max(1, snapshot.summary.totalTokens)) * Tokens.yScaleHeadroomMultiplier))
        return summaryBarChart(summaryLabel: summaryLabel, colorMap: colorMap)
            .padding(.top, Tokens.chartTopPadding)
            .chartYScale(domain: 0 ... summaryYMax)
            .chartYAxis { summaryYAxis }
            .chartXAxis { summaryXAxis(label: summaryLabel) }
            .frame(width: Tokens.summaryChartWidth, height: Tokens.chartHeight)
            .chartOverlay { proxy in
                summaryChartOverlay(proxy: proxy, summaryLabel: summaryLabel)
            }
            .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.telemetrySummaryBar)
    }

    private func summaryBarChart(summaryLabel: String, colorMap: [String: Color]) -> some View {
        Chart {
            if snapshot.summary.segments.isEmpty {
                BarMark(
                    x: .value(Tokens.summaryAxisKey, summaryLabel),
                    y: .value(Tokens.tokensAxisKey, 0),
                    width: .fixed(Tokens.barWidth)
                )
                .foregroundStyle(theme.borderSubtle)
            } else {
                ForEach(snapshot.summary.segments) { segment in
                    let opacity = segmentOpacity(for: segment, turn: nil)
                    BarMark(
                        x: .value(Tokens.summaryAxisKey, summaryLabel),
                        y: .value(Tokens.tokensAxisKey, segment.tokens),
                        width: .fixed(Tokens.barWidth)
                    )
                    .foregroundStyle(
                        TelemetryChartThemeMapper.seriesColor(
                            for: segment.seriesKind,
                            colorMap: colorMap,
                            in: theme
                        ).opacity(opacity)
                    )
                    .clipShape(.rect(cornerRadius: Tokens.barCornerRadius))
                }
            }
        }
    }

    @AxisContentBuilder
    private var summaryYAxis: some AxisContent {
        AxisMarks(position: .trailing) { value in
            if let intVal = value.as(Int.self) {
                AxisValueLabel {
                    Text(AgentTelemetryTokens.formatCompactTokens(intVal))
                        .font(DSTypography.monoMicro)
                        .foregroundStyle(theme.textMuted)
                        .frame(minWidth: Tokens.yAxisLabelMinWidth, alignment: .trailing)
                }
            }
        }
    }

    @AxisContentBuilder
    private func summaryXAxis(label: String) -> some AxisContent {
        AxisMarks { _ in
            AxisValueLabel {
                Text(label)
                    .font(DSTypography.monoCaption)
                    .foregroundStyle(theme.textPrimary)
            }
        }
    }

    private func summaryChartOverlay(proxy: ChartProxy, summaryLabel: String) -> some View {
        GeometryReader { geometry in
            Rectangle()
                .fill(Color.clear)
                .contentShape(Rectangle())
                .pointingHandCursor()
                .onContinuousHover { phase in
                    switch phase {
                    case let .active(location):
                        guard let plotFrame = proxy.plotFrame else {
                            clearHover()
                            return
                        }
                        let plotOrigin = geometry[plotFrame].origin
                        let localY = location.y - plotOrigin.y
                        guard let yVal = proxy.value(atY: localY, as: Double.self),
                              let segment = segmentAt(yValue: yVal, in: snapshot.summary.segments) else {
                            clearHover()
                            return
                        }
                        let spaceFrame = geometry.frame(in: .named(Tokens.chartCoordinateSpace))
                        hoveredAnchorX = spaceFrame.minX + location.x
                        hoveredAnchorTopY = spaceFrame.minY + location.y
                        hoveredSegment = TelemetrySegmentHoverPayload(turnLabel: summaryLabel, segment: segment)
                    case .ended:
                        clearHover()
                    }
                }
                .onTapGesture {
                    summaryAnchorRect = geometry.frame(in: .named(Tokens.chartCoordinateSpace))
                    isSummaryPopoverPresented = true
                }
        }
    }

    @ViewBuilder
    func miniHoverTooltipOverlay(colorMap: [String: Color]) -> some View {
        if let hoveredSegment, let anchorX = hoveredAnchorX, let anchorTopY = hoveredAnchorTopY {
            let maxOffsetX = max(
                Tokens.tooltipEdgeMargin,
                splitContainerWidth - miniTooltipWidth - Tokens.tooltipEdgeMargin
            )
            let clampedX = min(
                maxOffsetX,
                max(Tokens.tooltipEdgeMargin, anchorX - miniTooltipWidth * Tokens.halfMultiplier)
            )
            let offsetY = max(Tokens.miniTooltipMinY, anchorTopY - miniTooltipHeight - Tokens.miniTooltipClearance)
            TelemetrySegmentHoverTooltipView(payload: hoveredSegment, colorMap: colorMap)
                .onGeometryChange(for: CGSize.self) { $0.size } action: { size in
                    miniTooltipHeight = size.height
                    miniTooltipWidth = size.width
                }
                .offset(x: clampedX, y: offsetY)
                .allowsHitTesting(false)
        }
    }

    func segmentAt(yValue: Double, in segments: [TelemetryBarSegment]) -> TelemetryBarSegment? {
        guard yValue >= 0 else { return nil }
        var cumulative: Double = 0
        for segment in segments {
            let next = cumulative + Double(segment.tokens)
            if yValue >= cumulative, yValue <= next {
                return segment
            }
            cumulative = next
        }
        return nil
    }

    func segmentOpacity(for segment: TelemetryBarSegment, turn: TelemetryTurnBarProjection?) -> Double {
        if let turn, let selectedTurnID = snapshot.selectedTurnID, selectedTurnID != turn.turnID {
            return Tokens.dimmedOpacity
        }
        guard let selectedModelKey = snapshot.selectedModelKey else {
            return 1.0
        }
        switch snapshot.groupingMode {
        case .byModel:
            return segment.seriesKey == selectedModelKey ? 1.0 : Tokens.dimmedOpacity
        case .byAgent:
            return (turn?.isHighlightedByModelFilter ?? true) ? 1.0 : Tokens.dimmedOpacity
        }
    }

    func clearHover() {
        hoveredSegment = nil
        hoveredAnchorX = nil
        hoveredAnchorTopY = nil
    }
}
