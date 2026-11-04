//
//  InspectorUITests.swift
//  agentic-factoryUITests
//  Features/Inspector
//  Изолированные UI-тесты колонки инспектора: переключатель вкладок (Logs / Changes / Artifacts) в шапке, центрированная капсула сортировки в каждой вкладке и переключение контента внутри карточки (SRP / SOLID)
//

import XCTest

final class InspectorUITests: BaseUITestCase {

    /// Проверяет, что в шапке инспектора расположен 3-вкладочный пикер (`Logs`, `Changes`, `Artifacts`),
    /// а внутри карточки (`inspector.container`) у каждой вкладки сверху отображается центрированная капсульная сортировка
    /// с первой кнопкой «All» (Сброс сортировки) и переключением критериев фильтрации.
    @MainActor
    func testInspectorTabsAndContainerContentSwitching() throws {
        let app = launchApp()

        let tabPicker = app.descendants(matching: .any)[UITestTokens.IDs.inspectorTabPicker].firstMatch
        let logsTabButton = app.buttons[UITestTokens.IDs.inspectorTabLogs].firstMatch
        let changesTabButton = app.buttons[UITestTokens.IDs.inspectorTabChanges].firstMatch
        let artifactsTabButton = app.buttons[UITestTokens.IDs.inspectorTabArtifacts].firstMatch
        let inspectorContainer = app.descendants(matching: .any)[UITestTokens.IDs.inspectorContainer].firstMatch

        XCTAssertTrue(
            tabPicker.waitForExistence(timeout: UITestTokens.launchWaitTimeout),
            "Переключатель вкладок инспектора должен отображаться в шапке"
        )
        XCTAssertTrue(logsTabButton.exists, "Кнопка вкладки Logs должна существовать")
        XCTAssertTrue(changesTabButton.exists, "Кнопка вкладки Changes должна существовать")
        XCTAssertTrue(artifactsTabButton.exists, "Кнопка вкладки Artifacts должна существовать")
        XCTAssertTrue(inspectorContainer.exists, "Контейнер инспектора должен отображаться")

        // 1. По умолчанию выбрана вкладка Logs, а внутри неё — первая кнопка сортировки All и скролл-список логов
        let logsSortBar = app.descendants(matching: .any)[UITestTokens.IDs.inspectorLogsSortBar].firstMatch
        let logsSortAllButton = app.buttons[UITestTokens.IDs.inspectorLogsSortAll].firstMatch
        let logsSortErrorButton = app.buttons[UITestTokens.IDs.inspectorLogsSortError].firstMatch
        let logsScrollView = app.descendants(matching: .any)[UITestTokens.IDs.inspectorLogsScrollView].firstMatch

        XCTAssertTrue(logsSortBar.exists, "Капсульная панель сортировки логов должна отображаться")
        XCTAssertTrue(logsSortAllButton.exists, "Первая кнопка сброса сортировки All должна существовать в Logs")
        XCTAssertTrue(logsSortErrorButton.exists, "Кнопка фильтрации Errors должна существовать в Logs")
        XCTAssertTrue(logsScrollView.exists, "Скролл-область вкладки Logs должна существовать")

        // Выбираем фильтр Errors в капсуле сортировки Logs, затем сбрасываем обратно на All
        logsSortErrorButton.click()
        logsSortAllButton.click()

        // 2. Переключаемся на вкладку Changes и проверяем её капсулу сортировки (All / Added / Modified / Deleted) и скролл-список папок
        changesTabButton.click()
        let changesSortBar = app.descendants(matching: .any)[UITestTokens.IDs.inspectorChangesSortBar].firstMatch
        let changesSortAllButton = app.buttons[UITestTokens.IDs.inspectorChangesSortAll].firstMatch
        let changesSortModifiedButton = app.buttons[UITestTokens.IDs.inspectorChangesSortModified].firstMatch
        let changesSortDeletedButton = app.buttons[UITestTokens.IDs.inspectorChangesSortDeleted].firstMatch
        let changesScrollView = app.descendants(matching: .any)[UITestTokens.IDs.inspectorChangesScrollView].firstMatch

        XCTAssertTrue(changesSortBar.waitForExistence(timeout: UITestTokens.transitionWaitTimeout))
        XCTAssertTrue(changesSortAllButton.exists, "Первая кнопка сброса сортировки All должна существовать в Changes")
        XCTAssertTrue(changesSortModifiedButton.exists, "Кнопка фильтрации Modified Files должна существовать в Changes")
        XCTAssertTrue(changesSortDeletedButton.exists, "Кнопка фильтрации Deleted Files должна существовать в Changes")
        XCTAssertTrue(changesScrollView.exists, "Скролл-область вкладки Changes должна существовать")

        changesSortModifiedButton.click()
        changesSortAllButton.click()

        // 3. Переключаемся на вкладку Artifacts и проверяем её капсулу сортировки (All / Plans / Walkthroughs / Images / Attachments), скролл-список групп категорий и кнопку + Add Context в композере
        artifactsTabButton.click()
        let artifactsSortBar = app.descendants(matching: .any)[UITestTokens.IDs.inspectorArtifactsSortBar].firstMatch
        let artifactsSortAllButton = app.buttons[UITestTokens.IDs.inspectorArtifactsSortAll].firstMatch
        let artifactsSortWalkthroughButton = app.buttons[UITestTokens.IDs.inspectorArtifactsSortWalkthrough].firstMatch
        let artifactsScrollView = app.descendants(matching: .any)[UITestTokens.IDs.inspectorArtifactsScrollView].firstMatch
        let addContextMenuButton = app.descendants(matching: .any)[UITestTokens.IDs.workspacePromptAddContextMenu].firstMatch

        XCTAssertTrue(artifactsSortBar.waitForExistence(timeout: UITestTokens.transitionWaitTimeout))
        XCTAssertTrue(artifactsSortAllButton.exists, "Первая кнопка сброса сортировки All должна существовать в Artifacts")
        XCTAssertTrue(artifactsSortWalkthroughButton.exists, "Кнопка фильтрации Walkthroughs должна существовать в Artifacts")
        XCTAssertTrue(artifactsScrollView.exists, "Скролл-область вкладки Artifacts должна существовать")
        XCTAssertTrue(addContextMenuButton.exists, "Кнопка + Add Context должна существовать в нижней панели композера промпта")

        artifactsSortWalkthroughButton.click()
        artifactsSortAllButton.click()

        // 4. Возвращаемся на вкладку Logs
        logsTabButton.click()
        XCTAssertTrue(logsSortBar.waitForExistence(timeout: UITestTokens.transitionWaitTimeout))
        XCTAssertTrue(logsScrollView.exists)
    }
}
