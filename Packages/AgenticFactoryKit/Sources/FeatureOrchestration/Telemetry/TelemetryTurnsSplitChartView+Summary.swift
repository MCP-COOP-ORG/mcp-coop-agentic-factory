// ABOUTME: FeatureOrchestration/Telemetry/TelemetryTurnsSplitChartView+Summary.swift
// ROLE: Изолированный Summary-график, оверлей мини-тултипа по курсору и общие стилистические хелперы сплит-графика.
// BOUNDARIES: Чистая SwiftUI-вьюха с локальным internal import Charts; запрещены импорты Engine* и I/O.
// CONTEXT: Выделено из TelemetryTurnsSplitChartView.swift для изоляции hover-оверлея от перерисовки графиков.

internal import Charts
import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Изолированный `Equatable` правый закреплённый график Summary: движение мыши не перестраивает `Chart`.
struct TelemetryPinnedSummaryChartView: View, Equatable {
    private typealias Tokens = TelemetryTurnsSplitChartView.Tokens

    let snapshot: TelemetryObservatorySnapshot
    let colorMap: [String: Color]
    let theme: ThemePalette
    let languageManager: LanguageManager
    let hoverState: TelemetryChartHoverState
    let onSelectTurn: (UUID) -> Void

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.snapshot == rhs.snapshot &&
            lhs.theme.id == rhs.theme.id &&
            lhs.languageManager.resolvedLanguageCode == rhs.languageManager.resolvedLanguageCode
    }

    var body: some View {
        let summaryLabel = AppStrings.Telemetry.summaryLabel(manager: languageManager)
        let summaryYMax = Int(ceil(Double(max(1, snapshot.summary.totalTokens)) * Tokens.yScaleHeadroomMultiplier))
        return summaryBarChart(summaryLabel: summaryLabel)
            .padding(.top, Tokens.chartTopPadding)
            .chartYScale(domain: 0 ... summaryYMax)
            .chartYAxis { summaryYAxis }
            .chartXAxis { summaryXAxis(label: summaryLabel) }
            .frame(width: Tokens.summaryChartWidth, height: Tokens.chartHeight)
            .chartOverlay { proxy in
                summaryChartOverlay(proxy: proxy)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.telemetrySummaryBar)
    }

    private func summaryBarChart(summaryLabel: String) -> some View {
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
                    .foregroundStyle(TelemetryTurnsSplitChartStyle.layerFillColor(
                        for: layer,
                        turn: nil,
                        snapshot: snapshot,
                        colorMap: colorMap,
                        theme: theme
                    ))
                    .clipShape(TelemetryTurnsSplitChartStyle.barLayerClipShape())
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
                            hoverState.clear()
                            return
                        }
                        let plotOrigin = geometry[plotFrame].origin
                        let localY = location.y - plotOrigin.y
                        guard let yVal = proxy.value(atY: localY, as: Double.self),
                              let layer = TelemetryNestedBarLayout.layerAt(
                                  yValue: yVal,
                                  in: snapshot.summary.segments
                              ) else {
                            hoverState.clear()
                            return
                        }
                        let spaceFrame = geometry.frame(in: .named(Tokens.chartCoordinateSpace))
                        hoverState.update(
                            segment: TelemetryTurnsSplitChartStyle.hoverPayload(
                                for: layer,
                                languageManager: languageManager
                            ),
                            anchorX: spaceFrame.minX + location.x,
                            anchorTopY: spaceFrame.minY + location.y
                        )
                    case .ended:
                        hoverState.clear()
                    }
                }
                .onTapGesture {
                    if let selectedTurnID = snapshot.selectedTurnID {
                        onSelectTurn(selectedTurnID)
                    }
                }
        }
    }
}

/// Изолированный оверлей мини-тултипа: единственный читатель `TelemetryChartHoverState`.
struct TelemetryMiniHoverTooltipOverlay: View {
    private typealias Tokens = TelemetryTurnsSplitChartView.Tokens

    let hoverState: TelemetryChartHoverState
    let colorMap: [String: Color]

    @State private var miniTooltipWidth: CGFloat = Tokens.miniTooltipDefaultWidth
    @State private var miniTooltipHeight: CGFloat = Tokens.miniTooltipDefaultHeight

    var body: some View {
        if let hoveredSegment = hoverState.hoveredSegment,
           let anchorX = hoverState.hoveredAnchorX,
           let anchorTopY = hoverState.hoveredAnchorTopY {
            let maxOffsetX = max(
                Tokens.tooltipEdgeMargin,
                hoverState.splitContainerWidth - miniTooltipWidth - Tokens.tooltipEdgeMargin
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
}

/// Общие расчёты цветов, клипов и payload тултипа для левого и правого графиков телеметрии.
enum TelemetryTurnsSplitChartStyle {
    private typealias Tokens = TelemetryTurnsSplitChartView.Tokens

    static func barLayerClipShape() -> UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: Tokens.barCornerRadius,
            bottomLeadingRadius: 0,
            bottomTrailingRadius: 0,
            topTrailingRadius: Tokens.barCornerRadius,
            style: .continuous
        )
    }

    static func layerFillColor(
        for layer: TelemetryNestedBarLayer,
        turn: TelemetryTurnBarProjection?,
        snapshot: TelemetryObservatorySnapshot,
        colorMap: [String: Color],
        theme: ThemePalette
    ) -> Color {
        switch layer.kind {
        case .total:
            let base = TelemetryChartThemeMapper.totalLayerBaseColor(in: theme)
            let opacity = totalLayerOpacity(for: turn, snapshot: snapshot)
            return TelemetryChartThemeMapper.resolvedBarFillColor(base: base, opacity: opacity, in: theme)
        case let .segment(segment):
            let base = TelemetryChartThemeMapper.seriesColor(
                for: segment.seriesKind,
                colorMap: colorMap,
                in: theme
            )
            let opacity = segmentOpacity(for: segment, turn: turn, snapshot: snapshot)
            return TelemetryChartThemeMapper.resolvedBarFillColor(base: base, opacity: opacity, in: theme)
        }
    }

    static func hoverPayload(
        for layer: TelemetryNestedBarLayer,
        languageManager: LanguageManager
    ) -> TelemetrySegmentHoverPayload {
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

    private static func isDimmedByTurnSelection(
        for turn: TelemetryTurnBarProjection?,
        snapshot: TelemetryObservatorySnapshot
    ) -> Bool {
        guard let turn, let selectedTurnID = snapshot.selectedTurnID else {
            return false
        }
        return selectedTurnID != turn.turnID
    }

    private static func totalLayerOpacity(
        for turn: TelemetryTurnBarProjection?,
        snapshot: TelemetryObservatorySnapshot
    ) -> Double {
        if isDimmedByTurnSelection(for: turn, snapshot: snapshot) {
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

    private static func segmentOpacity(
        for segment: TelemetryBarSegment,
        turn: TelemetryTurnBarProjection?,
        snapshot: TelemetryObservatorySnapshot
    ) -> Double {
        if isDimmedByTurnSelection(for: turn, snapshot: snapshot) {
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
}
