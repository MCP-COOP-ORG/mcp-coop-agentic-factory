// ABOUTME: UITests/Screens/OrchestrationDeckScreen.swift
// ROLE: Screen Object для вкладок оркестрации (Pipeline, Harness, Context Graph, Telemetry) и обзорного демо-тура.
// BOUNDARIES: Взаимодействие строго через XCUIApplication, UITestAccessibilityIDs и app.element(_:); без sleep() и хардкода строк.
// CONTEXT: Инкапсулирует переключение вкладок centerMain и проверку состояний всех четырёх виджетов оркестрации.

import Foundation
import XCTest

/// Screen Object для вкладок Pipeline, Harness, Context Graph и Telemetry.
@MainActor
struct OrchestrationDeckScreen {
    enum TabSlug {
        static let chat = "chat"
        static let pipeline = "pipeline"
        static let harness = "harness"
        static let context = "context"
        static let telemetry = "telemetry"
    }

    private enum IDs {
        static let orchestrationScope = "orchestration"
        static let harnessScope = "harness"

        static func pipelineHarnessChip(_ category: String) -> String {
            UITestAccessibilityIDs.scopedID(orchestrationScope, "pipeline.main.harnessChip", item: category)
        }

        static func pipelineHarnessPopover(_ category: String) -> String {
            UITestAccessibilityIDs.scopedID(orchestrationScope, "pipeline.main.harnessPopover", item: category)
        }

        static func pipelineSlotTile(_ rawCode: String) -> String {
            UITestAccessibilityIDs.scopedID(orchestrationScope, "pipeline.slot.tile", item: rawCode)
        }

        static func pipelineSlotPopover(_ rawCode: String) -> String {
            UITestAccessibilityIDs.scopedID(orchestrationScope, "pipeline.slot.popover", item: rawCode)
        }

        static let pipelineAddModelButton = UITestAccessibilityIDs.scopedID(orchestrationScope, "pipeline.model.addButton")

        static let harnessDeckRoot = UITestAccessibilityIDs.scopedID(harnessScope, "deck.root")
        static let harnessAgentsZone = UITestAccessibilityIDs.scopedID(harnessScope, "zone.agents")
        static let harnessRulesZone = UITestAccessibilityIDs.scopedID(harnessScope, "zone.rules")
        static let harnessSkillsZone = UITestAccessibilityIDs.scopedID(harnessScope, "zone.skills")
        static let harnessHooksZone = UITestAccessibilityIDs.scopedID(harnessScope, "zone.hooks")
        static let harnessMCPZone = UITestAccessibilityIDs.scopedID(harnessScope, "zone.mcp")
        static let harnessMCPPopover = UITestAccessibilityIDs.scopedID(harnessScope, "mcp.popover")
        static let harnessMCPSync = UITestAccessibilityIDs.scopedID(harnessScope, "mcp.sync")

        static let harnessSeededRuleTile = UITestAccessibilityIDs.scopedID(harnessScope, "entity.tile", item: "local-rule-agents-md")

        static func harnessAgentCard(_ actorCode: String) -> String {
            UITestAccessibilityIDs.scopedID(harnessScope, "agent.card", item: actorCode)
        }

        static func harnessMCPCard(_ serverID: String) -> String {
            UITestAccessibilityIDs.scopedID(harnessScope, "mcp.card", item: serverID)
        }

        static let contextGraphFooterBar = UITestAccessibilityIDs.scopedID(orchestrationScope, "context.graph.footerBar")
        static let contextGraphBottomBar = UITestAccessibilityIDs.scopedID(orchestrationScope, "context.graph.bottomBar")
        static let contextGraphLensPicker = UITestAccessibilityIDs.scopedID(orchestrationScope, "context.graph.lensPicker")
        static let contextGraphFilterButton = UITestAccessibilityIDs.scopedID(orchestrationScope, "context.graph.filterButton")
        static let contextGraphFilterPopover = UITestAccessibilityIDs.scopedID(orchestrationScope, "context.graph.filterPopover")
        static let contextGraphFit = UITestAccessibilityIDs.scopedID(orchestrationScope, "context.graph.fit")
        static let contextGraphZoomIn = UITestAccessibilityIDs.scopedID(orchestrationScope, "context.graph.zoomIn")

        static func contextGraphDepthOption(_ value: String) -> String {
            UITestAccessibilityIDs.scopedID(orchestrationScope, "context.graph.depthOption", item: value)
        }

        static let telemetrySummaryBar = UITestAccessibilityIDs.scopedID(orchestrationScope, "telemetry.chart.summaryBar")
        static let telemetryGroupingPicker = UITestAccessibilityIDs.scopedID(orchestrationScope, "telemetry.chart.groupingPicker")
        static let telemetryAnalyticsDeck = UITestAccessibilityIDs.scopedID(orchestrationScope, "telemetry.zone.analytics")
    }

    let app: XCUIApplication

    // MARK: - Корневые элементы и вкладки

    var workbenchRoot: XCUIElement {
        app.element(UITestAccessibilityIDs.Shell.workbenchRoot)
    }

    var deckRoot: XCUIElement {
        app.element(UITestAccessibilityIDs.Orchestration.deckRoot)
    }

    func centerTab(_ slug: String) -> XCUIElement {
        app.buttons[UITestAccessibilityIDs.Shell.centerMainTab(slug)].firstMatch
    }

    // MARK: - Элементы Pipeline

    var pipelineMainCard: XCUIElement {
        app.element(UITestAccessibilityIDs.Orchestration.pipelineMainCard)
    }

    var pipelineSubagentGrid: XCUIElement {
        app.element(UITestAccessibilityIDs.Orchestration.pipelineSubagentGrid)
    }

    func pipelineHarnessChip(_ category: String) -> XCUIElement {
        let id = IDs.pipelineHarnessChip(category)
        let button = app.buttons[id].firstMatch
        return button.exists ? button : app.element(id)
    }

    func pipelineHarnessPopover(_ category: String) -> XCUIElement {
        app.element(IDs.pipelineHarnessPopover(category))
    }

    func pipelineSlotTile(_ rawCode: String) -> XCUIElement {
        let id = IDs.pipelineSlotTile(rawCode)
        let button = app.buttons[id].firstMatch
        return button.exists ? button : app.element(id)
    }

    func pipelineSlotPopover(_ rawCode: String) -> XCUIElement {
        app.element(IDs.pipelineSlotPopover(rawCode))
    }

    var pipelineAddModelButton: XCUIElement {
        app.buttons[IDs.pipelineAddModelButton].firstMatch
    }

    var activePopover: XCUIElement {
        app.popovers.firstMatch
    }

    // MARK: - Элементы Harness Control Deck

    var harnessDeckRoot: XCUIElement {
        app.element(IDs.harnessDeckRoot)
    }

    var harnessAgentsZone: XCUIElement {
        app.element(IDs.harnessAgentsZone)
    }

    var harnessRulesZone: XCUIElement {
        app.element(IDs.harnessRulesZone)
    }

    var harnessSkillsZone: XCUIElement {
        app.element(IDs.harnessSkillsZone)
    }

    var harnessHooksZone: XCUIElement {
        app.element(IDs.harnessHooksZone)
    }

    var harnessMCPZone: XCUIElement {
        app.element(IDs.harnessMCPZone)
    }

    var harnessMCPPopover: XCUIElement {
        app.element(IDs.harnessMCPPopover)
    }

    var harnessMCPSyncButton: XCUIElement {
        app.element(IDs.harnessMCPSync)
    }

    func harnessAgentCard(_ actorCode: String) -> XCUIElement {
        app.element(IDs.harnessAgentCard(actorCode))
    }

    func harnessMCPCard(_ serverID: String) -> XCUIElement {
        app.element(IDs.harnessMCPCard(serverID))
    }

    var harnessSeededRuleTile: XCUIElement {
        app.element(IDs.harnessSeededRuleTile)
    }

    var harnessSeededRuleToggle: XCUIElement {
        app.checkBoxes[IDs.harnessSeededRuleTile].firstMatch
    }

    func tapElement(_ element: XCUIElement, timeout: TimeInterval = 5.0) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), "Element must exist: \(element.description)")
        if element.isHittable {
            element.click()
        } else {
            element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        }
    }

    func toggleSeededHarnessRuleAndRestore(timeout: TimeInterval = 5.0) {
        let toggle = harnessSeededRuleToggle
        XCTAssertTrue(toggle.waitForExistence(timeout: timeout), "Seeded AGENTS.md rule CheckBox must appear")
        guard toggle.isEnabled else {
            XCTAssertNotNil(toggle.value, "Locked AGENTS.md rule CheckBox must expose a non-nil value")
            return
        }
        let initialValue = (toggle.value as? Int) ?? 1
        let toggledValue = initialValue == 1 ? 0 : 1
        tapElement(toggle, timeout: timeout)
        toggle.waitForPredicate("value == \(toggledValue)", timeout: timeout)
        tapElement(toggle, timeout: timeout)
        toggle.waitForPredicate("value == \(initialValue)", timeout: timeout)
    }

    // MARK: - Элементы Context Graph

    var contextGraphCanvas: XCUIElement {
        app.element(UITestAccessibilityIDs.Orchestration.contextGraphCanvas)
    }

    var contextGraphFooterBar: XCUIElement {
        app.element(IDs.contextGraphFooterBar)
    }

    var contextGraphBottomBar: XCUIElement {
        app.element(IDs.contextGraphBottomBar)
    }

    var contextGraphLensPicker: XCUIElement {
        app.element(IDs.contextGraphLensPicker)
    }

    var contextGraphFilterButton: XCUIElement {
        app.element(IDs.contextGraphFilterButton)
    }

    var contextGraphFilterPopover: XCUIElement {
        app.element(IDs.contextGraphFilterPopover)
    }

    var contextRefreshButton: XCUIElement {
        app.element(UITestAccessibilityIDs.Orchestration.contextRefreshButton)
    }

    var contextFitButton: XCUIElement {
        app.element(IDs.contextGraphFit)
    }

    var contextZoomInButton: XCUIElement {
        app.element(IDs.contextGraphZoomIn)
    }

    func contextDepthOption(_ value: String) -> XCUIElement {
        app.element(IDs.contextGraphDepthOption(value))
    }

    // MARK: - Элементы Telemetry Observatory

    var telemetryChartZone: XCUIElement {
        app.element(UITestAccessibilityIDs.Orchestration.telemetryChartZone)
    }

    var telemetrySummaryBar: XCUIElement {
        app.element(IDs.telemetrySummaryBar)
    }

    var telemetryGroupingPicker: XCUIElement {
        app.element(IDs.telemetryGroupingPicker)
    }

    var telemetryModelRingsRibbon: XCUIElement {
        app.element(UITestAccessibilityIDs.Orchestration.telemetryModelRingsRibbon)
    }

    var telemetryAnalyticsDeck: XCUIElement {
        app.element(IDs.telemetryAnalyticsDeck)
    }

    // MARK: - Навигация и действия

    /// Ожидает готовности главного рабочего пространства после запуска.
    func waitForWorkbench(timeout: TimeInterval = 10.0) {
        let rendered = workbenchRoot.waitForExistence(timeout: timeout)
        XCTAssertTrue(rendered, "Main workbench root must render after launch")
    }

    /// Переключает центральную вкладку по слагу (`chat`, `pipeline`, `harness`, `context`, `telemetry`).
    func selectCenterTab(_ slug: String, timeout: TimeInterval = 5.0) {
        dismissUnexpectedEscalationIfPresent(timeout: timeout)
        tapElement(centerTab(slug), timeout: timeout)
    }

    private func dismissUnexpectedEscalationIfPresent(timeout: TimeInterval) {
        let escalation = app.element(UITestAccessibilityIDs.Modal.escalationContainer)
        guard escalation.exists else { return }
        let denyButton = app.element(UITestAccessibilityIDs.Modal.escalationDenyButton)
        if denyButton.exists {
            tapElement(denyButton, timeout: timeout)
        } else {
            dismissPopoverWithEscape()
        }
        escalation.waitForPredicate("exists == false", timeout: timeout)
    }

    /// Закрывает открытый поповер клавишей Escape.
    func dismissPopoverWithEscape() {
        app.typeKey(.escape, modifierFlags: [])
    }

    /// Переключает сегмент группировки графика телеметрии по индексу.
    func selectTelemetryGroupingSegment(at index: Int, timeout: TimeInterval = 5.0) {
        let picker = telemetryGroupingPicker
        XCTAssertTrue(picker.waitForExistence(timeout: timeout), "Telemetry grouping picker must exist")
        let segment = picker.buttons.element(boundBy: index)
        tapElement(segment, timeout: timeout)
    }

    /// Переключает линзу Context Graph по индексу пункта в поповере.
    func selectContextLens(at index: Int, timeout: TimeInterval = 5.0) {
        tapElement(contextGraphLensPicker, timeout: timeout)
        let popover = app.popovers.firstMatch
        XCTAssertTrue(popover.waitForExistence(timeout: timeout), "Lens popover must open")
        tapElement(popover.buttons.element(boundBy: index), timeout: timeout)
    }

    /// Выполняет последовательный обзорный тур по вкладкам оркестрации и возвращает на Chat.
    func runTourChapter(pacing: TimeInterval) {
        waitForWorkbench()

        XCTContext.runActivity(named: "Orchestration: Pipeline Mission Control") { _ in
            runPipelineTourStep(pacing: pacing)
        }
        XCTContext.runActivity(named: "Orchestration: Harness Control Deck") { _ in
            runHarnessTourStep(pacing: pacing)
        }
        XCTContext.runActivity(named: "Orchestration: Context Graph Mission Map") { _ in
            runContextTourStep(pacing: pacing)
        }
        XCTContext.runActivity(named: "Orchestration: Telemetry Observatory") { _ in
            runTelemetryTourStep(pacing: pacing)
        }

        XCTContext.runActivity(named: "Orchestration: Return to Chat") { _ in
            selectCenterTab(TabSlug.chat)
            contextGraphFooterBar.waitForPredicate("exists == false", timeout: 5.0)
        }
    }

    private func runPipelineTourStep(pacing: TimeInterval) {
        selectCenterTab(TabSlug.pipeline)
        XCTAssertTrue(pipelineMainCard.waitForExistence(timeout: 5.0), "Pipeline main card must appear")
        XCTAssertTrue(pipelineSubagentGrid.waitForExistence(timeout: 5.0), "Pipeline subagent grid must appear")
        XCTAssertTrue(pipelineSlotTile("THK").waitForExistence(timeout: 5.0), "THK cognitive slot must appear")
        XCTAssertTrue(pipelineSlotTile("DEC").waitForExistence(timeout: 5.0), "DEC cognitive slot must appear")
        XCTAssertTrue(pipelineSlotTile("EXC").waitForExistence(timeout: 5.0), "EXC cognitive slot must appear")
        tapElement(pipelineHarnessChip("rules"))
        XCTAssertTrue(pipelineHarnessPopover("rules").waitForExistence(timeout: 5.0))
        dismissPopoverWithEscape()
        pipelineHarnessPopover("rules").waitForPredicate("exists == false", timeout: 5.0)
        app.demoPause(pacing)
    }

    private func runHarnessTourStep(pacing: TimeInterval) {
        selectCenterTab(TabSlug.harness)
        XCTAssertTrue(harnessAgentsZone.waitForExistence(timeout: 5.0), "Harness agents zone must appear")
        XCTAssertTrue(harnessRulesZone.waitForExistence(timeout: 5.0), "Harness rules zone must appear")
        XCTAssertTrue(harnessSkillsZone.waitForExistence(timeout: 5.0), "Harness skills zone must appear")
        XCTAssertTrue(harnessHooksZone.waitForExistence(timeout: 5.0), "Harness hooks zone must appear")
        toggleSeededHarnessRuleAndRestore()
        deckRoot.scroll(byDeltaX: 0, deltaY: -400)
        XCTAssertTrue(harnessMCPZone.waitForExistence(timeout: 5.0), "Harness MCP zone must appear")
        XCTAssertTrue(harnessMCPSyncButton.waitForExistence(timeout: 5.0), "Harness MCP sync button must appear")
        app.demoPause(pacing)
    }

    private func runContextTourStep(pacing: TimeInterval) {
        selectCenterTab(TabSlug.context)
        XCTAssertTrue(contextGraphCanvas.waitForExistence(timeout: 5.0), "Context graph canvas must appear")
        XCTAssertTrue(contextGraphFooterBar.waitForExistence(timeout: 5.0), "Context footer bar must appear")
        selectContextLens(at: 1)
        selectContextLens(at: 0)
        tapElement(contextDepthOption("2"))
        tapElement(contextDepthOption("all"))
        tapElement(contextZoomInButton)
        tapElement(contextFitButton)
        app.demoPause(pacing)
    }

    private func runTelemetryTourStep(pacing: TimeInterval) {
        selectCenterTab(TabSlug.telemetry)
        XCTAssertTrue(telemetryChartZone.waitForExistence(timeout: 5.0), "Telemetry chart zone must appear")
        XCTAssertTrue(telemetryModelRingsRibbon.waitForExistence(timeout: 5.0), "Telemetry model rings must appear")
        XCTAssertTrue(telemetryAnalyticsDeck.waitForExistence(timeout: 5.0), "Telemetry analytics deck must appear")
        selectTelemetryGroupingSegment(at: 1)
        selectTelemetryGroupingSegment(at: 0)
        app.demoPause(pacing)
    }
}
