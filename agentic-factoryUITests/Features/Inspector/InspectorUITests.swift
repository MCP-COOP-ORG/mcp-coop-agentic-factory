//
//  InspectorUITests.swift
//  agentic-factoryUITests
//  Features/Inspector
//  Изолированные UI-тесты колонки инспектора: переключатель вкладок Logs/Changes/Artifacts и контейнер контента (SRP / SOLID)
//

import XCTest

final class InspectorUITests: BaseUITestCase {

    /// Проверяет панель инспектора (`Inspector`, 30% ширины рабочего пространства, min 200pt):
    /// 1. Наличие вкладок `Logs`, `Changes`, `Artifacts` в шапке инспектора.
    /// 2. Наличие выделенной карточки-контейнера `inspectorContainer`.
    /// 3. Переключение вкладок `Logs -> Changes -> Artifacts -> Logs` и реактивное обновление контента внутри контейнера.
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

        XCTAssertEqual(inspectorContainer.label, UITestTokens.Titles.logs)
        inspectorTabChangesButton.click()
        XCTAssertEqual(inspectorContainer.label, UITestTokens.Titles.changes)
        inspectorTabArtifactsButton.click()
        XCTAssertEqual(inspectorContainer.label, UITestTokens.Titles.artifacts)
        inspectorTabLogsButton.click()
        XCTAssertEqual(inspectorContainer.label, UITestTokens.Titles.logs)
    }
}
