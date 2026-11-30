// ABOUTME: UITests/Suites/OrchestrationDeckUITests.swift
// ROLE: UI-тесты вкладок оркестрации (Pipeline, Harness, Context Graph, Telemetry) и обзорного демо-тура.
// BOUNDARIES: Наследуется от UITestBase; использует исключительно OrchestrationDeckScreen и UITestAccessibilityIDs без sleep().
// CONTEXT: Верифицирует переходы состояний, поповеры и жизненный цикл нижней панели контекста в изолированном демо-профиле.

import Foundation
import XCTest

/// Набор UI-тестов для вкладок оркестрации центральной панели MCP COOP.
final class OrchestrationDeckUITests: UITestBase {
    private enum Constants {
        static let rulesCategory = "rules"
        static let thinkingSlot = "THK"
        static let mainAgentCode = "ma"
        static let depthTwo = "2"
    }

    @MainActor
    func testPipelineTabRendersDeckAndInspectsHarnessAndCognitiveSlot() {
        app.launch()
        let screen = OrchestrationDeckScreen(app: app)
        screen.waitForWorkbench()

        XCTAssertFalse(screen.pipelineMainCard.exists, "Карточка Pipeline не должна отображаться на вкладке Chat")

        screen.selectCenterTab(OrchestrationDeckScreen.TabSlug.pipeline)
        XCTAssertTrue(screen.deckRoot.waitForExistence(timeout: 5.0), "Корневой контейнер оркестрации должен появиться")
        XCTAssertTrue(screen.pipelineMainCard.waitForExistence(timeout: 5.0), "Карточка главного оркестратора должна появиться")
        XCTAssertTrue(screen.pipelineSubagentGrid.waitForExistence(timeout: 5.0), "Сетка субагентов должна отображаться")

        let harnessPopover = screen.pipelineHarnessPopover(Constants.rulesCategory)
        XCTAssertFalse(harnessPopover.exists, "Поповер харнесса должен быть закрыт до клика")
        screen.tapElement(screen.pipelineHarnessChip(Constants.rulesCategory))
        XCTAssertTrue(harnessPopover.waitForExistence(timeout: 5.0), "Поповер тега харнесса должен открыться после клика")
        screen.dismissPopoverWithEscape()
        harnessPopover.waitForPredicate("exists == false", timeout: 5.0)

        XCTAssertTrue(screen.pipelineSlotTile(Constants.thinkingSlot).waitForExistence(timeout: 5.0), "Когнитивный слот [THK] должен отображаться")
        XCTAssertTrue(screen.pipelineSlotTile("DEC").waitForExistence(timeout: 5.0), "Когнитивный слот [DEC] должен отображаться")
        XCTAssertTrue(screen.pipelineSlotTile("EXC").waitForExistence(timeout: 5.0), "Когнитивный слот [EXC] должен отображаться")
    }

    @MainActor
    func testHarnessControlDeckRendersSeededItemsAndInspectsMCPServer() {
        app.launch()
        let screen = OrchestrationDeckScreen(app: app)
        screen.waitForWorkbench()

        XCTAssertFalse(screen.harnessAgentsZone.exists, "Зона агентов Harness не должна отображаться до переключения вкладки")

        screen.selectCenterTab(OrchestrationDeckScreen.TabSlug.harness)
        XCTAssertTrue(screen.harnessAgentsZone.waitForExistence(timeout: 5.0), "Зона агентов Harness должна появиться")
        XCTAssertTrue(screen.harnessRulesZone.waitForExistence(timeout: 5.0), "Зона правил должна отображаться")
        XCTAssertTrue(screen.harnessSkillsZone.waitForExistence(timeout: 5.0), "Зона скиллов должна отображаться")
        XCTAssertTrue(screen.harnessHooksZone.waitForExistence(timeout: 5.0), "Зона хуков должна отображаться")
        screen.toggleSeededHarnessRuleAndRestore()
        screen.deckRoot.scroll(byDeltaX: 0, deltaY: -400)
        XCTAssertTrue(screen.harnessMCPZone.waitForExistence(timeout: 5.0), "Зона MCP должна отображаться")
        XCTAssertTrue(screen.harnessMCPSyncButton.waitForExistence(timeout: 5.0), "Кнопка синхронизации MCP должна отображаться")
        XCTAssertTrue(screen.harnessAgentCard(Constants.mainAgentCode).waitForExistence(timeout: 5.0), "Карточка [MA] должна присутствовать")
    }

    @MainActor
    func testContextGraphRendersCanvasAndFooterBarLifecycle() {
        app.launch()
        let screen = OrchestrationDeckScreen(app: app)
        screen.waitForWorkbench()

        XCTAssertFalse(screen.contextGraphCanvas.exists, "Канвас Context Graph не должен существовать на вкладке Chat")
        XCTAssertFalse(screen.contextGraphFooterBar.exists, "Нижняя панель Context Graph не должна существовать на вкладке Chat")

        screen.selectCenterTab(OrchestrationDeckScreen.TabSlug.context)
        XCTAssertTrue(screen.contextGraphCanvas.waitForExistence(timeout: 5.0), "Канвас Context Graph должен появиться")
        XCTAssertTrue(screen.contextGraphFooterBar.waitForExistence(timeout: 5.0), "ContextGraphFooterControlBar должен появиться")
        XCTAssertTrue(screen.contextGraphBottomBar.waitForExistence(timeout: 5.0), "Мини-панель камеры должна отображаться")
        XCTAssertTrue(screen.contextGraphLensPicker.waitForExistence(timeout: 5.0), "Переключатель линзы должен отображаться")
        XCTAssertTrue(screen.contextRefreshButton.waitForExistence(timeout: 5.0), "Кнопка обновления графа должна отображаться")

        XCTAssertFalse(screen.contextGraphFilterPopover.exists, "Поповер фильтров не должен быть открыт до клика")
        screen.tapElement(screen.contextGraphFilterButton)
        XCTAssertTrue(screen.contextGraphFilterPopover.waitForExistence(timeout: 5.0), "Поповер фильтров должен открыться")
        screen.dismissPopoverWithEscape()
        screen.contextGraphFilterPopover.waitForPredicate("exists == false", timeout: 5.0)

        screen.selectContextLens(at: 1)
        screen.selectContextLens(at: 0)
        screen.tapElement(screen.contextDepthOption(Constants.depthTwo))
        screen.tapElement(screen.contextDepthOption("all"))
        screen.tapElement(screen.contextZoomInButton)
        screen.tapElement(screen.contextFitButton)
        XCTAssertTrue(screen.contextGraphCanvas.exists, "Канвас должен оставаться активным после изменения линзы, глубины и Fit")

        screen.selectCenterTab(OrchestrationDeckScreen.TabSlug.chat)
        screen.contextGraphFooterBar.waitForPredicate("exists == false", timeout: 5.0)
        screen.contextGraphCanvas.waitForPredicate("exists == false", timeout: 5.0)
    }

    @MainActor
    func testTelemetryObservatoryRendersZonesAndTogglesGroupingMode() {
        app.launch()
        let screen = OrchestrationDeckScreen(app: app)
        screen.waitForWorkbench()

        XCTAssertFalse(screen.telemetryChartZone.exists, "График телеметрии не должен отображаться на вкладке Chat")

        screen.selectCenterTab(OrchestrationDeckScreen.TabSlug.telemetry)
        XCTAssertTrue(screen.telemetryChartZone.waitForExistence(timeout: 5.0), "Зона графика телеметрии должна появиться")
        XCTAssertTrue(screen.telemetrySummaryBar.waitForExistence(timeout: 5.0), "Summary-бар графика должен отображаться")
        XCTAssertTrue(screen.telemetryModelRingsRibbon.waitForExistence(timeout: 5.0), "Лента колец квот моделей должна появиться")
        XCTAssertTrue(screen.telemetryAnalyticsDeck.waitForExistence(timeout: 5.0), "Сетка аналитики сессии должна отображаться")

        let picker = screen.telemetryGroupingPicker
        XCTAssertTrue(picker.waitForExistence(timeout: 5.0), "Переключатель группировки должен отображаться")
        let firstSegment = picker.buttons.element(boundBy: 0)
        let secondSegment = picker.buttons.element(boundBy: 1)
        XCTAssertTrue(firstSegment.isSelected, "Первый режим группировки должен быть выбран по умолчанию")
        XCTAssertFalse(secondSegment.isSelected, "Второй режим группировки не должен быть выбран по умолчанию")

        screen.selectTelemetryGroupingSegment(at: 1)
        secondSegment.waitForPredicate("isSelected == true", timeout: 5.0)
        XCTAssertFalse(firstSegment.isSelected, "Первый сегмент должен стать неактивным после переключения")

        screen.selectTelemetryGroupingSegment(at: 0)
        firstSegment.waitForPredicate("isSelected == true", timeout: 5.0)
    }

    @MainActor
    func testOrchestrationTourChapterWalksThroughAllTabsCleanly() {
        app.launch()
        let screen = OrchestrationDeckScreen(app: app)
        screen.runTourChapter(pacing: demoPacing)

        let chatTimeline = app.element(UITestAccessibilityIDs.Chat.timeline)
        XCTAssertTrue(chatTimeline.waitForExistence(timeout: 5.0), "После завершения тура должен отображаться таймлайн Chat")
        screen.deckRoot.waitForPredicate("exists == false", timeout: 5.0)
    }
}
