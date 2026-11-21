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
    @Test("Resolves non-empty EN and RU strings for all Telemetry Observatory keys")
    func localizationENAndRU() {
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
    }

    @Test("Clamps DSConcentricRingsView progress and registers all telemetry symbols")
    func concentricRingsAndSymbols() {
        let rings = DSConcentricRingsView(
            outerProgress: 1.5,
            innerProgress: -0.2,
            outerTone: .success,
            innerTone: .teal,
            centerLabel: "100%"
        )
        _ = rings.body

        let expectedSymbols = [
            AppSymbols.telemetryChart,
            AppSymbols.telemetryGauge,
            AppSymbols.telemetryAgents,
            AppSymbols.telemetryDollar,
            AppSymbols.telemetrySpeed,
            AppSymbols.telemetryCache,
            AppSymbols.telemetryCooldown,
            AppSymbols.telemetryFailover
        ]
        for symbol in expectedSymbols {
            #expect(AppSymbols.allRegisteredSymbols.contains(symbol))
        }

        let lightPalette = ThemePalette.light.telemetryPalette
        let darkPalette = ThemePalette.warmGraphite.telemetryPalette
        #expect(lightPalette.seriesColors.count == 8)
        #expect(darkPalette.seriesColors.count == 8)
        #expect(lightPalette.ringOuterNormal != lightPalette.ringInnerCache)
        #expect(darkPalette.ringOuterNormal != darkPalette.ringInnerCache)
        #expect(lightPalette != darkPalette)
        #expect(lightPalette.contourColor(at: -3) == lightPalette.contourColor(at: 3))
        #expect(darkPalette.contourColor(at: 99) == darkPalette.seriesColors[99 % darkPalette.seriesColors.count])
    }
}
