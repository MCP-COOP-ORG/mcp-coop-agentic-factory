//
//  WorkspaceViewModelTests.swift
//  agentic-factoryTests
//  Features/Workspace/ViewModels
//  Модульные тесты WorkspaceViewModel: постоянный заголовок Workspace, переключатель вкладок (Pipeline / Harness / Context), сплит 70%/30% и 30%/70%
//

import CoreGraphics
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("WorkspaceViewModel Tests", .serialized)
@MainActor
struct WorkspaceViewModelTests {

    @Test("Returns persistent localized Workspace title across English and Russian locales")
    func persistentWorkspaceTitle() {
        let languageManager = LanguageManager.shared
        let previousLanguage = languageManager.currentLanguage
        defer { languageManager.currentLanguage = previousLanguage }

        let viewModel = WorkspaceViewModel()

        languageManager.currentLanguage = .english
        #expect(viewModel.title == "Workspace")

        languageManager.currentLanguage = .russian
        #expect(viewModel.title == "Рабочая область")
    }

    @Test("Initializes with Pipeline, Harness, Context tabs, icons, and defaults to Pipeline")
    func defaultTabsAndInitialSelection() {
        let viewModel = WorkspaceViewModel()

        #expect(viewModel.availableTabs == [.pipeline, .harness, .context])
        #expect(viewModel.selectedTab == .pipeline)
        #expect(WorkspaceTopTab.pipeline.title == "Pipeline")
        #expect(WorkspaceTopTab.harness.title == "Harness")
        #expect(WorkspaceTopTab.context.title == "Context")
        #expect(WorkspaceTopTab.pipeline.systemImage == AppSymbols.tabPipeline)
        #expect(WorkspaceTopTab.harness.systemImage == AppSymbols.tabHarness)
        #expect(WorkspaceTopTab.context.systemImage == AppSymbols.tabContext)
        #expect(WorkspaceTopTab.pipeline.accessibilityID == AppAccessibilityIDs.workspaceTabPipeline)
        #expect(WorkspaceTopTab.harness.accessibilityID == AppAccessibilityIDs.workspaceTabHarness)
        #expect(WorkspaceTopTab.context.accessibilityID == AppAccessibilityIDs.workspaceTabContext)
    }

    @Test("Switches selected tab and triggers onTabSelected callback only when tab changes")
    func tabSelectionAndCallback() {
        var callbackHistory: [WorkspaceTopTab] = []
        let viewModel = WorkspaceViewModel { selectedTab in
            callbackHistory.append(selectedTab)
        }

        // Повторный выбор текущей вкладки (.pipeline) не должен вызывать колбэк
        viewModel.selectTab(.pipeline)
        #expect(viewModel.selectedTab == .pipeline)
        #expect(callbackHistory.isEmpty)

        // Переключение на .harness и .context обновляет состояние и вызывает колбэк
        viewModel.selectTab(.harness)
        #expect(viewModel.selectedTab == .harness)
        #expect(callbackHistory == [.harness])

        viewModel.selectTab(.context)
        #expect(viewModel.selectedTab == .context)
        #expect(callbackHistory == [.harness, .context])
    }

    @Test("Reconfigures available tabs and falls back to first available tab when active tab is removed")
    func configureAvailableTabs() {
        var callbackHistory: [WorkspaceTopTab] = []
        let viewModel = WorkspaceViewModel(initialTab: .context) { selectedTab in
            callbackHistory.append(selectedTab)
        }

        #expect(viewModel.selectedTab == .context)

        // Если выбранная вкладка отсутствует в новом наборе, сбрасывается на первую и вызывает колбэк
        viewModel.configureTabs([.pipeline, .harness])
        #expect(viewModel.availableTabs == [.pipeline, .harness])
        #expect(viewModel.selectedTab == .pipeline)
        #expect(callbackHistory == [.pipeline])

        // Выбор вкладки вне availableTabs игнорируется
        viewModel.selectTab(.context)
        #expect(viewModel.selectedTab == .pipeline)
    }

    @Test("Computes 70% / 30% horizontal split on wide widths and enforces 200pt minimum auxiliary width on narrow widths")
    func columnWidthProportionsAndMinClamp() {
        let viewModel = WorkspaceViewModel()
        let dimensions = ThemeDimensions.standard

        // При широком окне (totalWidth = 1024, usableWidth = 1000): 70% = 700pt, 30% = 300pt
        let wideTotalWidth: CGFloat = 1000 + dimensions.workspaceColumnSpacing
        let wideWidths = viewModel.columnWidths(forTotalWidth: wideTotalWidth, dimensions: dimensions)
        #expect(wideWidths.workspaceWidth == 700)
        #expect(wideWidths.auxiliaryWidth == 300)

        // При узком окне (usableWidth = 500 -> 30% = 150pt < 200pt): колонка Inspector удерживает minWidth = 200pt, воркспейс = 300pt
        let narrowTotalWidth: CGFloat = 500 + dimensions.workspaceColumnSpacing
        let narrowWidths = viewModel.columnWidths(forTotalWidth: narrowTotalWidth, dimensions: dimensions)
        #expect(narrowWidths.auxiliaryWidth == dimensions.inspectorColumnMinWidth)
        #expect(narrowWidths.workspaceWidth == 300)
    }

    @Test("Computes 30% / 70% vertical split inside Workspace and enforces 220pt top / 300pt bottom minimum heights")
    func sectionHeightProportionsAndMinClamp() {
        let viewModel = WorkspaceViewModel()
        let dimensions = ThemeDimensions.standard

        // При высокой колонке (usableHeight = 1000): верх 30% = 300pt, низ 70% = 700pt
        let tallAvailableHeight: CGFloat = 1000 + dimensions.dividerThickness
        let tallHeights = viewModel.sectionHeights(forAvailableHeight: tallAvailableHeight, dimensions: dimensions)
        #expect(tallHeights.topHeight == 300)
        #expect(tallHeights.bottomHeight == 700)

        // При средней высоте (usableHeight = 600 -> 30% = 180pt < 220pt): верх удерживает minHeight = 220pt, низ = 380pt
        let mediumAvailableHeight: CGFloat = 600 + dimensions.dividerThickness
        let mediumHeights = viewModel.sectionHeights(forAvailableHeight: mediumAvailableHeight, dimensions: dimensions)
        #expect(mediumHeights.topHeight == dimensions.workspaceTopMinHeight)
        #expect(mediumHeights.bottomHeight == 380)

        // При минимальной высоте (usableHeight = 450 < 220 + 300): верх = 220pt, низ = 300pt
        let compactAvailableHeight: CGFloat = 450 + dimensions.dividerThickness
        let compactHeights = viewModel.sectionHeights(forAvailableHeight: compactAvailableHeight, dimensions: dimensions)
        #expect(compactHeights.topHeight == dimensions.workspaceTopMinHeight)
        #expect(compactHeights.bottomHeight == 300)
    }
}
