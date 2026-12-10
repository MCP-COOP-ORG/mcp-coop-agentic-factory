// ABOUTME: DesignSystemTests/ThemeAndWorkbenchLayoutTests.swift
// ROLE: Модульные тесты палитр ThemePalette, SystemAppearanceObserver и четырёхслотового состояния WorkbenchLayoutState.
// BOUNDARIES: Не использует сетевых вызовов, файловой системы и внешних зависимостей.
// CONTEXT: Набор юнит-тестов для верификации ThemePalette, SystemAppearanceObserver и WorkbenchLayoutState.

@testable import DesignSystem
import Domain
import Foundation
import SwiftUI
import Testing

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
    static let slotPadding: CGFloat = 12
    static let centerVerticalOverlapPadding: CGFloat = -8
}

private enum TestTabbedCardTokens {
    static let bodyPadding: CGFloat = 18
    static let sidebarInnerPadding: CGFloat = 10
    static let bodyCornerRadius: CGFloat = 10
    static let tabTopCornerRadius: CGFloat = 8
    static let tabRowEdgeInset: CGFloat = 0
    static let conversationsSymbol = "bubble.left.and.bubble.right"
    static let projectsSymbol = "folder"
    static let logsSymbol = "text.alignleft"
    static let changesSymbol = "arrow.triangle.branch"
    static let artifactsSymbol = "tray"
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

    static let chatSymbol = "bubble.left.and.bubble.right"
    static let pipelineSymbol = "point.3.connected.trianglepath.dotted"
    static let harnessSymbol = "wrench.and.screwdriver"
    static let contextSymbol = "square.stack.3d.up"
    static let telemetrySymbol = "waveform.path.ecg"
    static let promptSymbol = "text.bubble"
    static let terminalSymbol = "terminal"

    static let chatID = "af.shell.centerMain.tab.chat"
    static let pipelineID = "af.shell.centerMain.tab.pipeline"
    static let harnessID = "af.shell.centerMain.tab.harness"
    static let contextID = "af.shell.centerMain.tab.context"
    static let telemetryID = "af.shell.centerMain.tab.telemetry"
    static let promptID = "af.shell.centerBottom.tab.prompt"
    static let terminalID = "af.shell.centerBottom.tab.terminal"

    static let enChat = "Chat"
    static let enPipeline = "Pipeline"
    static let enHarness = "Harness"
    static let enContext = "Context"
    static let enTelemetry = "Telemetry"
    static let enPrompt = "Prompt"
    static let enTerminal = "Terminal"

    static let ruChat = "Чат"
    static let ruPipeline = "Пайплайн"
    static let ruHarness = "Харнес"
    static let ruContext = "Контекст"
    static let ruTelemetry = "Телеметрия"
    static let ruPrompt = "Промпт"
    static let ruTerminal = "Терминал"
    static let emptyTitle = ""
}

@Suite("ThemePalette and SystemAppearanceObserver Tests")
struct ThemeAndAppearanceTests {
    @Test
    func `Verifies light and warmGraphite theme palettes properties and pattern assets`() {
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

    @Test
    func `Verifies resolvedPalette across system, light, and dark modes with light and dark system schemes`() {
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

        #expect(
            lightObserver.resolvedPalette(for: .system, lightVariant: .parchment, darkVariant: .blueprint) == .parchment
        )
        #expect(
            darkObserver.resolvedPalette(for: .system, lightVariant: .parchment, darkVariant: .blueprint) == .blueprint
        )
        #expect(
            darkObserver.resolvedPalette(for: .light, lightVariant: .parchment, darkVariant: .blueprint) == .parchment
        )
        #expect(
            lightObserver.resolvedPalette(for: .dark, lightVariant: .parchment, darkVariant: .blueprint) == .blueprint
        )
        #expect(ThemePalette.parchment.colorScheme == .light)
        #expect(ThemePalette.blueprint.colorScheme == .dark)
    }
}

@Suite("WorkbenchLayoutState Tests")
struct WorkbenchLayoutStateTests {
    @Test
    func `Verifies layout metrics and default tokens`() {
        #expect(WorkbenchLayoutMetrics.sidebarWidth == TestLayoutTokens.defaultSidebarWidth)
        #expect(WorkbenchLayoutMetrics.bottomAreaHeight == TestLayoutTokens.defaultBottomHeight)
        #expect(WorkbenchLayoutMetrics.dividerThickness == TestLayoutTokens.defaultDividerThickness)

        #expect(AppSymbols.leftSidebarOpen == TestLayoutTokens.leftOpenSymbol)
        #expect(AppSymbols.leftSidebarClosed == TestLayoutTokens.leftClosedSymbol)
        #expect(AppSymbols.rightSidebarOpen == TestLayoutTokens.rightOpenSymbol)
        #expect(AppSymbols.rightSidebarClosed == TestLayoutTokens.rightClosedSymbol)
        #expect(AppSymbols.swapSidebars == TestLayoutTokens.swapSymbol)
        #expect(AppSymbols.search == TestLayoutTokens.searchSymbol)
        #expect(AppSymbols.settings == TestLayoutTokens.settingsSymbol)

        #expect(WorkbenchToolbarAccessibilityIDs.toggleLeftSidebar == TestLayoutTokens.toggleLeftID)
        #expect(WorkbenchToolbarAccessibilityIDs.swapSidebarsLeading == TestLayoutTokens.swapLeadingID)
        #expect(WorkbenchToolbarAccessibilityIDs.search == TestLayoutTokens.searchID)
        #expect(WorkbenchToolbarAccessibilityIDs.settings == TestLayoutTokens.settingsID)
        #expect(WorkbenchToolbarAccessibilityIDs.swapSidebarsTrailing == TestLayoutTokens.swapTrailingID)
        #expect(WorkbenchToolbarAccessibilityIDs.toggleRightSidebar == TestLayoutTokens.toggleRightID)
    }

    @Test
    func `Verifies WorkbenchLayoutState initial state and default dimensions/symbols`() {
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

    @Test
    func `Verifies toggling left and right sidebars collapses width to zero and alternates symbols`() {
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

    @Test
    func `Verifies swapping sidebars flips swapped state without mutating sidebar open states`() {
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

    @Test
    func `Verifies tabbed card metrics, sidebar tab descriptors, SF Symbols, and accessibility IDs`() {
        #expect(WorkbenchLayoutMetrics.slotPadding == TestLayoutTokens.slotPadding)
        #expect(TabbedCardMetrics.bodyPadding == TestTabbedCardTokens.bodyPadding)
        #expect(TabbedCardMetrics.sidebarInnerPadding == TestTabbedCardTokens.sidebarInnerPadding)
        #expect(TabbedCardMetrics.bodyCornerRadius == TestTabbedCardTokens.bodyCornerRadius)
        #expect(TabbedCardMetrics.tabTopCornerRadius == TestTabbedCardTokens.tabTopCornerRadius)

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

    @Test
    @MainActor
    func `Verifies EN and RU localization for leading and trailing sidebar tabs`() {
        let englishManager = LanguageManager(defaultLanguage: .english)
        #expect(AppStrings.sidebarTabTitle(.conversations, manager: englishManager) == TestTabbedCardTokens
            .enConversations)
        #expect(AppStrings.sidebarTabTitle(.projects, manager: englishManager) == TestTabbedCardTokens.enProjects)
        #expect(AppStrings.sidebarTabTitle(.logs, manager: englishManager) == TestTabbedCardTokens.enLogs)
        #expect(AppStrings.sidebarTabTitle(.changes, manager: englishManager) == TestTabbedCardTokens.enChanges)
        #expect(AppStrings.sidebarTabTitle(.artifacts, manager: englishManager) == TestTabbedCardTokens.enArtifacts)

        let russianManager = LanguageManager(defaultLanguage: .russian)
        #expect(AppStrings.sidebarTabTitle(.conversations, manager: russianManager) == TestTabbedCardTokens
            .ruConversations)
        #expect(AppStrings.sidebarTabTitle(.projects, manager: russianManager) == TestTabbedCardTokens.ruProjects)
        #expect(AppStrings.sidebarTabTitle(.logs, manager: russianManager) == TestTabbedCardTokens.ruLogs)
        #expect(AppStrings.sidebarTabTitle(.changes, manager: russianManager) == TestTabbedCardTokens.ruChanges)
        #expect(AppStrings.sidebarTabTitle(.artifacts, manager: russianManager) == TestTabbedCardTokens.ruArtifacts)
    }

    @Test
    @MainActor
    func `Verifies center main and bottom tabs, placements, icon-only items, and EN/RU localization`() {
        #expect(WorkbenchLayoutMetrics.centerVerticalOverlapPadding == TestLayoutTokens.centerVerticalOverlapPadding)
        #expect(TabbedCardMetrics.tabRowEdgeInset == TestTabbedCardTokens.tabRowEdgeInset)

        #expect(TabbedCardTabPlacement.topLeading.isBottom == false)
        #expect(TabbedCardTabPlacement.topTrailing.isBottom == false)
        #expect(TabbedCardTabPlacement.bottomLeading.isBottom == true)
        #expect(TabbedCardTabPlacement.bottomTrailing.isBottom == true)
        #expect(TabbedCardTabPlacement.topLeading.isLeading == true)
        #expect(TabbedCardTabPlacement.topTrailing.isLeading == false)

        #expect(WorkbenchCenterMainTab.allCases == [.chat, .pipeline, .harness, .context, .telemetry])
        #expect(WorkbenchCenterMainTab.chat.systemImage == TestTabbedCardTokens.chatSymbol)
        #expect(WorkbenchCenterMainTab.pipeline.systemImage == TestTabbedCardTokens.pipelineSymbol)
        #expect(WorkbenchCenterMainTab.harness.systemImage == TestTabbedCardTokens.harnessSymbol)
        #expect(WorkbenchCenterMainTab.context.systemImage == TestTabbedCardTokens.contextSymbol)
        #expect(WorkbenchCenterMainTab.telemetry.systemImage == TestTabbedCardTokens.telemetrySymbol)
        #expect(WorkbenchCenterMainTab.chat.accessibilityID == TestTabbedCardTokens.chatID)
        #expect(WorkbenchCenterMainTab.pipeline.accessibilityID == TestTabbedCardTokens.pipelineID)
        #expect(WorkbenchCenterMainTab.harness.accessibilityID == TestTabbedCardTokens.harnessID)
        #expect(WorkbenchCenterMainTab.context.accessibilityID == TestTabbedCardTokens.contextID)
        #expect(WorkbenchCenterMainTab.telemetry.accessibilityID == TestTabbedCardTokens.telemetryID)

        #expect(WorkbenchCenterBottomTab.allCases == [.terminal, .prompt])
        #expect(WorkbenchCenterBottomTab.prompt.systemImage == TestTabbedCardTokens.promptSymbol)
        #expect(WorkbenchCenterBottomTab.terminal.systemImage == TestTabbedCardTokens.terminalSymbol)
        #expect(WorkbenchCenterBottomTab.prompt.accessibilityID == TestTabbedCardTokens.promptID)
        #expect(WorkbenchCenterBottomTab.terminal.accessibilityID == TestTabbedCardTokens.terminalID)

        let bottomItems = WorkbenchCenterBottomTab.cardItems()
        #expect(bottomItems.count == WorkbenchCenterBottomTab.allCases.count)
        #expect(bottomItems.map(\.id) == [.terminal, .prompt])
        #expect(bottomItems.allSatisfy { $0.title == TestTabbedCardTokens.emptyTitle })

        let englishManager = LanguageManager(defaultLanguage: .english)
        let enMainItems = WorkbenchCenterMainTab.cardItems(manager: englishManager)
        #expect(enMainItems.map(\.id) == [.chat, .pipeline, .harness, .context, .telemetry])
        #expect(enMainItems.map(\.title) == [
            TestTabbedCardTokens.enChat,
            TestTabbedCardTokens.enPipeline,
            TestTabbedCardTokens.enHarness,
            TestTabbedCardTokens.enContext,
            TestTabbedCardTokens.enTelemetry
        ])
        #expect(AppStrings.centerBottomTabTitle(.prompt, manager: englishManager) == TestTabbedCardTokens.enPrompt)
        #expect(AppStrings.centerBottomTabTitle(.terminal, manager: englishManager) == TestTabbedCardTokens.enTerminal)

        let russianManager = LanguageManager(defaultLanguage: .russian)
        let ruMainItems = WorkbenchCenterMainTab.cardItems(manager: russianManager)
        #expect(ruMainItems.map(\.title) == [
            TestTabbedCardTokens.ruChat,
            TestTabbedCardTokens.ruPipeline,
            TestTabbedCardTokens.ruHarness,
            TestTabbedCardTokens.ruContext,
            TestTabbedCardTokens.ruTelemetry
        ])
        #expect(AppStrings.centerBottomTabTitle(.prompt, manager: russianManager) == TestTabbedCardTokens.ruPrompt)
        #expect(AppStrings.centerBottomTabTitle(.terminal, manager: russianManager) == TestTabbedCardTokens.ruTerminal)
    }

    @Test
    @MainActor
    func `Verifies canonical AppAccessibilityIDs.Shell namespace parity and Binding-driven TabbedCardContainer`() {
        #expect(AppAccessibilityIDs.Shell.toggleLeftSidebar == TestLayoutTokens.toggleLeftID)
        #expect(AppAccessibilityIDs.Shell.swapSidebarsLeading == TestLayoutTokens.swapLeadingID)
        #expect(AppAccessibilityIDs.Shell.search == TestLayoutTokens.searchID)
        #expect(AppAccessibilityIDs.Shell.settings == TestLayoutTokens.settingsID)
        #expect(AppAccessibilityIDs.Shell.swapSidebarsTrailing == TestLayoutTokens.swapTrailingID)
        #expect(AppAccessibilityIDs.Shell.toggleRightSidebar == TestLayoutTokens.toggleRightID)

        #expect(AppAccessibilityIDs.Shell
            .leadingSidebarTab(WorkbenchLeadingSidebarTab.projects.rawValue) == TestTabbedCardTokens.projectsID)
        #expect(AppAccessibilityIDs.Shell
            .trailingSidebarTab(WorkbenchTrailingSidebarTab.logs.rawValue) == TestTabbedCardTokens.logsID)
        #expect(AppAccessibilityIDs.Shell.centerMainTab(WorkbenchCenterMainTab.chat.rawValue) == TestTabbedCardTokens
            .chatID)
        #expect(AppAccessibilityIDs.Shell
            .centerBottomTab(WorkbenchCenterBottomTab.terminal.rawValue) == TestTabbedCardTokens.terminalID)

        var selectedBottomTab: WorkbenchCenterBottomTab = .prompt
        let binding = Binding<WorkbenchCenterBottomTab>(
            get: { selectedBottomTab },
            set: { selectedBottomTab = $0 }
        )
        let boundContainer = TabbedCardContainer(
            items: WorkbenchCenterBottomTab.cardItems(),
            selection: binding,
            tabPlacement: .topTrailing
        ) { activeTab in
            Text(activeTab.rawValue)
        }
        _ = boundContainer
        binding.wrappedValue = .terminal
        #expect(selectedBottomTab == .terminal)
    }

    @Test
    func `Breadcrumb string truncation enforces 10 and 20 character limits`() {
        let shortBranch = "main".truncatedToCharacterLimit(10)
        #expect(shortBranch.text == "main")
        #expect(!shortBranch.isTruncated)

        let longBranch = "feature/very-long-branch".truncatedToCharacterLimit(10)
        #expect(longBranch.text == "feature/ve…")
        #expect(longBranch.isTruncated)

        let exactProject = String(repeating: "a", count: 20).truncatedToCharacterLimit(20)
        #expect(!exactProject.isTruncated)

        let longChat = "123456789012345678901".truncatedToCharacterLimit(20)
        #expect(longChat.text == "12345678901234567890…")
        #expect(longChat.isTruncated)
    }
}
