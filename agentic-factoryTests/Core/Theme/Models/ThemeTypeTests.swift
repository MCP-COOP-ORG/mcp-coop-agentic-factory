//
//  ThemeTypeTests.swift
//  agentic-factoryTests
//  Core/Theme/Models
//  Модульные тесты перечисления режимов темы (ThemeType)
//
//  Created by Виталий Шпаковский on 29/10/2026.
//

import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("ThemeType Tests")
@MainActor
struct ThemeTypeTests {

    @Test("Provides expected identifiers, titles, symbols, and accessibility IDs")
    func identifiersTitlesAndSymbols() {
        #expect(ThemeType.allCases.count == 3)
        #expect(ThemeType.pickerOrder == [.system, .light, .warmGraphite])

        #expect(ThemeType.system.id == ThemeType.system.rawValue)
        #expect(ThemeType.system.title == AppStrings.themeSystemTitle)
        #expect(ThemeType.system.symbolName == AppSymbols.themeSystem)
        #expect(ThemeType.system.accessibilityID == AppAccessibilityIDs.settingsThemeSystemButton)

        #expect(ThemeType.warmGraphite.id == ThemeType.warmGraphite.rawValue)
        #expect(ThemeType.warmGraphite.title == AppStrings.themeWarmGraphiteTitle)
        #expect(ThemeType.warmGraphite.symbolName == AppSymbols.themeDark)
        #expect(ThemeType.warmGraphite.accessibilityID == AppAccessibilityIDs.settingsThemeWarmGraphiteButton)

        #expect(ThemeType.light.id == ThemeType.light.rawValue)
        #expect(ThemeType.light.title == AppStrings.themeLightTitle)
        #expect(ThemeType.light.symbolName == AppSymbols.themeLight)
        #expect(ThemeType.light.accessibilityID == AppAccessibilityIDs.settingsThemeLightButton)
    }
}
