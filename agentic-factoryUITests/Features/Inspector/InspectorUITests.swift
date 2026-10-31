//
//  InspectorUITests.swift
//  agentic-factoryUITests
//  Features/Inspector
//  Изолированные UI-тесты колонки инспектора: переключатель вкладок Logs/Changes/Artifacts, капсульная сортировка и контентная область (SRP / SOLID)
//

import XCTest

final class InspectorUITests: BaseUITestCase {

    /// Проверяет панель инспектора (`Inspector`, 30% ширины рабочего пространства, min 200pt):
    /// 1. Наличие вкладок `Logs`, `Changes`, `Artifacts` в шапке инспектора и карточки `inspectorContainer`.
    /// 2. Наличие капсульной панели сортировки сверху в каждой вкладке (первая кнопка — всегда сброс `All`).
    /// 3. Переключение критериев сортировки, сброс на `All` и сохранение выбранного фильтра при переключении вкладок.
    @MainActor
    func testInspectorTabsAndContainerContentSwitching() throws {
        let app = launchApp()

        let inspectorTabLogsButton = app.buttons[UITestTokens.IDs.inspectorTabLogs].firstMatch
        let inspectorTabChangesButton = app.buttons[UITestTokens.IDs.inspectorTabChanges].firstMatch
        let inspectorTabArtifactsButton = app.buttons[UITestTokens.IDs.inspectorTabArtifacts].firstMatch

        XCTAssertTrue(
            inspectorTabLogsButton.waitForExistence(timeout: UITestTokens.launchWaitTimeout),
            "Вкладка \(UITestTokens.Titles.logs) должна отображаться в панели инспектора"
        )
        XCTAssertTrue(inspectorTabChangesButton.exists, "Вкладка \(UITestTokens.Titles.changes) должна отображаться в панели инспектора")
        XCTAssertTrue(inspectorTabArtifactsButton.exists, "Вкладка \(UITestTokens.Titles.artifacts) должна отображаться в панели инспектора")

        let inspectorContainer = app.descendants(matching: .any)[UITestTokens.IDs.inspectorContainer].firstMatch
        XCTAssertTrue(
            inspectorContainer.exists,
            "Выделенная область-обёртка под свитчером панели инспектора должна отображаться"
        )

        // 1. Вкладка Logs: проверяем панель сортировки, выбор фильтра Errors и контентную область
        XCTAssertEqual(inspectorContainer.label, UITestTokens.Titles.logs)
        let logsSortAllButton = app.buttons[UITestTokens.IDs.inspectorLogsSortAll].firstMatch
        let logsSortErrorButton = app.buttons[UITestTokens.IDs.inspectorLogsSortError].firstMatch
        let logsContent = app.descendants(matching: .any)[UITestTokens.IDs.inspectorLogsContent].firstMatch

        XCTAssertTrue(logsSortAllButton.exists, "Первая кнопка сброса сортировки All должна отображаться во вкладке Logs")
        XCTAssertTrue(logsSortErrorButton.exists, "Кнопка сортировки Errors должна отображаться во вкладке Logs")
        XCTAssertEqual(logsContent.label, UITestTokens.Titles.sortAll)

        logsSortErrorButton.click()
        XCTAssertEqual(logsContent.label, UITestTokens.Titles.sortLogsError)

        // 2. Вкладка Changes: проверяем панель сортировки и выбор Modified Files
        inspectorTabChangesButton.click()
        XCTAssertEqual(inspectorContainer.label, UITestTokens.Titles.changes)
        let changesSortAllButton = app.buttons[UITestTokens.IDs.inspectorChangesSortAll].firstMatch
        let changesSortModifiedButton = app.buttons[UITestTokens.IDs.inspectorChangesSortModified].firstMatch
        let changesContent = app.descendants(matching: .any)[UITestTokens.IDs.inspectorChangesContent].firstMatch

        XCTAssertTrue(changesSortAllButton.exists, "Первая кнопка сброса сортировки All должна отображаться во вкладке Changes")
        XCTAssertEqual(changesContent.label, UITestTokens.Titles.sortAll)
        changesSortModifiedButton.click()
        XCTAssertEqual(changesContent.label, UITestTokens.Titles.sortChangesModified)

        // 3. Вкладка Artifacts: проверяем панель сортировки и выбор Walkthroughs
        inspectorTabArtifactsButton.click()
        XCTAssertEqual(inspectorContainer.label, UITestTokens.Titles.artifacts)
        let artifactsSortAllButton = app.buttons[UITestTokens.IDs.inspectorArtifactsSortAll].firstMatch
        let artifactsSortWalkthroughButton = app.buttons[UITestTokens.IDs.inspectorArtifactsSortWalkthrough].firstMatch
        let artifactsContent = app.descendants(matching: .any)[UITestTokens.IDs.inspectorArtifactsContent].firstMatch

        XCTAssertTrue(artifactsSortAllButton.exists, "Первая кнопка сброса сортировки All должна отображаться во вкладке Artifacts")
        XCTAssertEqual(artifactsContent.label, UITestTokens.Titles.sortAll)
        artifactsSortWalkthroughButton.click()
        XCTAssertEqual(artifactsContent.label, UITestTokens.Titles.sortArtifactsWalkthrough)

        // 4. Возврат во вкладку Logs: выбранный фильтр Errors сохранился, клик по первой кнопке All сбрасывает сортировку
        inspectorTabLogsButton.click()
        XCTAssertEqual(inspectorContainer.label, UITestTokens.Titles.logs)
        XCTAssertEqual(logsContent.label, UITestTokens.Titles.sortLogsError)

        logsSortAllButton.click()
        XCTAssertEqual(logsContent.label, UITestTokens.Titles.sortAll)
    }
}
