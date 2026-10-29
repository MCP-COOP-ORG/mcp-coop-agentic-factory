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
        #expect(darkSystemPalette.id == ThemeType.warmGraphite.id)
        #expect(darkSystemPalette.displayName == AppStrings.themeWarmGraphiteDisplayName)
        #expect(darkSystemPalette.colorScheme == .dark)

        let lightSystemPalette = manager.palette(for: .light)
        #expect(lightSystemPalette.id == ThemeType.light.id)
        #expect(lightSystemPalette.displayName == AppStrings.themeLightTitle)
        #expect(lightSystemPalette.colorScheme == .light)

        // Принудительный режим Warm Graphite игнорирует системную схему
        manager.currentType = .warmGraphite
        #expect(manager.palette(for: .light).id == ThemeType.warmGraphite.id)
        #expect(manager.palette(for: .dark).id == ThemeType.warmGraphite.id)

        // Принудительный режим Light Minimal игнорирует системную схему
        manager.currentType = .light
        #expect(manager.palette(for: .dark).id == ThemeType.light.id)
        #expect(manager.palette(for: .light).id == ThemeType.light.id)
    }
}
