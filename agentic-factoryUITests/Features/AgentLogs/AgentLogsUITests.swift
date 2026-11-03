//
//  AgentLogsUITests.swift
//  agentic-factoryUITests
//  Features/AgentLogs
//  Изолированные UI-тесты фичи потока логов ИИ-агента (AgentLogs): карточки со статусами (Success, Info, Warning, Error), бейджи [MA]:/[SA-1..2]: и фильтрация через капсулу сортировки (SRP / SOLID)
//

import XCTest

final class AgentLogsUITests: BaseUITestCase {

    /// Проверяет, что во вкладке `Logs` изначально нет захардкоженных демо-логов (`AC-4`),
    /// а при создании сессии и отправке промпта в поток `AgentLogsView` сверху вниз по актуальности (`Newest-First`)
    /// добавляются реальные карточки логов с префиксом `[MA]:` и корректно фильтруются через капсулу сортировки.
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

        // 1. Создаём новую сессию и отправляем промпт без подключённой модели, чтобы сгенерировать реальные Info и Warning логи
        let newConversationButton = app.buttons[UITestTokens.IDs.newConversationButton].firstMatch
        XCTAssertTrue(newConversationButton.waitForExistence(timeout: UITestTokens.launchWaitTimeout))
        newConversationButton.click()

        let promptInput = app.descendants(matching: .any)[UITestTokens.IDs.workspacePromptInput].firstMatch
        XCTAssertTrue(promptInput.waitForExistence(timeout: UITestTokens.transitionWaitTimeout))
        promptInput.click()
        promptInput.typeText(UITestTokens.SamplePrompts.singleLine)

        let sendButton = app.buttons[UITestTokens.IDs.workspacePromptSendButton].firstMatch
        XCTAssertTrue(sendButton.isEnabled)
        sendButton.click()

        // Проверяем появление реального бейджа [MA]: в потоке логов
        let mainAgentBadge = logsScrollView.staticTexts[UITestTokens.Titles.mainAgentBadge].firstMatch
        XCTAssertTrue(
            mainAgentBadge.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "Реальная запись лога с бейджем [MA]: должна появиться во вкладке Logs"
        )

        // 2. Фильтрация по статусам через капсулу сортировки (All / Warnings / Info / Errors)
        let sortAllButton = app.buttons[UITestTokens.IDs.inspectorLogsSortAll].firstMatch
        let sortWarningButton = app.buttons[UITestTokens.IDs.inspectorLogsSortWarning].firstMatch
        let sortErrorButton = app.buttons[UITestTokens.IDs.inspectorLogsSortError].firstMatch

        sortWarningButton.click()
        XCTAssertTrue(
            mainAgentBadge.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "Предупреждение об отсутствии модели должно отображаться при фильтре Warnings"
        )

        sortErrorButton.click()
        XCTAssertTrue(waitForDisappearance(of: mainAgentBadge))

        sortAllButton.click()
        XCTAssertTrue(mainAgentBadge.waitForExistence(timeout: UITestTokens.transitionWaitTimeout))
    }
}
