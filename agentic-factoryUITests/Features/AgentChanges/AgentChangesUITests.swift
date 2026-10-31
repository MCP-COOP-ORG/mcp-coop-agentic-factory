//
//  AgentChangesUITests.swift
//  agentic-factoryUITests
//  Features/AgentChanges
//  Изолированные UI-тесты фичи отслеживания изменённых файлов ИИ-агента (AgentChanges): карточки папок рабочей области (раскрыты по умолчанию), строки файлов с зелёными (+N) и красными (-M) счётчиками, сворачивание папок и фильтрация по статусам (SRP / SOLID)
//

import XCTest

final class AgentChangesUITests: BaseUITestCase {

    /// Проверяет, что во вкладке `Changes` отображается вертикальный поток карточек папок рабочей области (`AgentChangesView`),
    /// все папки раскрыты по умолчанию, внутри отображаются строки новых (`+N`), изменённых (`+N -M`) и удалённых (`-M`) файлов,
    /// клик по шапке папки сворачивает/разворачивает её файлы, а капсула сортировки (`All`, `Added`, `Modified`, `Deleted`) фильтрует список.
    @MainActor
    func testAgentChangesDirectoryCardsDiffCountersCollapseAndFiltering() throws {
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

        // 1. Все папки открыты по умолчанию: проверяем наличие шапок папок и строк файлов всех 3 статусов (Added, Modified, Deleted)
        let firstDirectoryHeader = app.buttons[UITestTokens.IDs.inspectorChangesFirstDirectoryHeader].firstMatch
        let secondDirectoryHeader = app.buttons[UITestTokens.IDs.inspectorChangesSecondDirectoryHeader].firstMatch
        let addedRow = app.staticTexts[UITestTokens.IDs.inspectorChangesRowAdded].firstMatch
        let modifiedRow = app.staticTexts[UITestTokens.IDs.inspectorChangesRowModified].firstMatch
        let deletedRow = app.staticTexts[UITestTokens.IDs.inspectorChangesRowDeleted].firstMatch

        XCTAssertTrue(
            firstDirectoryHeader.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "Шапка первой папки рабочей области должна отображаться"
        )
        XCTAssertTrue(secondDirectoryHeader.exists, "Шапка второй папки рабочей области должна отображаться")
        XCTAssertTrue(addedRow.exists, "Строка нового файла (Added) должна быть видна в открытой по умолчанию папке")
        XCTAssertTrue(modifiedRow.exists, "Строка изменённого файла (Modified) должна быть видна в открытой по умолчанию папке")
        XCTAssertTrue(deletedRow.exists, "Строка удалённого файла (Deleted) должна быть видна в открытой по умолчанию папке")

        // Проверяем наличие зелёных (+N) и красных (-M) счётчиков строк
        XCTAssertTrue(changesScrollView.staticTexts[UITestTokens.Titles.sampleAddedDiffCount].firstMatch.exists)
        XCTAssertTrue(changesScrollView.staticTexts[UITestTokens.Titles.sampleModifiedAddedDiffCount].firstMatch.exists)
        XCTAssertTrue(changesScrollView.staticTexts[UITestTokens.Titles.sampleModifiedDeletedDiffCount].firstMatch.exists)
        XCTAssertTrue(changesScrollView.staticTexts[UITestTokens.Titles.sampleDeletedDiffCount].firstMatch.exists)

        // 2. Сворачивание и разворачивание первой папки по клику на её шапку
        firstDirectoryHeader.click()
        XCTAssertFalse(addedRow.exists, "После клика по шапке папки вложенные файлы этой папки должны скрываться")
        XCTAssertTrue(modifiedRow.exists, "Файлы других папок должны оставаться открытыми")

        firstDirectoryHeader.click()
        XCTAssertTrue(
            addedRow.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "Повторный клик по шапке папки должен снова раскрывать её файлы"
        )

        // 3. Фильтрация по статусам в верхней капсуле сортировки (Added / Modified / Deleted / All)
        let sortAllButton = app.buttons[UITestTokens.IDs.inspectorChangesSortAll].firstMatch
        let sortAddedButton = app.buttons[UITestTokens.IDs.inspectorChangesSortAdded].firstMatch
        let sortModifiedButton = app.buttons[UITestTokens.IDs.inspectorChangesSortModified].firstMatch
        let sortDeletedButton = app.buttons[UITestTokens.IDs.inspectorChangesSortDeleted].firstMatch

        sortDeletedButton.click()
        XCTAssertTrue(deletedRow.exists, "При фильтре Deleted должна отображаться строка удалённого файла")
        XCTAssertFalse(addedRow.exists, "При фильтре Deleted новые файлы должны скрываться")
        XCTAssertFalse(modifiedRow.exists, "При фильтре Deleted модифицированные файлы должны скрываться")

        sortModifiedButton.click()
        XCTAssertTrue(modifiedRow.waitForExistence(timeout: UITestTokens.transitionWaitTimeout))
        XCTAssertFalse(addedRow.exists)
        XCTAssertFalse(deletedRow.exists)

        sortAddedButton.click()
        XCTAssertTrue(addedRow.waitForExistence(timeout: UITestTokens.transitionWaitTimeout))
        XCTAssertFalse(modifiedRow.exists)
        XCTAssertFalse(deletedRow.exists)

        sortAllButton.click()
        XCTAssertTrue(addedRow.waitForExistence(timeout: UITestTokens.transitionWaitTimeout))
        XCTAssertTrue(modifiedRow.exists)
        XCTAssertTrue(deletedRow.exists)
    }
}
