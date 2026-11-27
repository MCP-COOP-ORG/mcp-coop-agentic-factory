// ABOUTME: FeatureOrchestration/Telemetry/TelemetryTurnsSplitChartView+Summary.swift
// ROLE: Правый закреплённый график Summary, оверлей мини-тултипа по курсору и хелперы сегментов сплит-графика.
// BOUNDARIES: Чистое расширение SwiftUI-вьюхи с локальным internal import Charts; запрещены импорты Engine* и I/O.
// CONTEXT: Выделено из TelemetryTurnsSplitChartView.swift для сохранения запаса по размеру файла (< 500 строк) и когезивности SRP.

internal import Charts
import DesignSystem
import Domain
import PresentationState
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
                summaryChartOverlay(proxy: proxy)
            }
            .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.telemetrySummaryBar)
    }

    private func summaryBarChart(summaryLabel: String, colorMap: [String: Color]) -> some View {
        Chart {
            if snapshot.summary.segments.isEmpty {
                RectangleMark(
                    x: .value(Tokens.summaryAxisKey, summaryLabel),
                    yStart: .value(Tokens.tokensAxisKey, 0),
                    yEnd: .value(Tokens.tokensAxisKey, 0),
                    width: .fixed(Tokens.barWidth)
                )
                .foregroundStyle(theme.borderSubtle)
            } else {
                ForEach(TelemetryNestedBarLayout.layers(for: snapshot.summary.segments)) { layer in
                    RectangleMark(
                        x: .value(Tokens.summaryAxisKey, summaryLabel),
                        yStart: .value(Tokens.tokensAxisKey, 0),
                        yEnd: .value(Tokens.tokensAxisKey, layer.value),
                        width: .fixed(Tokens.barWidth)
                    )
                    .foregroundStyle(layerFillColor(for: layer, turn: nil, colorMap: colorMap))
                    .clipShape(barLayerClipShape())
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

    private func summaryChartOverlay(proxy: ChartProxy) -> some View {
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
                              let layer = TelemetryNestedBarLayout.layerAt(
                                  yValue: yVal,
                                  in: snapshot.summary.segments
                              ) else {
                            clearHover()
                            return
                        }
                        let spaceFrame = geometry.frame(in: .named(Tokens.chartCoordinateSpace))
                        hoveredAnchorX = spaceFrame.minX + location.x
                        hoveredAnchorTopY = spaceFrame.minY + location.y
                        hoveredSegment = hoverPayload(for: layer)
                    case .ended:
                        clearHover()
                    }
                }
                .onTapGesture {
                    if let selectedTurnID = snapshot.selectedTurnID {
                        withAnimation(DSAnimation.micro) {
                            orchestrationStore.toggleTelemetryTurnSelection(selectedTurnID)
                        }
                    }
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

    func barLayerClipShape() -> UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: Tokens.barCornerRadius,
            bottomLeadingRadius: 0,
            bottomTrailingRadius: 0,
            topTrailingRadius: Tokens.barCornerRadius,
            style: .continuous
        )
    }

    func layerFillColor(
        for layer: TelemetryNestedBarLayer,
        turn: TelemetryTurnBarProjection?,
        colorMap: [String: Color]
    ) -> Color {
        switch layer.kind {
        case .total:
            let base = TelemetryChartThemeMapper.totalLayerBaseColor(in: theme)
            let opacity = totalLayerOpacity(for: turn)
            return TelemetryChartThemeMapper.resolvedBarFillColor(base: base, opacity: opacity, in: theme)
        case let .segment(segment):
            let base = TelemetryChartThemeMapper.seriesColor(
                for: segment.seriesKind,
                colorMap: colorMap,
                in: theme
            )
            let opacity = segmentOpacity(for: segment, turn: turn)
            return TelemetryChartThemeMapper.resolvedBarFillColor(base: base, opacity: opacity, in: theme)
        }
    }

    func hoverPayload(for layer: TelemetryNestedBarLayer) -> TelemetrySegmentHoverPayload {
        switch layer.kind {
        case let .total(totalTokens):
            TelemetrySegmentHoverPayload(
                displayName: AppStrings.Telemetry.tooltipTotalTokens(manager: languageManager),
                tokens: totalTokens,
                shareRatio: Tokens.fullShareRatio,
                seriesKind: nil
            )
        case let .segment(segment):
            TelemetrySegmentHoverPayload(
                displayName: segment.displayName,
                tokens: segment.tokens,
                shareRatio: segment.shareRatio,
                seriesKind: segment.seriesKind
            )
        }
    }

    private func isDimmedByTurnSelection(for turn: TelemetryTurnBarProjection?) -> Bool {
        guard let turn, let selectedTurnID = snapshot.selectedTurnID else {
            return false
        }
        return selectedTurnID != turn.turnID
    }

    private func totalLayerOpacity(for turn: TelemetryTurnBarProjection?) -> Double {
        if isDimmedByTurnSelection(for: turn) {
            return Tokens.dimmedOpacity
        }
        guard snapshot.selectedModelKey != nil else {
            return 1.0
        }
        switch snapshot.groupingMode {
        case .byModel:
            return Tokens.dimmedOpacity
        case .byAgent:
            return (turn?.isHighlightedByModelFilter ?? true) ? 1.0 : Tokens.dimmedOpacity
        }
    }

    func segmentOpacity(for segment: TelemetryBarSegment, turn: TelemetryTurnBarProjection?) -> Double {
        if isDimmedByTurnSelection(for: turn) {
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
