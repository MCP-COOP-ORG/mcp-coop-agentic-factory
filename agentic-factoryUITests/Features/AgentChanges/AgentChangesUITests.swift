//
//  AgentChangesUITests.swift
//  agentic-factoryUITests
//  Features/AgentChanges
//  Изолированные UI-тесты фичи отслеживания изменённых файлов ИИ-агента (AgentChanges): честное пустое состояние без фейковых моков в свежей Scratch-сессии (AC-1), капсула сортировки (All, Added, Modified, Deleted) и скролл-контейнер (SRP / SOLID)
//

import XCTest

final class AgentChangesUITests: BaseUITestCase {

    /// Проверяет, что во вкладке `Changes` отображается капсульная панель фильтрации (`All`, `Added`, `Modified`, `Deleted`)
    /// и скролл-контейнер (`inspectorChangesScrollView`), переключение всех кнопок сортировки работает штатно,
    /// а в чистой стартовой `Scratch`-сессии отсутствуют фейковые демо-моки (`AC-1`).
    @MainActor
    func testAgentChangesHonestEmptyRuntimeStateAndSortBarSwitching() throws {
        let app = launchApp()

        let changesTabButton = app.buttons[UITestTokens.IDs.inspectorTabChanges].firstMatch
        XCTAssertTrue(
            changesTabButton.waitForExistence(timeout: UITestTokens.launchWaitTimeout),
            "Кнопка вкладки Changes должна отображаться в шапке инспектора"
        )
        changesTabButton.click()

        let changesSortBar = app.descendants(matching: .any)[UITestTokens.IDs.inspectorChangesSortBar].firstMatch
        let changesScrollView = app.descendants(matching: .any)[UITestTokens.IDs.inspectorChangesScrollView].firstMatch

        XCTAssertTrue(
            changesSortBar.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "Капсульная панель сортировки во вкладке Changes должна отображаться"
        )
        XCTAssertTrue(
            changesScrollView.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "Скролл-контейнер карточек папок должен отображаться во вкладке Changes"
        )

        // 1. В чистой стартовой Scratch-сессии фейковые демо-папки и строки моков НЕ должны отображаться (AC-1)
        let firstDirectoryHeader = app.buttons[UITestTokens.IDs.inspectorChangesFirstDirectoryHeader].firstMatch
        let secondDirectoryHeader = app.buttons[UITestTokens.IDs.inspectorChangesSecondDirectoryHeader].firstMatch
        let addedRow = app.staticTexts[UITestTokens.IDs.inspectorChangesRowAdded].firstMatch
        let modifiedRow = app.staticTexts[UITestTokens.IDs.inspectorChangesRowModified].firstMatch
        let deletedRow = app.staticTexts[UITestTokens.IDs.inspectorChangesRowDeleted].firstMatch

        XCTAssertFalse(
            firstDirectoryHeader.exists,
            "Демо-шапка первой папки не должна отображаться в чистой рантайм-сессии (AC-1)"
        )
        XCTAssertFalse(
            secondDirectoryHeader.exists,
            "Демо-шапка второй папки не должна отображаться в чистой рантайм-сессии (AC-1)"
        )
        XCTAssertFalse(addedRow.exists, "Фейковая строка Added не должна отображаться в чистой рантайм-сессии (AC-1)")
        XCTAssertFalse(modifiedRow.exists, "Фейковая строка Modified не должна отображаться в чистой рантайм-сессии (AC-1)")
        XCTAssertFalse(deletedRow.exists, "Фейковая строка Deleted не должна отображаться в чистой рантайм-сессии (AC-1)")

        // 2. Переключение всех кнопок фильтрации в верхней капсуле сортировки (All / Added / Modified / Deleted)
        let sortAllButton = app.buttons[UITestTokens.IDs.inspectorChangesSortAll].firstMatch
        let sortAddedButton = app.buttons[UITestTokens.IDs.inspectorChangesSortAdded].firstMatch
        let sortModifiedButton = app.buttons[UITestTokens.IDs.inspectorChangesSortModified].firstMatch
        let sortDeletedButton = app.buttons[UITestTokens.IDs.inspectorChangesSortDeleted].firstMatch

        XCTAssertTrue(sortAllButton.exists, "Кнопка сброса фильтра All должна отображаться в капсуле Changes")
        XCTAssertTrue(sortAddedButton.exists, "Кнопка фильтра Added должна отображаться в капсуле Changes")
        XCTAssertTrue(sortModifiedButton.exists, "Кнопка фильтра Modified должна отображаться в капсуле Changes")
        XCTAssertTrue(sortDeletedButton.exists, "Кнопка фильтра Deleted должна отображаться в капсуле Changes")

        sortDeletedButton.click()
        XCTAssertFalse(deletedRow.exists)

        sortModifiedButton.click()
        XCTAssertFalse(modifiedRow.exists)

        sortAddedButton.click()
        XCTAssertFalse(addedRow.exists)

        sortAllButton.click()
        XCTAssertTrue(changesScrollView.exists)
    }
}
