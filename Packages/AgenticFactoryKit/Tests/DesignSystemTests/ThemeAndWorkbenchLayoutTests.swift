// ABOUTME: DesignSystemTests/ThemeAndWorkbenchLayoutTests.swift
// ROLE: Модульные тесты палитр ThemePalette, SystemAppearanceObserver и четырёхслотового состояния WorkbenchLayoutState.
// BOUNDARIES: Не использует сетевых вызовов, файловой системы и внешних зависимостей.
// CONTEXT: Набор юнит-тестов для верификации ThemePalette, SystemAppearanceObserver и WorkbenchLayoutState.

import Domain
import Foundation
import SwiftUI
import Testing
@testable import DesignSystem

private enum TestThemeTokens {
    static let lightID = "light"
    static let warmGraphiteID = "warmGraphite"
    static let lightPattern = "MathBackgroundPatternLight"
    static let darkPattern = "MathBackgroundPatternDark"
}

private enum TestLayoutTokens {
    static let defaultSidebarWidth: CGFloat = 360
    static let collapsedSidebarWidth: CGFloat = 0
    static let defaultBottomHeight: CGFloat = 300
    static let defaultDividerThickness: CGFloat = 1
    static let leftOpenSymbol = "rectangle.lefthalf.inset.filled"
    static let leftClosedSymbol = "sidebar.leading"
    static let rightOpenSymbol = "rectangle.righthalf.inset.filled"
    static let rightClosedSymbol = "sidebar.trailing"
    static let swapSymbol = "arrow.left.arrow.right.square"
    static let searchSymbol = "magnifyingglass"
    static let settingsSymbol = "gearshape"
    static let toggleLeftID = "af.shell.toggleLeftSidebar"
    static let swapLeadingID = "af.shell.swapSidebarsLeading"
    static let searchID = "af.shell.search"
    static let settingsID = "af.shell.settings"
    static let swapTrailingID = "af.shell.swapSidebarsTrailing"
    static let toggleRightID = "af.shell.toggleRightSidebar"
    static let slotPadding: CGFloat = 20
}

private enum TestTabbedCardTokens {
    static let bodyPadding: CGFloat = 20
    static let bodyCornerRadius: CGFloat = 12
    static let tabTopCornerRadius: CGFloat = 8
    static let borderWidth: CGFloat = 2
    static let conversationsSymbol = "bubble.left.and.bubble.right"
    static let projectsSymbol = "folder"
    static let logsSymbol = "text.alignleft"
    static let changesSymbol = "arrow.triangle.branch"
    static let artifactsSymbol = "shippingbox"
    static let conversationsID = "af.shell.leadingSidebar.tab.conversations"
    static let projectsID = "af.shell.leadingSidebar.tab.projects"
    static let logsID = "af.shell.trailingSidebar.tab.logs"
    static let changesID = "af.shell.trailingSidebar.tab.changes"
    static let artifactsID = "af.shell.trailingSidebar.tab.artifacts"
    static let enConversations = "Conversations"
    static let enProjects = "Projects"
    static let enLogs = "Logs"
    static let enChanges = "Changes"
    static let enArtifacts = "Artifacts"
    static let ruConversations = "Диалоги"
    static let ruProjects = "Проекты"
    static let ruLogs = "Логи"
    static let ruChanges = "Изменения"
    static let ruArtifacts = "Файлы"
}

@Suite("ThemePalette and SystemAppearanceObserver Tests")
struct ThemeAndAppearanceTests {
    @Test("Verifies light and warmGraphite theme palettes properties and pattern assets")
    func themePaletteProperties() {
        let light = ThemePalette.light
        let dark = ThemePalette.warmGraphite

        #expect(light.id == TestThemeTokens.lightID)
        #expect(light.colorScheme == .light)
        #expect(light.backgroundPatternAssetName == TestThemeTokens.lightPattern)
        #expect(light.backgroundPatternAssetName == AppBackgroundAssetTokens.lightPatternName)

        #expect(dark.id == TestThemeTokens.warmGraphiteID)
        #expect(dark.colorScheme == .dark)
        #expect(dark.backgroundPatternAssetName == TestThemeTokens.darkPattern)
        #expect(dark.backgroundPatternAssetName == AppBackgroundAssetTokens.darkPatternName)

        #expect(light.backgroundPatternAssetName != dark.backgroundPatternAssetName)
        #expect(light.id != dark.id)
    }

    @Test("Verifies resolvedPalette across system, light, and dark modes with light and dark system schemes")
    func resolvedPaletteModes() {
        let lightObserver = SystemAppearanceObserver(initialSystemColorScheme: .light)
        #expect(lightObserver.systemColorScheme == .light)
        #expect(lightObserver.resolvedPalette(for: .system) == .light)
        #expect(lightObserver.resolvedPalette(for: .light) == .light)
        #expect(lightObserver.resolvedPalette(for: .dark) == .warmGraphite)

        let darkObserver = SystemAppearanceObserver(initialSystemColorScheme: .dark)
        #expect(darkObserver.systemColorScheme == .dark)
        #expect(darkObserver.resolvedPalette(for: .system) == .warmGraphite)
        #expect(darkObserver.resolvedPalette(for: .light) == .light)
        #expect(darkObserver.resolvedPalette(for: .dark) == .warmGraphite)
    }
}

@Suite("WorkbenchLayoutState Tests")
struct WorkbenchLayoutStateTests {
    @Test("Verifies layout metrics and default tokens")
    func layoutMetricsAndTokens() {
        #expect(WorkbenchLayoutMetrics.sidebarWidth == TestLayoutTokens.defaultSidebarWidth)
        #expect(WorkbenchLayoutMetrics.bottomAreaHeight == TestLayoutTokens.defaultBottomHeight)
        #expect(WorkbenchLayoutMetrics.dividerThickness == TestLayoutTokens.defaultDividerThickness)

        #expect(WorkbenchToolbarSymbols.leftSidebarOpen == TestLayoutTokens.leftOpenSymbol)
        #expect(WorkbenchToolbarSymbols.leftSidebarClosed == TestLayoutTokens.leftClosedSymbol)
        #expect(WorkbenchToolbarSymbols.rightSidebarOpen == TestLayoutTokens.rightOpenSymbol)
        #expect(WorkbenchToolbarSymbols.rightSidebarClosed == TestLayoutTokens.rightClosedSymbol)
        #expect(WorkbenchToolbarSymbols.swapSidebars == TestLayoutTokens.swapSymbol)
        #expect(WorkbenchToolbarSymbols.search == TestLayoutTokens.searchSymbol)
        #expect(WorkbenchToolbarSymbols.settings == TestLayoutTokens.settingsSymbol)

        #expect(WorkbenchToolbarAccessibilityIDs.toggleLeftSidebar == TestLayoutTokens.toggleLeftID)
        #expect(WorkbenchToolbarAccessibilityIDs.swapSidebarsLeading == TestLayoutTokens.swapLeadingID)
        #expect(WorkbenchToolbarAccessibilityIDs.search == TestLayoutTokens.searchID)
        #expect(WorkbenchToolbarAccessibilityIDs.settings == TestLayoutTokens.settingsID)
        #expect(WorkbenchToolbarAccessibilityIDs.swapSidebarsTrailing == TestLayoutTokens.swapTrailingID)
        #expect(WorkbenchToolbarAccessibilityIDs.toggleRightSidebar == TestLayoutTokens.toggleRightID)
    }

    @Test("Verifies WorkbenchLayoutState initial state and default dimensions/symbols")
    func initialLayoutState() {
        let state = WorkbenchLayoutState()
        #expect(state.isLeftSidebarOpen == true)
        #expect(state.isRightSidebarOpen == true)
        #expect(state.isSidebarsSwapped == false)

        #expect(state.effectiveLeftSidebarWidth == TestLayoutTokens.defaultSidebarWidth)
        #expect(state.effectiveRightSidebarWidth == TestLayoutTokens.defaultSidebarWidth)

        #expect(state.leftSidebarSymbol == TestLayoutTokens.leftOpenSymbol)
        #expect(state.rightSidebarSymbol == TestLayoutTokens.rightOpenSymbol)
        #expect(state.swapSidebarsSymbol == TestLayoutTokens.swapSymbol)
        #expect(state.searchSymbol == TestLayoutTokens.searchSymbol)
        #expect(state.settingsSymbol == TestLayoutTokens.settingsSymbol)
    }

    @Test("Verifies toggling left and right sidebars collapses width to zero and alternates symbols")
    func toggleSidebars() {
        let state = WorkbenchLayoutState()

        state.toggleLeftSidebar()
        #expect(state.isLeftSidebarOpen == false)
        #expect(state.effectiveLeftSidebarWidth == TestLayoutTokens.collapsedSidebarWidth)
        #expect(state.leftSidebarSymbol == TestLayoutTokens.leftClosedSymbol)

        state.toggleLeftSidebar()
        #expect(state.isLeftSidebarOpen == true)
        #expect(state.effectiveLeftSidebarWidth == TestLayoutTokens.defaultSidebarWidth)
        #expect(state.leftSidebarSymbol == TestLayoutTokens.leftOpenSymbol)

        state.toggleRightSidebar()
        #expect(state.isRightSidebarOpen == false)
        #expect(state.effectiveRightSidebarWidth == TestLayoutTokens.collapsedSidebarWidth)
        #expect(state.rightSidebarSymbol == TestLayoutTokens.rightClosedSymbol)

        state.toggleRightSidebar()
        #expect(state.isRightSidebarOpen == true)
        #expect(state.effectiveRightSidebarWidth == TestLayoutTokens.defaultSidebarWidth)
        #expect(state.rightSidebarSymbol == TestLayoutTokens.rightOpenSymbol)
    }

    @Test("Verifies swapping sidebars flips swapped state without mutating sidebar open states")
    func swapSidebars() {
        let state = WorkbenchLayoutState()
        #expect(state.isSidebarsSwapped == false)
        #expect(state.swapSidebarsSymbol == TestLayoutTokens.swapSymbol)

        state.swapSidebars()
        #expect(state.isSidebarsSwapped == true)
        #expect(state.isLeftSidebarOpen == true)
        #expect(state.isRightSidebarOpen == true)
        #expect(state.swapSidebarsSymbol == TestLayoutTokens.swapSymbol)

        state.swapSidebars()
        #expect(state.isSidebarsSwapped == false)
        #expect(state.isLeftSidebarOpen == true)
        #expect(state.isRightSidebarOpen == true)
    }

    @Test("Verifies tabbed card metrics, sidebar tab descriptors, SF Symbols, and accessibility IDs")
    func sidebarTabsAndMetrics() {
        #expect(WorkbenchLayoutMetrics.slotPadding == TestLayoutTokens.slotPadding)
        #expect(TabbedCardMetrics.bodyPadding == TestTabbedCardTokens.bodyPadding)
        #expect(TabbedCardMetrics.bodyCornerRadius == TestTabbedCardTokens.bodyCornerRadius)
        #expect(TabbedCardMetrics.tabTopCornerRadius == TestTabbedCardTokens.tabTopCornerRadius)
        #expect(TabbedCardMetrics.borderWidth == TestTabbedCardTokens.borderWidth)

        #expect(WorkbenchLeadingSidebarTab.allCases == [.projects, .conversations])
        #expect(WorkbenchLeadingSidebarTab.conversations.systemImage == TestTabbedCardTokens.conversationsSymbol)
        #expect(WorkbenchLeadingSidebarTab.projects.systemImage == TestTabbedCardTokens.projectsSymbol)
        #expect(WorkbenchLeadingSidebarTab.conversations.accessibilityID == TestTabbedCardTokens.conversationsID)
        #expect(WorkbenchLeadingSidebarTab.projects.accessibilityID == TestTabbedCardTokens.projectsID)

        #expect(WorkbenchTrailingSidebarTab.logs.systemImage == TestTabbedCardTokens.logsSymbol)
        #expect(WorkbenchTrailingSidebarTab.changes.systemImage == TestTabbedCardTokens.changesSymbol)
        #expect(WorkbenchTrailingSidebarTab.artifacts.systemImage == TestTabbedCardTokens.artifactsSymbol)
        #expect(WorkbenchTrailingSidebarTab.logs.accessibilityID == TestTabbedCardTokens.logsID)
        #expect(WorkbenchTrailingSidebarTab.changes.accessibilityID == TestTabbedCardTokens.changesID)
        #expect(WorkbenchTrailingSidebarTab.artifacts.accessibilityID == TestTabbedCardTokens.artifactsID)

        let item = TabbedCardItem(
            id: WorkbenchLeadingSidebarTab.conversations,
            title: TestTabbedCardTokens.enConversations,
            systemImage: WorkbenchLeadingSidebarTab.conversations.systemImage,
            accessibilityID: WorkbenchLeadingSidebarTab.conversations.accessibilityID
        )
        #expect(item.id == .conversations)
        #expect(item.title == TestTabbedCardTokens.enConversations)
        #expect(item.systemImage == TestTabbedCardTokens.conversationsSymbol)
        #expect(item.accessibilityID == TestTabbedCardTokens.conversationsID)
    }

    @Test("Verifies EN and RU localization for leading and trailing sidebar tabs")
    @MainActor
    func sidebarTabLocalization() {
        let englishManager = LanguageManager(defaultLanguage: .english)
        #expect(AppStrings.sidebarTabTitle(.conversations, manager: englishManager) == TestTabbedCardTokens.enConversations)
        #expect(AppStrings.sidebarTabTitle(.projects, manager: englishManager) == TestTabbedCardTokens.enProjects)
        #expect(AppStrings.sidebarTabTitle(.logs, manager: englishManager) == TestTabbedCardTokens.enLogs)
        #expect(AppStrings.sidebarTabTitle(.changes, manager: englishManager) == TestTabbedCardTokens.enChanges)
        #expect(AppStrings.sidebarTabTitle(.artifacts, manager: englishManager) == TestTabbedCardTokens.enArtifacts)

        let russianManager = LanguageManager(defaultLanguage: .russian)
        #expect(AppStrings.sidebarTabTitle(.conversations, manager: russianManager) == TestTabbedCardTokens.ruConversations)
        #expect(AppStrings.sidebarTabTitle(.projects, manager: russianManager) == TestTabbedCardTokens.ruProjects)
        #expect(AppStrings.sidebarTabTitle(.logs, manager: russianManager) == TestTabbedCardTokens.ruLogs)
        #expect(AppStrings.sidebarTabTitle(.changes, manager: russianManager) == TestTabbedCardTokens.ruChanges)
        #expect(AppStrings.sidebarTabTitle(.artifacts, manager: russianManager) == TestTabbedCardTokens.ruArtifacts)
    }
}
