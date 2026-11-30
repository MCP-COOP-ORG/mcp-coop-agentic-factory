// ABOUTME: FeatureOrchestration/Telemetry/TelemetryTurnsSplitChartView.swift
// ROLE: Верхняя зона обсерватории — сплит-график Swift Charts по ходам T1..TN (14pt от левого края) и Summary с изоляцией hover.
// BOUNDARIES: Единственный файл с internal import Charts; использует только готовые проекции Domain и DesignSystem.
// CONTEXT: Разделяет Hover (TelemetryChartHoverState читает только оверлей) и Click (выбор хода для аналитики и трассировки).

internal import Charts
import DesignSystem
import Domain
import Observation
import PresentationState
import SwiftUI

/// Изолированное состояние hover-координат сплит-графика: читается исключительно оверлеем
/// `TelemetryMiniHoverTooltipOverlay`.
@Observable
final class TelemetryChartHoverState {
    var hoveredSegment: TelemetrySegmentHoverPayload?
    var hoveredAnchorX: CGFloat?
    var hoveredAnchorTopY: CGFloat?
    var splitContainerWidth: CGFloat = 0

    func update(segment: TelemetrySegmentHoverPayload, anchorX: CGFloat, anchorTopY: CGFloat) {
        if hoveredSegment != segment {
            hoveredSegment = segment
        }
        if hoveredAnchorX != anchorX {
            hoveredAnchorX = anchorX
        }
        if hoveredAnchorTopY != anchorTopY {
            hoveredAnchorTopY = anchorTopY
        }
    }

    func clear() {
        if hoveredSegment != nil {
            hoveredSegment = nil
        }
        if hoveredAnchorX != nil {
            hoveredAnchorX = nil
        }
        if hoveredAnchorTopY != nil {
            hoveredAnchorTopY = nil
        }
    }
}

/// Верхняя зона обсерватории: слева скроллируемый stacked bar от левого края, справа закреплённый Summary.
struct TelemetryTurnsSplitChartView: View {
    enum Tokens {
        static let chartHeight: CGFloat = 138
        static let chartTopPadding: CGFloat = 12
        static let yScaleHeadroomMultiplier: Double = 1.12
        static let barWidth: CGFloat = 14
        static let barSidePadding: CGFloat = 3
        static let barSlotWidth: CGFloat = barWidth + barSidePadding * 2 // 20pt
        static let summaryChartWidth: CGFloat = 86
        static let barCornerRadius: CGFloat = 1.5
        static let fullShareRatio: Double = 1.0
        static let legendDotSize: CGFloat = 7
        static let legendRowHeight: CGFloat = 18
        static let yAxisLabelMinWidth: CGFloat = 38
        static let dimmedOpacity: Double = 0.28
        static let activeRingStroke: CGFloat = 1.5
        static let runningRuleDashLength: CGFloat = 3
        static let runningRuleDash: [CGFloat] = [runningRuleDashLength, runningRuleDashLength]
        static let slotHalfExtent: Double = 0.5
        static let halfMultiplier: CGFloat = 0.5
        static let defaultViewportWidth: CGFloat = 320
        static let miniTooltipClearance: CGFloat = 8
        static let miniTooltipDefaultWidth: CGFloat = 150
        static let miniTooltipDefaultHeight: CGFloat = 26
        static let miniTooltipMinY: CGFloat = -14
        static let tooltipEdgeMargin: CGFloat = 6
        static let plotTrailingAllowance: CGFloat = 48
        static let trailingAnchorID = "telemetry_turns_trailing_anchor"
        nonisolated static let chartCoordinateSpace = "telemetry_split_chart_space"
        static let slotAxisKey = "Slot"
        static let tokensAxisKey = "Tokens"
        static let runningAxisKey = "Running"
        static let summaryAxisKey = "Summary"
    }

    @Environment(\.theme) var theme
    @Environment(OrchestrationStore.self) var orchestrationStore
    @Environment(LanguageManager.self) var injectedLanguageManager: LanguageManager?

    @State var hoverState = TelemetryChartHoverState()
    @State var turnsViewportWidth: CGFloat = Tokens.defaultViewportWidth

    let snapshot: TelemetryObservatorySnapshot

    var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var seriesColorMap: [String: Color] {
        TelemetryChartThemeMapper.seriesColorMap(for: snapshot.legendItems, in: theme)
    }

    var body: some View {
        let colorMap = seriesColorMap
        DSSurfaceCard(padding: DSSpacing.sm) {
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                headerRow
                legendRow(colorMap: colorMap)
                splitChartContent(colorMap: colorMap)
            }
        }
        .onChange(of: orchestrationStore.activeSessionID) { _, _ in
            hoverState.clear()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.telemetryChartZone)
    }

    // MARK: - Header & Grouping Switcher

    private var headerRow: some View {
        HStack(spacing: DSSpacing.sm) {
            Image(systemName: AppSymbols.telemetryChart)
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.accentPrimary)

            Text(AppStrings.Telemetry.observatoryTitle(manager: languageManager))
                .font(DSTypography.sectionTitle)
                .foregroundStyle(theme.textPrimary)

            if snapshot.turns.contains(where: \.isRunning) {
                DSBadge(
                    text: AppStrings.Telemetry.activeTurnBadge(manager: languageManager),
                    tone: .accent,
                    isMonospaced: true
                )
            }

            Spacer(minLength: DSSpacing.sm)

            if let selectedTurnID = snapshot.selectedTurnID {
                Button {
                    withAnimation(DSAnimation.micro) {
                        orchestrationStore.toggleTelemetryTurnSelection(selectedTurnID)
                    }
                } label: {
                    DSButtonLabel(leadingSymbol: AppSymbols.resetOverride)
                }
                .buttonStyle(.ds(.bare(
                    size: .s,
                    behavior: DSButtonBehavior(
                        tooltip: AppStrings.Telemetry.allTurnsButton(manager: languageManager)
                    )
                )))
                .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.telemetryTurnResetButton)
            }

            groupingModeSwitcher
        }
    }

    private var groupingModeBinding: Binding<TelemetryChartGroupingMode> {
        Binding(
            get: { snapshot.groupingMode },
            set: { orchestrationStore.setTelemetryGroupingMode($0) }
        )
    }

    private var groupingModeSwitcher: some View {
        DSSegmentedControl(
            items: [
                DSSegmentItem(
                    id: TelemetryChartGroupingMode.byAgent,
                    title: AppStrings.Telemetry.groupingByAgent(manager: languageManager),
                    systemImage: AppSymbols.telemetryAgents
                ),
                DSSegmentItem(
                    id: TelemetryChartGroupingMode.byModel,
                    title: AppStrings.Telemetry.groupingByModel(manager: languageManager),
                    systemImage: AppSymbols.cpu
                )
            ],
            selection: groupingModeBinding,
            size: .compact,
            accessibilityID: AppAccessibilityIDs.Orchestration.telemetryGroupingPicker
        )
    }

    // MARK: - Legend

    private func legendRow(colorMap: [String: Color]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DSSpacing.md) {
                if snapshot.legendItems.isEmpty {
                    Text(AppStrings.Telemetry.zeroStateHint(manager: languageManager))
                        .font(DSTypography.caption)
                        .foregroundStyle(theme.textMuted)
                } else {
                    ForEach(snapshot.legendItems) { item in
                        HStack(spacing: DSSpacing.xs) {
                            Circle()
                                .fill(TelemetryChartThemeMapper.seriesColor(
                                    for: item.seriesKind,
                                    colorMap: colorMap,
                                    in: theme
                                ))
                                .frame(width: Tokens.legendDotSize, height: Tokens.legendDotSize)
                            Text(item.displayName)
                                .font(DSTypography.caption)
                                .foregroundStyle(theme.textSecondary)
                            Text(AgentTelemetryTokens.formatCompactTokens(item.totalTokens))
                                .font(DSTypography.monoCaption)
                                .foregroundStyle(theme.textMuted)
                        }
                    }
                }
            }
        }
        .frame(height: Tokens.legendRowHeight)
    }

    // MARK: - Split Chart (Turns Left + Summary Right)

    private func splitChartContent(colorMap: [String: Color]) -> some View {
        HStack(alignment: .bottom, spacing: DSSpacing.sm) {
            scrollableTurnsChart(colorMap: colorMap)
                .frame(maxWidth: .infinity)
            TelemetryPinnedSummaryChartView(
                snapshot: snapshot,
                colorMap: colorMap,
                theme: theme,
                languageManager: languageManager,
                hoverState: hoverState
            ) { selectedTurnID in
                withAnimation(DSAnimation.micro) {
                    orchestrationStore.toggleTelemetryTurnSelection(selectedTurnID)
                }
            }
            .equatable()
        }
        .animation(nil, value: snapshot.groupingMode)
        .coordinateSpace(name: Tokens.chartCoordinateSpace)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { newWidth in
            hoverState.splitContainerWidth = newWidth
        }
        .overlay(alignment: .topLeading) {
            TelemetryMiniHoverTooltipOverlay(
                hoverState: hoverState,
                colorMap: colorMap
            )
        }
    }

    private func scrollableTurnsChart(colorMap: [String: Color]) -> some View {
        let contentWidth = max(
            turnsViewportWidth,
            CGFloat(snapshot.turns.count) * Tokens.barSlotWidth + Tokens.plotTrailingAllowance
        )
        return ScrollViewReader { scrollProxy in
            ScrollView(.horizontal, showsIndicators: true) {
                HStack(spacing: 0) {
                    TelemetryTurnsBarChartView(
                        snapshot: snapshot,
                        colorMap: colorMap,
                        chartWidth: contentWidth,
                        theme: theme,
                        languageManager: languageManager,
                        hoverState: hoverState
                    ) { turnID in
                        withAnimation(DSAnimation.micro) {
                            orchestrationStore.toggleTelemetryTurnSelection(turnID)
                        }
                    }
                    .equatable()
                    .frame(width: contentWidth, height: Tokens.chartHeight)
                    Color.clear
                        .frame(width: 1, height: 1)
                        .id(Tokens.trailingAnchorID)
                }
            }
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.width
            } action: { newWidth in
                turnsViewportWidth = max(1, newWidth)
            }
            .onAppear {
                scrollProxy.scrollTo(Tokens.trailingAnchorID, anchor: .trailing)
            }
            .onChange(of: snapshot.turns.count) { _, _ in
                withAnimation(DSAnimation.micro) {
                    scrollProxy.scrollTo(Tokens.trailingAnchorID, anchor: .trailing)
                }
            }
        }
    }
}

/// Изолированный `Equatable` левый график ходов: движение мыши не перестраивает `Chart`.
private struct TelemetryTurnsBarChartView: View, Equatable {
    private typealias Tokens = TelemetryTurnsSplitChartView.Tokens

    let snapshot: TelemetryObservatorySnapshot
    let colorMap: [String: Color]
    let chartWidth: CGFloat
    let theme: ThemePalette
    let languageManager: LanguageManager
    let hoverState: TelemetryChartHoverState
    let onSelectTurn: (UUID) -> Void

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.snapshot == rhs.snapshot &&
            lhs.chartWidth == rhs.chartWidth &&
            lhs.theme.id == rhs.theme.id &&
            lhs.languageManager.resolvedLanguageCode == rhs.languageManager.resolvedLanguageCode
    }

    var body: some View {
        let maxTurnTokens = max(1, snapshot.turns.map(\.totalTokens).max() ?? 1)
        let yMax = Int(ceil(Double(maxTurnTokens) * Tokens.yScaleHeadroomMultiplier))
        let usablePlotWidth = max(Tokens.barSlotWidth, chartWidth - Tokens.plotTrailingAllowance)
        let minVisibleSlots = max(snapshot.turns.count, Int(floor(usablePlotWidth / Tokens.barSlotWidth)))
        let xIndices = snapshot.turns.indices.map(\.self)

        return Chart {
            ForEach(Array(snapshot.turns.enumerated()), id: \.element.id) { idx, turn in
                ForEach(TelemetryNestedBarLayout.layers(for: turn.segments)) { layer in
                    RectangleMark(
                        x: .value(Tokens.slotAxisKey, idx),
                        yStart: .value(Tokens.tokensAxisKey, 0),
                        yEnd: .value(Tokens.tokensAxisKey, layer.value),
                        width: .fixed(Tokens.barWidth)
                    )
                    .foregroundStyle(TelemetryTurnsSplitChartStyle.layerFillColor(
                        for: layer,
                        turn: turn,
                        snapshot: snapshot,
                        colorMap: colorMap,
                        theme: theme
                    ))
                    .clipShape(TelemetryTurnsSplitChartStyle.barLayerClipShape())
                }

                if turn.isRunning {
                    RuleMark(x: .value(Tokens.runningAxisKey, idx))
                        .foregroundStyle(theme.accentPrimary.opacity(DSOpacity.borderTint))
                        .lineStyle(StrokeStyle(lineWidth: Tokens.activeRingStroke, dash: Tokens.runningRuleDash))
                }
            }
        }
        .padding(.top, Tokens.chartTopPadding)
        .chartXScale(domain: -Tokens.slotHalfExtent ... (Double(max(1, minVisibleSlots)) - Tokens.slotHalfExtent))
        .chartYScale(domain: 0 ... yMax)
        .chartYAxis { turnsYAxis }
        .chartXAxis { turnsXAxis(xIndices: xIndices) }
        .chartOverlay { proxy in
            GeometryReader { geometry in
                Rectangle().fill(Color.clear).contentShape(Rectangle()).pointingHandCursor()
                    .onContinuousHover { handleTurnsHover(phase: $0, proxy: proxy, geometry: geometry) }
                    .onTapGesture { handleTurnsTap(at: $0, proxy: proxy, geometry: geometry) }
            }
        }
    }

    @AxisContentBuilder
    private var turnsYAxis: some AxisContent {
        AxisMarks(position: .leading) { value in
            AxisGridLine(stroke: StrokeStyle(lineWidth: DSStroke.subtle))
                .foregroundStyle(theme.borderSubtle.opacity(DSOpacity.borderTint))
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
    private func turnsXAxis(xIndices: [Int]) -> some AxisContent {
        AxisMarks(values: xIndices) { value in
            AxisValueLabel {
                if let idx = value.as(Int.self), snapshot.turns.indices.contains(idx) {
                    let turn = snapshot.turns[idx]
                    let isSelected = turn.turnID == snapshot.selectedTurnID
                    Text(turn.label)
                        .font(DSTypography.monoCaption)
                        .foregroundStyle(isSelected ? theme.accentPrimary : theme.textSecondary)
                }
            }
        }
    }

    private func handleTurnsHover(phase: HoverPhase, proxy: ChartProxy, geometry: GeometryProxy) {
        guard case let .active(location) = phase, let plotFrame = proxy.plotFrame else {
            hoverState.clear()
            return
        }
        let plotOrigin = geometry[plotFrame].origin
        let localX = location.x - plotOrigin.x
        let localY = location.y - plotOrigin.y
        guard let rawIndex = proxy.value(atX: localX, as: Double.self) else {
            hoverState.clear(); return
        }
        let idx = Int(rawIndex.rounded())
        guard snapshot.turns.indices.contains(idx) else {
            hoverState.clear(); return
        }
        let turn = snapshot.turns[idx]
        guard let yVal = proxy.value(atY: localY, as: Double.self),
              let layer = TelemetryNestedBarLayout.layerAt(yValue: yVal, in: turn.segments) else {
            hoverState.clear(); return
        }
        let spaceFrame = geometry.frame(in: .named(Tokens.chartCoordinateSpace))
        hoverState.update(
            segment: TelemetryTurnsSplitChartStyle.hoverPayload(for: layer, languageManager: languageManager),
            anchorX: spaceFrame.minX + location.x,
            anchorTopY: spaceFrame.minY + location.y
        )
    }

    private func handleTurnsTap(at location: CGPoint, proxy: ChartProxy, geometry: GeometryProxy) {
        guard let plotFrame = proxy.plotFrame else { return }
        let plotRect = geometry[plotFrame]
        let localX = location.x - plotRect.origin.x
        guard let rawIndex = proxy.value(atX: localX, as: Double.self) else { return }
        let idx = Int(rawIndex.rounded())
        guard snapshot.turns.indices.contains(idx) else { return }
        onSelectTurn(snapshot.turns[idx].turnID)
    }
}
