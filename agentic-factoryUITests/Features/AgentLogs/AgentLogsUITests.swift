//
//  AgentLogsUITests.swift
//  agentic-factoryUITests
//  Features/AgentLogs
//  Изолированные UI-тесты фичи потока логов ИИ-агента (AgentLogs): карточки со статусами (Success, Info, Warning, Error), бейджи [MA]:/[SA-1..2]: и фильтрация через капсулу сортировки (SRP / SOLID)
//

import XCTest

final class AgentLogsUITests: BaseUITestCase {

    /// Проверяет, что во вкладке `Logs` отображается вертикальный поток карточек логов (`AgentLogsView`),
    /// карточки содержат префиксы `[MA]:` и `[SA-1..2]:`, а клики по фильтрам в верхней капсуле сортировки
    /// (`All`, `Success`, `Info`, `Warnings`, `Errors`) корректно фильтруют и восстанавливают поток логов.
    @MainActor
    func testAgentLogsStreamOrderActorBadgesAndStatusFiltering() throws {
        let app = launchApp()

        let logsSortBar = app.descendants(matching: .any)[UITestTokens.IDs.inspectorLogsSortBar].firstMatch
        let logsScrollView = app.descendants(matching: .any)[UITestTokens.IDs.inspectorLogsScrollView].firstMatch

        XCTAssertTrue(
            logsSortBar.waitForExistence(timeout: UITestTokens.launchWaitTimeout),
            "Капсульная панель сортировки логов должна отображаться"
        )
        XCTAssertTrue(
            logsScrollView.waitForExistence(timeout: UITestTokens.launchWaitTimeout),
            "Скролл-контейнер потока логов должен отображаться во вкладке Logs"
        )

        // 1. В режиме All (по умолчанию) отображаются карточки всех 4 статусов (14 перемешанных логов)
        let infoRow = app.staticTexts[UITestTokens.IDs.inspectorLogsRowInfo].firstMatch
        let successRow = app.staticTexts[UITestTokens.IDs.inspectorLogsRowSuccess].firstMatch
        let warningRow = app.staticTexts[UITestTokens.IDs.inspectorLogsRowWarning].firstMatch
        let errorRow = app.staticTexts[UITestTokens.IDs.inspectorLogsRowError].firstMatch

        XCTAssertTrue(
            infoRow.waitForExistence(timeout: UITestTokens.launchWaitTimeout),
            "Карточка лога Info должна отображаться в режиме All"
        )
        XCTAssertTrue(successRow.exists, "Карточка лога Success должна отображаться в режиме All")
        XCTAssertTrue(warningRow.exists, "Карточка лога Warning должна отображаться в режиме All")
        XCTAssertTrue(errorRow.exists, "Карточка лога Error должна отображаться в режиме All")

        // Проверяем наличие бейджей [MA]: и [SA-1..2]: в потоке логов
        XCTAssertTrue(logsScrollView.staticTexts[UITestTokens.Titles.mainAgentBadge].firstMatch.exists)
        XCTAssertTrue(logsScrollView.staticTexts[UITestTokens.Titles.subAgent1Badge].firstMatch.exists)
        XCTAssertTrue(logsScrollView.staticTexts[UITestTokens.Titles.subAgent2Badge].firstMatch.exists)

        // Проверяем порядок сверху вниз (Y-координата первой карточки меньше следующей)
        XCTAssertLessThan(infoRow.frame.minY, successRow.frame.minY)
        XCTAssertLessThan(successRow.frame.minY, warningRow.frame.minY)
        XCTAssertLessThan(warningRow.frame.minY, errorRow.frame.minY)

        // 2. Фильтрация по статусу Errors — остаётся только карточка Error
        let sortAllButton = app.buttons[UITestTokens.IDs.inspectorLogsSortAll].firstMatch
        let sortSuccessButton = app.buttons[UITestTokens.IDs.inspectorLogsSortSuccess].firstMatch
        let sortWarningButton = app.buttons[UITestTokens.IDs.inspectorLogsSortWarning].firstMatch
        let sortErrorButton = app.buttons[UITestTokens.IDs.inspectorLogsSortError].firstMatch

        sortErrorButton.click()
        XCTAssertTrue(errorRow.exists, "Карточка Error должна оставаться видимой при фильтре Errors")
        XCTAssertFalse(successRow.exists, "Карточка Success должна скрываться при фильтре Errors")
        XCTAssertFalse(infoRow.exists, "Карточка Info должна скрываться при фильтре Errors")
        XCTAssertFalse(warningRow.exists, "Карточка Warning должна скрываться при фильтре Errors")

        // 3. Фильтрация по статусу Warnings — остаётся только карточка Warning
        sortWarningButton.click()
        XCTAssertTrue(warningRow.waitForExistence(timeout: UITestTokens.transitionWaitTimeout))
        XCTAssertFalse(errorRow.exists)
        XCTAssertFalse(successRow.exists)

        // 4. Фильтрация по статусу Success — остаётся только карточка Success
        sortSuccessButton.click()
        XCTAssertTrue(successRow.waitForExistence(timeout: UITestTokens.transitionWaitTimeout))
        XCTAssertFalse(warningRow.exists)

        // 5. Сброс фильтрации кнопкой All — все 4 базовые карточки снова в списке
        sortAllButton.click()
        XCTAssertTrue(infoRow.waitForExistence(timeout: UITestTokens.transitionWaitTimeout))
        XCTAssertTrue(successRow.exists)
        XCTAssertTrue(warningRow.exists)
        XCTAssertTrue(errorRow.exists)
    }
}
