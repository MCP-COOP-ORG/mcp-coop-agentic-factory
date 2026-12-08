// ABOUTME: FeaturesTests/TelemetryChartThemeMapperTests.swift
// ROLE: Юнит-тесты детерминированного маппера цветов серий, порогов колец и форматирования стоимости в Telemetry.
// BOUNDARIES: Тестирует исключительно TelemetryChartThemeMapper в @MainActor-изоляции без окон AppKit.
// CONTEXT: Верифицирует стабильность цветов серий ThemePalette, пороги healthy/warning/critical и честный N/A.

@testable import DesignSystem
import Domain
@testable import FeatureOrchestration
import Foundation
import PresentationState
import Testing

@MainActor
@Suite("TelemetryChartThemeMapper")
struct TelemetryChartThemeMapperTests {
    @Test
    func `Maps ring health thresholds and module tones deterministically`() {
        #expect(TelemetryRingHealthState.from(remainingRatio: 0.75) == .healthy)
        #expect(TelemetryRingHealthState.from(remainingRatio: 0.30) == .warning)
        #expect(TelemetryRingHealthState.from(remainingRatio: 0.15) == .warning)
        #expect(TelemetryRingHealthState.from(remainingRatio: 0.10) == .critical)
        #expect(TelemetryRingHealthState.from(remainingRatio: 0.02) == .critical)

        #expect(TelemetryChartThemeMapper.ringTone(for: .healthy) == .success)
        #expect(TelemetryChartThemeMapper.ringTone(for: .warning) == .warning)
        #expect(TelemetryChartThemeMapper.ringTone(for: .critical) == .danger)

        #expect(TelemetryChartThemeMapper.moduleTone(for: .thinking) == .violet)
        #expect(TelemetryChartThemeMapper.moduleTone(for: .decision) == .accent)
        #expect(TelemetryChartThemeMapper.moduleTone(for: .execution) == .teal)

        #expect(TelemetryChartThemeMapper.ringMiddleTone(for: .healthy) == .teal)
        #expect(TelemetryChartThemeMapper.ringMiddleTone(for: .warning) == .warning)
        #expect(TelemetryChartThemeMapper.ringMiddleTone(for: .critical) == .danger)

        let theme = ThemePalette.warmGraphite
        #expect(TelemetryChartThemeMapper.ringMiddleColor(for: .healthy, in: theme) == theme.telemetryPalette
            .ringMiddleContext)
        #expect(TelemetryChartThemeMapper.quotaBarColor(for: .healthy, in: theme) == theme.telemetryPalette
            .savingsAccent)
        #expect(TelemetryChartThemeMapper.quotaBarColor(for: .warning, in: theme) == theme.telemetryPalette
            .ringOuterWarning)
        #expect(TelemetryChartThemeMapper.quotaBarColor(for: .critical, in: theme) == theme.telemetryPalette
            .ringOuterCritical)
        #expect(TelemetryChartThemeMapper.formatUTCHourMinute(Date(timeIntervalSince1970: 0)) == "00:00")
        #expect(TelemetryChartThemeMapper
            .formatUTCHourMinute(Date(timeIntervalSince1970: 9 * 3600 + 5 * 60)) == "09:05")
        #expect(TelemetryChartThemeMapper
            .formatUTCHourMinute(Date(timeIntervalSince1970: 23 * 3600 + 59 * 60)) == "23:59")
    }

    @Test
    func `Produces deterministic series colors from ThemePalette and honest N/A cost formatting`() {
        let theme = ThemePalette.warmGraphite
        let coordinatorColor = TelemetryChartThemeMapper.seriesColor(for: .agent(.defaultRoot), in: theme)
        #expect(coordinatorColor == theme.accentPrimary)

        let modelColorA = TelemetryChartThemeMapper.seriesColor(
            for: .model(modelKey: "openai::gpt-4o", providerKind: "OpenAI"),
            in: theme
        )
        let modelColorB = TelemetryChartThemeMapper.seriesColor(
            for: .model(modelKey: "openai::gpt-4o", providerKind: "OpenAI"),
            in: theme
        )
        #expect(modelColorA == modelColorB)

        // Два близких имени моделей (например, Gemini 3.1 и Gemini 3.5) в одном графике получают разные цвета
        let legend: [TelemetryLegendItem] = [
            TelemetryLegendItem(
                seriesKey: "openrouter::google/gemini-3.1-flash-lite",
                seriesKind: .model(modelKey: "openrouter::google/gemini-3.1-flash-lite", providerKind: "OpenRouter"),
                displayName: "Gemini 3.1 Flash-Lite",
                totalTokens: 2000
            ),
            TelemetryLegendItem(
                seriesKey: "openrouter::google/gemini-3.5-flash-lite",
                seriesKind: .model(modelKey: "openrouter::google/gemini-3.5-flash-lite", providerKind: "OpenRouter"),
                displayName: "Gemini 3.5 Flash-Lite",
                totalTokens: 1500
            )
        ]
        let colorMap = TelemetryChartThemeMapper.seriesColorMap(for: legend, in: theme)
        let color31 = TelemetryChartThemeMapper.seriesColor(for: legend[0].seriesKind, colorMap: colorMap, in: theme)
        let color35 = TelemetryChartThemeMapper.seriesColor(for: legend[1].seriesKind, colorMap: colorMap, in: theme)
        #expect(color31 != color35)

        let enManager = LanguageManager(defaultLanguage: .english)

        #expect(TelemetryChartThemeMapper.formatCost(nil, manager: enManager) == "N/A")
        #expect(TelemetryChartThemeMapper.formatCost(0, manager: enManager) == "$0.00")
        #expect(TelemetryChartThemeMapper.formatCost(0.0025, manager: enManager) == "$0.0025")
        #expect(TelemetryChartThemeMapper.formatCost(1.25, manager: enManager) == "$1.25")
    }

    @Test
    func `Builds N plus 1 nested bar layers at real Y values and resolves hover hit-testing`() {
        let singleSegment = [
            TelemetryBarSegment(
                seriesKey: "coordinator-1",
                seriesKind: .agent(.defaultRoot),
                displayName: "Coordinator",
                tokens: 10000,
                shareRatio: 1.0,
                estimatedCostUSD: nil
            )
        ]
        let singleLayers = TelemetryNestedBarLayout.layers(for: singleSegment)
        #expect(singleLayers.count == 1)
        #expect(singleLayers[0].value == 10000)

        let twoSegments: [TelemetryBarSegment] = [
            TelemetryBarSegment(
                seriesKey: "browser-1",
                seriesKind: .agent(AgentInstanceID(roleSlug: "browser")),
                displayName: "Browser #1",
                tokens: 3000,
                shareRatio: 0.3,
                estimatedCostUSD: nil
            ),
            TelemetryBarSegment(
                seriesKey: "coordinator-1",
                seriesKind: .agent(.defaultRoot),
                displayName: "Coordinator",
                tokens: 7000,
                shareRatio: 0.7,
                estimatedCostUSD: nil
            ),
            TelemetryBarSegment(
                seriesKey: "ZERO",
                seriesKind: .agent(AgentInstanceID(roleSlug: "reviewer")),
                displayName: "Reviewer #1",
                tokens: 0,
                shareRatio: 0,
                estimatedCostUSD: nil
            )
        ]

        let twoLayers = TelemetryNestedBarLayout.layers(for: twoSegments)
        #expect(twoLayers.count == 3)
        #expect(twoLayers[0].kind == .total(totalTokens: 10000))
        #expect(twoLayers.map(\.value) == [10000, 7000, 3000])

        #expect(TelemetryNestedBarLayout.layerAt(yValue: -1, in: twoSegments) == nil)
        #expect(TelemetryNestedBarLayout.layerAt(yValue: 1500, in: twoSegments)?.id == "browser-1")
        #expect(TelemetryNestedBarLayout.layerAt(yValue: 5000, in: twoSegments)?.id == "coordinator-1")
        #expect(TelemetryNestedBarLayout.layerAt(yValue: 8500, in: twoSegments)?.kind == .total(totalTokens: 10000))
        #expect(TelemetryNestedBarLayout.layerAt(yValue: 10001, in: twoSegments) == nil)
    }

    @Test
    func `Builds four overlapping layers from zero for three segments`() {
        let threeSegments: [TelemetryBarSegment] = [
            TelemetryBarSegment(
                seriesKey: "implementer-1",
                seriesKind: .agent(AgentInstanceID(roleSlug: "implementer")),
                displayName: "Implementer #1",
                tokens: 1000,
                shareRatio: 0.1,
                estimatedCostUSD: nil
            ),
            TelemetryBarSegment(
                seriesKey: "coordinator-1",
                seriesKind: .agent(.defaultRoot),
                displayName: "Coordinator",
                tokens: 6000,
                shareRatio: 0.6,
                estimatedCostUSD: nil
            ),
            TelemetryBarSegment(
                seriesKey: "explorer-1",
                seriesKind: .agent(AgentInstanceID(roleSlug: "explorer")),
                displayName: "Explorer #1",
                tokens: 3000,
                shareRatio: 0.3,
                estimatedCostUSD: nil
            )
        ]

        let layers = TelemetryNestedBarLayout.layers(for: threeSegments)
        #expect(layers.count == 4)
        #expect(layers.map(\.value) == [10000, 6000, 3000, 1000])
        #expect(TelemetryNestedBarLayout.layerAt(yValue: 500, in: threeSegments)?.id == "implementer-1")
        #expect(TelemetryNestedBarLayout.layerAt(yValue: 2000, in: threeSegments)?.id == "explorer-1")
        #expect(TelemetryNestedBarLayout.layerAt(yValue: 4500, in: threeSegments)?.id == "coordinator-1")
        #expect(TelemetryNestedBarLayout.layerAt(yValue: 8000, in: threeSegments)?.kind == .total(totalTokens: 10000))
    }
}
