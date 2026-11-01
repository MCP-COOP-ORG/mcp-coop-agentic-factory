//
//  ThemeManagerTests.swift
//  agentic-factoryTests
//  Core/Theme/Manager
//  Модульные тесты менеджера тем (ThemeManager) и декомпозиции метрик ThemePalette / ThemeDimensions
//
//  Created by Виталий Шпаковский on 29/10/2026.
//

import Testing
import Foundation
import SwiftUI
@testable import MCP_Coop_Agentic_Factory

@Suite("ThemeManager Tests")
@MainActor
struct ThemeManagerTests {

    @Test("Resolves correct palette for system, warmGraphite, and light modes")
    func paletteResolution() {
        let manager = ThemeManager(defaultType: .system, initialSystemColorScheme: .dark)
        #expect(manager.currentType == .system)
        #expect(manager.activePalette.id == ThemeType.warmGraphite.id)

        // В режиме .system палитра выбирается на основе системной схемы (Dark / Light)
        let darkSystemPalette = manager.palette(for: .dark)
        #expect(darkSystemPalette.id == ThemeType.warmGraphite.id)
        #expect(darkSystemPalette.displayName == AppStrings.themeWarmGraphiteDisplayName)
        #expect(darkSystemPalette.colorScheme == .dark)

        let lightSystemPalette = manager.palette(for: .light)
        #expect(lightSystemPalette.id == ThemeType.light.id)
        #expect(lightSystemPalette.displayName == AppStrings.themeLightTitle)
        #expect(lightSystemPalette.colorScheme == .light)

        // Принудительный режим Light Minimal игнорирует системную схему (.dark)
        manager.currentType = .light
        #expect(manager.activePalette.id == ThemeType.light.id)
        #expect(manager.palette(for: .dark).id == ThemeType.light.id)
        #expect(manager.palette(for: .light).id == ThemeType.light.id)

        // Возврат из .light обратно в .system на тёмной системе мгновенно возвращает WarmGraphiteTheme
        manager.currentType = .system
        #expect(manager.activePalette.id == ThemeType.warmGraphite.id)
        #expect(manager.activePalette.colorScheme == .dark)

        // Принудительный режим Warm Graphite игнорирует системную схему (.light)
        manager.systemColorScheme = .light
        manager.currentType = .warmGraphite
        #expect(manager.activePalette.id == ThemeType.warmGraphite.id)
        #expect(manager.palette(for: .light).id == ThemeType.warmGraphite.id)
        #expect(manager.palette(for: .dark).id == ThemeType.warmGraphite.id)
    }

    @Test("Persists and restores selected theme via AppProfileStore")
    func profilePersistence() {
        AppProfileStore.withIsolatedTestStore { _, store in
            let manager = ThemeManager(profileStore: store, initialSystemColorScheme: .dark)
            #expect(manager.currentType == .system)

            manager.currentType = .light
            #expect(store.themeType == .light)

            let restoredManager = ThemeManager(profileStore: store, initialSystemColorScheme: .dark)
            #expect(restoredManager.currentType == .light)
        }
    }

    @Test("Decomposes ThemeDimensions and ThemeTypography into zero-byte facades backed by static domain sub-structs")
    func themeDimensionsZeroByteFacadeAndSubdomains() {
        #expect(MemoryLayout<ThemeDimensions>.size == 0)
        #expect(MemoryLayout<ThemeTypography>.size == 0)

        let palette: any ThemePalette = WarmGraphiteTheme()
        let dimensions = palette.dimensions

        #expect(dimensions.common.dividerThickness == dimensions.dividerThickness)
        #expect(dimensions.sidebar.idealWidth == dimensions.sidebarIdealWidth)
        #expect(dimensions.workspace.agentsPanelWidth == dimensions.workspaceAgentsPanelWidth)
        #expect(dimensions.workspace.topColumnsSpacing == dimensions.workspaceTopColumnsSpacing)
        #expect(dimensions.workspace.topColumnHeaderBottomPadding == dimensions.workspaceTopColumnHeaderBottomPadding)
        #expect(dimensions.prompt.minHeight == dimensions.workspacePromptMinHeight)
        #expect(dimensions.inspector.columnMinWidth == dimensions.inspectorColumnMinWidth)
        #expect(dimensions.settings.minWidth == dimensions.settingsMinWidth)
        #expect(dimensions.preview.sidebarHeight == dimensions.previewSidebarHeight)
    }
}
