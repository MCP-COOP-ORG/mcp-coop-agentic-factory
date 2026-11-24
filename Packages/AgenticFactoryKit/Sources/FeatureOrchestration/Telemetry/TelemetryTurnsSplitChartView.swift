// ABOUTME: FeatureOrchestration/Telemetry/TelemetryTurnsSplitChartView.swift
// ROLE: Верхняя зона обсерватории — сплит-график Swift Charts по ходам T1..TN (14pt от левого края) и Summary.
// BOUNDARIES: Единственный файл с internal import Charts; использует только готовые проекции Domain и DesignSystem.
// CONTEXT: Разделяет Hover (мини-тултип сегмента сверху) и Click (паспорт хода в DSPopoverContainer сбоку от столбика).

internal import Charts
import DesignSystem
import Domain
import PresentationState
import SwiftUI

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
        static let barCornerRadius: CGFloat = 3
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
        static let trailingEdgePopoverThreshold: CGFloat = 320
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

    @State var hoveredSegment: TelemetrySegmentHoverPayload?
    @State var hoveredAnchorX: CGFloat?
    @State var hoveredAnchorTopY: CGFloat?
    @State var miniTooltipWidth: CGFloat = Tokens.miniTooltipDefaultWidth
    @State var miniTooltipHeight: CGFloat = Tokens.miniTooltipDefaultHeight
    @State var splitContainerWidth: CGFloat = 0
    @State var turnsViewportWidth: CGFloat = Tokens.defaultViewportWidth
    @State private var hoveredModeButton: TelemetryChartGroupingMode?

    @State private var clickedTurnPopover: TelemetryTurnBarProjection?
    @State private var clickedTurnAnchorRect: CGRect = .zero
    @State var isSummaryPopoverPresented = false
    @State var summaryAnchorRect: CGRect = .zero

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
            hoveredSegment = nil
            clickedTurnPopover = nil
            isSummaryPopoverPresented = false
        }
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

            if let selectedModelKey = snapshot.selectedModelKey {
                Button {
                    orchestrationStore.toggleTelemetryModelFilter(selectedModelKey)
                } label: {
                    DSButtonLabel(leadingSymbol: AppSymbols.discardCircle)
                }
                .buttonStyle(.ds(.bare(
                    tone: .accent,
                    size: .s,
                    behavior: DSButtonBehavior(
                        isActive: true,
                        tooltip: AppStrings.Telemetry.clearFilterButton(manager: languageManager)
                    )
                )))
            }

            groupingModeSwitcher
        }
    }

    private var groupingModeSwitcher: some View {
        HStack(spacing: DSSpacing.xxs) {
            groupingButton(
                mode: .byAgent,
                title: AppStrings.Telemetry.groupingByAgent(manager: languageManager),
                systemImage: AppSymbols.telemetryAgents
            )
            groupingButton(
                mode: .byModel,
                title: AppStrings.Telemetry.groupingByModel(manager: languageManager),
                systemImage: AppSymbols.cpu
            )
        }
        .padding(DSSpacing.xxs)
        .background(RoundedRectangle(cornerRadius: DSRadius.sm, style: .continuous).fill(theme.surfaceInput))
        .overlay(RoundedRectangle(cornerRadius: DSRadius.sm, style: .continuous).strokeBorder(
            theme.borderSubtle,
            lineWidth: DSStroke.subtle
        ))
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.telemetryGroupingPicker)
    }

    private func groupingButton(mode: TelemetryChartGroupingMode, title: String, systemImage: String) -> some View {
        let isSelected = snapshot.groupingMode == mode
        let isHovered = hoveredModeButton == mode
        return Button {
            orchestrationStore.setTelemetryGroupingMode(mode)
        } label: {
            HStack(spacing: DSSpacing.xs) {
                Image(systemName: systemImage).font(DSTypography.captionMedium)
                Text(title).font(DSTypography.caption)
            }
            .foregroundStyle(isSelected ? theme.accentPrimary : (isHovered ? theme.textPrimary : theme.textSecondary))
            .padding(.horizontal, DSSpacing.sm)
            .padding(.vertical, DSSpacing.xs)
            .background(RoundedRectangle(cornerRadius: DSRadius.xs, style: .continuous).fill(
                isSelected ? theme.accentPrimary
                    .opacity(DSOpacity.tintSubtle) : (isHovered ? theme.surfaceHover : Color.clear)
            ))
            .overlay(RoundedRectangle(cornerRadius: DSRadius.xs, style: .continuous).strokeBorder(
                isSelected ? theme.accentPrimary.opacity(DSOpacity.borderTint) : Color.clear, lineWidth: DSStroke.subtle
            ))
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .pointingHandCursor()
        .onHover { hovering in
            hoveredModeButton = hovering ? mode : (hoveredModeButton == mode ? nil : hoveredModeButton)
        }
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
            pinnedSummaryChart(colorMap: colorMap)
        }
        .animation(nil, value: snapshot.groupingMode)
        .coordinateSpace(name: Tokens.chartCoordinateSpace)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { newWidth in
            splitContainerWidth = newWidth
        }
        .overlay(alignment: .topLeading) {
            miniHoverTooltipOverlay(colorMap: colorMap)
        }
        .popover(
            item: $clickedTurnPopover,
            attachmentAnchor: .rect(.rect(clickedTurnAnchorRect)),
            arrowEdge: clickedTurnAnchorRect
                .maxX > (splitContainerWidth - Tokens.trailingEdgePopoverThreshold) ? .trailing : .leading
        ) { turn in
            TelemetryTurnHoverTooltipView(payload: .from(turn: turn), colorMap: colorMap)
        }
        .popover(
            isPresented: $isSummaryPopoverPresented,
            attachmentAnchor: .rect(.rect(summaryAnchorRect)),
            arrowEdge: .trailing
        ) {
            TelemetryTurnHoverTooltipView(
                payload: .from(
                    summary: snapshot.summary,
                    title: AppStrings.Telemetry.summaryLabel(manager: languageManager)
                ),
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
                    turnsChartView(colorMap: colorMap, chartWidth: contentWidth)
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

    private func turnsChartView(colorMap: [String: Color], chartWidth: CGFloat) -> some View {
        let maxTurnTokens = max(1, snapshot.turns.map(\.totalTokens).max() ?? 1)
        let yMax = Int(ceil(Double(maxTurnTokens) * Tokens.yScaleHeadroomMultiplier))
        let usablePlotWidth = max(Tokens.barSlotWidth, chartWidth - Tokens.plotTrailingAllowance)
        let minVisibleSlots = max(snapshot.turns.count, Int(floor(usablePlotWidth / Tokens.barSlotWidth)))
        let xIndices = snapshot.turns.indices.map(\.self)

        return turnsBarChart(colorMap: colorMap)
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

    private func turnsBarChart(colorMap: [String: Color]) -> some View {
        Chart {
            ForEach(Array(snapshot.turns.enumerated()), id: \.element.id) { idx, turn in
                ForEach(turn.segments) { segment in
                    let opacity = segmentOpacity(for: segment, turn: turn)
                    let color = TelemetryChartThemeMapper.seriesColor(
                        for: segment.seriesKind,
                        colorMap: colorMap,
                        in: theme
                    )

                    BarMark(
                        x: .value(Tokens.slotAxisKey, idx),
                        y: .value(Tokens.tokensAxisKey, segment.tokens),
                        width: .fixed(Tokens.barWidth)
                    )
                    .foregroundStyle(color.opacity(opacity))
                    .clipShape(.rect(cornerRadius: Tokens.barCornerRadius))
                }

                if turn.isRunning {
                    RuleMark(x: .value(Tokens.runningAxisKey, idx))
                        .foregroundStyle(theme.accentPrimary.opacity(DSOpacity.borderTint))
                        .lineStyle(StrokeStyle(lineWidth: Tokens.activeRingStroke, dash: Tokens.runningRuleDash))
                }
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
            clearHover()
            return
        }
        let plotOrigin = geometry[plotFrame].origin
        let localX = location.x - plotOrigin.x
        let localY = location.y - plotOrigin.y
        guard let rawIndex = proxy.value(atX: localX, as: Double.self) else {
            clearHover(); return
        }
        let idx = Int(rawIndex.rounded())
        guard snapshot.turns.indices.contains(idx) else {
            clearHover(); return
        }
        let turn = snapshot.turns[idx]
        guard let yVal = proxy.value(atY: localY, as: Double.self),
              let segment = segmentAt(yValue: yVal, in: turn.segments) else {
            clearHover(); return
        }
        let spaceFrame = geometry.frame(in: .named(Tokens.chartCoordinateSpace))
        hoveredAnchorX = spaceFrame.minX + location.x
        hoveredAnchorTopY = spaceFrame.minY + location.y
        hoveredSegment = TelemetrySegmentHoverPayload(segment: segment)
    }

    private func handleTurnsTap(at location: CGPoint, proxy: ChartProxy, geometry: GeometryProxy) {
        guard let plotFrame = proxy.plotFrame else { return }
        let plotRect = geometry[plotFrame]
        let localX = location.x - plotRect.origin.x
        guard let rawIndex = proxy.value(atX: localX, as: Double.self) else { return }
        let idx = Int(rawIndex.rounded())
        guard snapshot.turns.indices.contains(idx) else { return }

        let turn = snapshot.turns[idx]
        let barPlotX = proxy.position(forX: idx) ?? localX
        let spaceFrame = geometry.frame(in: .named(Tokens.chartCoordinateSpace))
        let anchorX = spaceFrame.minX + plotRect.origin.x + barPlotX
        clickedTurnAnchorRect = CGRect(
            x: anchorX - Tokens.barWidth * Tokens.halfMultiplier,
            y: plotRect.minY,
            width: Tokens.barWidth,
            height: plotRect.height
        )
        clickedTurnPopover = turn
        withAnimation(DSAnimation.micro) {
            orchestrationStore.toggleTelemetryTurnSelection(turn.turnID)
        }
    }
}
