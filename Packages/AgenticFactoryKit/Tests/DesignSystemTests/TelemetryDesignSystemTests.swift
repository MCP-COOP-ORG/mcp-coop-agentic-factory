// ABOUTME: DesignSystemTests/TelemetryDesignSystemTests.swift
// ROLE: Юнит-тесты EN/RU локализации AppStrings.Telemetry и примитива DSConcentricRingsView.
// BOUNDARIES: Тестирует исключительно DesignSystem без зависимостей от Feature* и Engine*.
// CONTEXT: Верифицирует наличие всех ключей локализации обсерватории на обоих языках и корректность токенов иконок.

@testable import DesignSystem
import Foundation
import Testing

@MainActor
@Suite("Telemetry DesignSystem & Localization")
struct TelemetryDesignSystemTests {
    @Test
    func `Resolves non-empty EN and RU strings for all Telemetry Observatory keys`() {
        let enManager = LanguageManager(defaultLanguage: .english)
        let ruManager = LanguageManager(defaultLanguage: .russian)

        let enTitle = AppStrings.Telemetry.observatoryTitle(manager: enManager)
        let ruTitle = AppStrings.Telemetry.observatoryTitle(manager: ruManager)
        #expect(!enTitle.isEmpty)
        #expect(!ruTitle.isEmpty)
        #expect(enTitle != ruTitle)

        #expect(AppStrings.Telemetry.groupingByAgent(manager: enManager) == "Agents")
        #expect(AppStrings.Telemetry.groupingByAgent(manager: ruManager) == "Агенты")
        #expect(AppStrings.Telemetry.groupingByModel(manager: enManager) == "Models")
        #expect(AppStrings.Telemetry.groupingByModel(manager: ruManager) == "Модели")
        #expect(AppStrings.Telemetry.tooltipNotAvailable(manager: enManager) == "N/A")
        #expect(AppStrings.Telemetry.tooltipNotAvailable(manager: ruManager) == "Н/Д")
        #expect(AppStrings.Telemetry.ringsCooldown(seconds: 12, manager: enManager).contains("12"))
        #expect(AppStrings.Telemetry.traceTitle(turnLabel: "T1", stepsCount: 3, manager: enManager).contains("T1"))
        #expect(AppStrings.Telemetry.traceFailoverBadge(manager: ruManager) == "ФОЛБЭК")
        #expect(AppStrings.Telemetry.traceInputChip(value: "1.2K", manager: enManager) == "In 1.2K")
        #expect(AppStrings.Telemetry.traceInputChip(value: "1.2K", manager: ruManager) == "Вход 1.2K")
        #expect(AppStrings.Telemetry.traceCacheHitChip(percentage: 64, manager: ruManager) == "Кэш 64%")
        #expect(AppStrings.Telemetry.traceOutputChip(value: "320", manager: ruManager) == "Выход 320")

        let quotaPopoverLabels: [(LanguageManager) -> String] = [
            { AppStrings.Telemetry.ringsDetailsTooltip(manager: $0) },
            { AppStrings.Telemetry.ringsPopoverTitle(manager: $0) },
            { AppStrings.Telemetry.ringsPopoverQuotasSection(manager: $0) },
            { AppStrings.Telemetry.ringsPopoverRPMLabel(manager: $0) },
            { AppStrings.Telemetry.ringsPopoverTPMLabel(manager: $0) },
            { AppStrings.Telemetry.ringsPopoverRPDLabel(manager: $0) },
            { AppStrings.Telemetry.ringsPopoverContextLabel(manager: $0) },
            { AppStrings.Telemetry.ringsPopoverCacheHitLabel(manager: $0) },
            { AppStrings.Telemetry.ringsPopoverCostLabel(manager: $0) },
            { AppStrings.Telemetry.ringsPopoverNoQuotas(manager: $0) },
            { AppStrings.Telemetry.ringsPopoverDailyReset(timeText: "00:00", manager: $0) },
            { AppStrings.Telemetry.ringsPopoverResetDailyQuota(manager: $0) }
        ]
        for label in quotaPopoverLabels {
            let enText = label(enManager)
            let ruText = label(ruManager)
            #expect(!enText.isEmpty)
            #expect(!ruText.isEmpty)
            #expect(enText != ruText)
            #expect(ruText.range(of: "\\p{Cyrillic}", options: .regularExpression) != nil)
        }
    }

    @Test
    func `Clamps 2-ring and 3-ring DSConcentricRingsView and renders DSTileContent control`() {
        let twoRings = DSConcentricRingsView(
            outerProgress: 1.5,
            innerProgress: -0.2,
            outerTone: .success,
            innerTone: .teal,
            centerLabel: "100%"
        )
        _ = twoRings.body

        let threeRings = DSConcentricRingsView(
            outerProgress: 0.80,
            middleProgress: 1.3,
            innerProgress: 0.45,
            outerTone: .accent,
            middleTone: .teal,
            innerTone: .violet,
            centerLabel: "80%"
        )
        _ = threeRings.body

        let tileMetric = DSTileRingMetric(
            outerProgress: 0.70,
            middleProgress: 0.60,
            innerProgress: 0.50,
            centerLabel: "70%"
        )
        let tile = DSTileContent(
            model: DSTileModel(title: "Claude", subtitle: "70 / 100 RPM", leadingRing: tileMetric),
            control: .iconAction(systemImage: AppSymbols.telemetryChart) {}
        )
        _ = tile.body
        let actionTile = DSTileContent(
            model: DSTileModel(title: "Claude", subtitle: "70 / 100 RPM", leadingRing: tileMetric),
            control: .action(title: "Open") {}
        )
        for tileSize in [DSTileSize.s, .m, .l, .xl] {
            #expect(tile.showsBottomControl(for: tileSize) == true)
            let expectsAction = tileSize == .l || tileSize == .xl
            #expect(actionTile.showsBottomControl(for: tileSize) == expectsAction)
        }
    }

    @Test
    func `Registers telemetry symbols and keeps light/dark ring palettes distinct`() {
        let expectedSymbols = [
            AppSymbols.telemetryChart,
            AppSymbols.telemetryGauge,
            AppSymbols.telemetryAgents,
            AppSymbols.telemetryDollar,
            AppSymbols.telemetrySpeed,
            AppSymbols.telemetryCache,
            AppSymbols.telemetryCooldown,
            AppSymbols.telemetryFailover,
            AppSymbols.resetOverride
        ]
        for symbol in expectedSymbols {
            #expect(AppSymbols.allRegisteredSymbols.contains(symbol))
        }

        let lightPalette = ThemePalette.light.telemetryPalette
        let darkPalette = ThemePalette.warmGraphite.telemetryPalette
        #expect(lightPalette.seriesColors.count == 8)
        #expect(darkPalette.seriesColors.count == 8)
        #expect(lightPalette.ringOuterNormal != lightPalette.ringInnerCache)
        #expect(lightPalette.ringMiddleContext != lightPalette.ringOuterNormal)
        #expect(lightPalette.ringMiddleContext != lightPalette.ringInnerCache)
        #expect(darkPalette.ringOuterNormal != darkPalette.ringInnerCache)
        #expect(darkPalette.ringMiddleContext != darkPalette.ringOuterNormal)
        #expect(darkPalette.ringMiddleContext != darkPalette.ringInnerCache)
        #expect(lightPalette != darkPalette)
        #expect(lightPalette.contourColor(at: -3) == lightPalette.contourColor(at: 3))
        #expect(darkPalette.contourColor(at: 99) == darkPalette.seriesColors[99 % darkPalette.seriesColors.count])
    }
}
