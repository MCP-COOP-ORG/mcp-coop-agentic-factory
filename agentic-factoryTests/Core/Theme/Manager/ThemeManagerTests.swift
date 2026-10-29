//
//  ThemeManagerTests.swift
//  agentic-factoryTests
//  Core/Theme/Manager
//  Модульные тесты менеджера тем (ThemeManager)
//
//  Created by Виталий Шпаковский on 29/10/2026.
//

import Testing
import SwiftUI
@testable import MCP_Coop_Agentic_Factory

@Suite("ThemeManager Tests")
@MainActor
struct ThemeManagerTests {

    @Test("Resolves correct palette for system, warmGraphite, and light modes")
    func paletteResolution() {
        let manager = ThemeManager(defaultType: .system)
        #expect(manager.currentType == .system)

        // В режиме .system палитра выбирается на основе системной схемы (Dark / Light)
        let darkSystemPalette = manager.palette(for: .dark)
        #expect(darkSystemPalette.id == AppStrings.themeWarmGraphiteId)
        #expect(darkSystemPalette.displayName == AppStrings.themeWarmGraphiteDisplayName)
        #expect(darkSystemPalette.colorScheme == .dark)

        let lightSystemPalette = manager.palette(for: .light)
        #expect(lightSystemPalette.id == AppStrings.themeLightId)
        #expect(lightSystemPalette.displayName == AppStrings.themeLightTitle)
        #expect(lightSystemPalette.colorScheme == .light)

        // Принудительный режим Warm Graphite игнорирует системную схему
        manager.currentType = .warmGraphite
        #expect(manager.palette(for: .light).id == AppStrings.themeWarmGraphiteId)
        #expect(manager.palette(for: .dark).id == AppStrings.themeWarmGraphiteId)

        // Принудительный режим Light Minimal игнорирует системную схему
        manager.currentType = .light
        #expect(manager.palette(for: .dark).id == AppStrings.themeLightId)
        #expect(manager.palette(for: .light).id == AppStrings.themeLightId)
    }
}
