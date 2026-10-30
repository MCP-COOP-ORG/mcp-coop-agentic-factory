//
//  WorkspaceUITests.swift
//  agentic-factoryUITests
//  Features/Workspace
//  Изолированные UI-тесты центральной рабочей области Workspace: заголовок, переключатель Pipeline/Harness/Context и вертикальный сплит 30%/70% (SRP / SOLID)
//

import XCTest

final class WorkspaceUITests: BaseUITestCase {

    /// Проверяет структуру центральной колонки `Workspace`:
    /// 1. Наличие постоянного заголовка `Workspace` у левого края шапки и свитчера вкладок (`Pipeline`, `Harness`, `Context`) по центру.
    /// 2. Наличие верхней секции (30%, min 220pt), разделителя 1pt и нижней секции (70%, min 300pt).
    /// 3. Переключение вкладок `Pipeline -> Harness -> Context -> Pipeline` и обновление содержимого верхней секции.
    @MainActor
    func testWorkspaceHeaderTabsAndVerticalSplit() throws {
        let app = launchApp()

        let workspaceTitle = app.staticTexts[UITestTokens.IDs.workspaceTitle].firstMatch
        XCTAssertTrue(
            workspaceTitle.waitForExistence(timeout: UITestTokens.launchWaitTimeout),
            "Постоянный заголовок центральной рабочей области (\(UITestTokens.Titles.workspace)) должен отображаться слева в шапке"
        )

        let tabPipelineButton = app.buttons[UITestTokens.IDs.workspaceTabPipeline].firstMatch
        let tabHarnessButton = app.buttons[UITestTokens.IDs.workspaceTabHarness].firstMatch
        let tabContextButton = app.buttons[UITestTokens.IDs.workspaceTabContext].firstMatch
        XCTAssertTrue(tabPipelineButton.exists, "Вкладка \(UITestTokens.Titles.tabPipeline) должна отображаться в шапке Workspace")
        XCTAssertTrue(tabHarnessButton.exists, "Вкладка \(UITestTokens.Titles.tabHarness) должна отображаться в шапке Workspace")
        XCTAssertTrue(tabContextButton.exists, "Вкладка \(UITestTokens.Titles.tabContext) должна отображаться в шапке Workspace")
        XCTAssertLessThan(
            workspaceTitle.frame.minX,
            tabPipelineButton.frame.minX,
            "Заголовок Workspace должен находиться у левого края левее свитчера вкладок"
        )

        let workspaceTopArea = app.descendants(matching: .any)[UITestTokens.IDs.workspaceTopArea].firstMatch
        let workspaceSectionDivider = app.descendants(matching: .any)[UITestTokens.IDs.workspaceSectionDivider].firstMatch
        let workspaceBottomArea = app.descendants(matching: .any)[UITestTokens.IDs.workspaceBottomArea].firstMatch
        XCTAssertTrue(workspaceTopArea.exists, "Верхняя область Workspace (30%, min 220pt) должна отображаться")
        XCTAssertTrue(workspaceSectionDivider.exists, "Разделительная линия 1pt между верхней и нижней областями Workspace должна отображаться")
        XCTAssertTrue(workspaceBottomArea.exists, "Нижняя область Workspace (70%, min 300pt) должна отображаться")
        XCTAssertLessThan(
            workspaceTopArea.frame.minY,
            workspaceBottomArea.frame.minY,
            "Верхняя область Workspace должна находиться выше нижней области"
        )

        // Переключение вкладок верхней секции Workspace
        XCTAssertEqual(workspaceTopArea.label, UITestTokens.Titles.tabPipeline)
        tabHarnessButton.click()
        XCTAssertEqual(workspaceTopArea.label, UITestTokens.Titles.tabHarness)
        tabContextButton.click()
        XCTAssertEqual(workspaceTopArea.label, UITestTokens.Titles.tabContext)
        tabPipelineButton.click()
        XCTAssertEqual(workspaceTopArea.label, UITestTokens.Titles.tabPipeline)
    }
}
