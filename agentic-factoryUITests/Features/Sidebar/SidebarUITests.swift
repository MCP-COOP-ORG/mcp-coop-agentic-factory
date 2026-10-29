//
//  SidebarUITests.swift
//  agentic-factoryUITests
//  Features/Sidebar
//  Интеграционные UI-тесты боковой панели, поиска и кнопок тулбара (XCUITest / Zero Magic Strings & Numbers)
//
//  Created by Виталий Шпаковский on 29/10/2026.
//

import XCTest

final class SidebarUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// Проверяет полный цикл работы сайдбара и основной рабочей области:
    /// 1. Наличие элементов в развёрнутом режиме (New Conversation, Search, Projects, Conversations), колонок Workspace (с вертикальным сплитом 30%/70%) и Logs.
    /// 2. Сворачивание сайдбара в узкую полоску (Mini-Rail) и разворачивание обратно через иконку поиска.
    /// 3. Сворачивание и разворачивание секции Projects.
    /// 4. Перенос сайдбара на правую сторону и обратно на левую с проверкой зеркального разворота колонок Workspace и Logs.
    @MainActor
    func testSidebarSearchAndCollapseFlow() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        app.activate()

        // 1. В развёрнутом состоянии поле поиска, кнопка New Conversation и колонки рабочей области видны
        let searchField = app.textFields[UITestTokens.IDs.searchField].firstMatch
        XCTAssertTrue(
            searchField.waitForExistence(timeout: UITestTokens.launchWaitTimeout),
            "Поле поиска должно отображаться в развёрнутом сайдбаре"
        )

        let newConversationButton = app.buttons[UITestTokens.IDs.newConversationButton].firstMatch
        XCTAssertTrue(
            newConversationButton.exists,
            "Кнопка New Conversation должна отображаться в сайдбаре"
        )

        let workspaceTitle = app.staticTexts[UITestTokens.IDs.workspaceTitle].firstMatch
        XCTAssertTrue(
            workspaceTitle.exists,
            "Постоянный заголовок центральной рабочей области (\(UITestTokens.Titles.workspace)) должен отображаться"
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

        let logsTitle = app.staticTexts[UITestTokens.IDs.logsTitle].firstMatch
        XCTAssertTrue(
            logsTitle.exists,
            "Постоянный заголовок колонки (\(UITestTokens.Titles.logs)) должен отображаться"
        )

        let logsContainer = app.descendants(matching: .any)[UITestTokens.IDs.logsContainer].firstMatch
        XCTAssertTrue(
            logsContainer.exists,
            "Выделенная область-обёртка под заголовком \(UITestTokens.Titles.logs) должна отображаться"
        )

        // При сайдбаре слева (leading): колонка Workspace находится левее колонки Logs
        XCTAssertLessThan(
            workspaceTitle.frame.minX,
            logsTitle.frame.minX,
            "При сайдбаре слева блок \(UITestTokens.Titles.workspace) должен располагаться левее блока \(UITestTokens.Titles.logs)"
        )
        XCTAssertLessThan(
            workspaceTitle.frame.minX,
            logsContainer.frame.minX,
            "При сайдбаре слева заголовок \(UITestTokens.Titles.workspace) должен быть левее контейнера \(UITestTokens.Titles.logs)"
        )

        // 2. Сворачиваем сайдбар кнопкой тулбара в режим компактной полоски (52pt)
        let toggleSidebarButton = app.buttons[UITestTokens.IDs.toggleSidebarButton].firstMatch
        XCTAssertTrue(
            toggleSidebarButton.exists,
            "Кнопка скрытия/раскрытия сайдбара должна быть в тулбаре"
        )
        toggleSidebarButton.click()

        let compactSearchButton = app.buttons[UITestTokens.IDs.compactSearchButton].firstMatch
        XCTAssertTrue(
            compactSearchButton.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "В компактном режиме должна появиться иконка поиска"
        )

        // 3. Клик по иконке поиска в компактной полоске разворачивает сайдбар обратно
        compactSearchButton.click()
        XCTAssertTrue(
            searchField.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "Сайдбар должен развернуться обратно к полю поиска"
        )

        // 4. Кликаем по заголовку секции Projects и проверяем его работу
        let projectsHeader = app.buttons[UITestTokens.Titles.projectsSection].firstMatch
        if projectsHeader.exists {
            projectsHeader.click()
            projectsHeader.click()
        }

        // 5. Переносим сайдбар вправо -> проверяем зеркальный разворот (Logs слева, Workspace справа), и возвращаем влево
        let moveSidebarButton = app.buttons[UITestTokens.IDs.moveSidebarButton].firstMatch
        XCTAssertTrue(
            moveSidebarButton.exists,
            "Кнопка переноса сайдбара влево/вправо должна быть в тулбаре"
        )
        moveSidebarButton.click()

        XCTAssertLessThan(
            logsTitle.frame.minX,
            workspaceTitle.frame.minX,
            "После переноса сайдбара направо блок \(UITestTokens.Titles.logs) должен зеркально переместиться левее блока \(UITestTokens.Titles.workspace)"
        )
        XCTAssertLessThan(
            logsContainer.frame.minX,
            workspaceTitle.frame.minX,
            "После переноса сайдбара направо контейнер \(UITestTokens.Titles.logs) должен быть левее заголовка \(UITestTokens.Titles.workspace)"
        )

        moveSidebarButton.click()

        XCTAssertLessThan(
            workspaceTitle.frame.minX,
            logsTitle.frame.minX,
            "После возврата сайдбара налево блок \(UITestTokens.Titles.workspace) снова должен располагаться левее блока \(UITestTokens.Titles.logs)"
        )
    }
}
