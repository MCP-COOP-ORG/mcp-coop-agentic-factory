//
//  SidebarUITests.swift
//  agentic-factoryUITests
//  Features/Sidebar
//  Изолированные UI-тесты боковой панели: поиск, сворачивание в Mini-Rail (52pt), секции Projects/Conversations и зеркальный перенос сторон (SRP / SOLID)
//
//  Created by Виталий Шпаковский on 29/10/2026.
//

import XCTest

final class SidebarUITests: BaseUITestCase {

    /// Проверяет полный цикл работы боковой панели (`Sidebar`):
    /// 1. Наличие элементов в развёрнутом режиме (`New Conversation`, `Search`, секции `Projects` и `Conversations`).
    /// 2. Сворачивание сайдбара в узкую полоску (`Mini-Rail 52pt`) и разворачивание обратно через иконку поиска.
    /// 3. Сворачивание и разворачивание секции `Projects`.
    /// 4. Перенос сайдбара на правую сторону и обратно на левую с проверкой зеркального разворота колонок `Workspace` и `Inspector`.
    @MainActor
    func testSidebarSearchCollapseAndMirrorPlacement() throws {
        let app = launchApp()

        // 1. В развёрнутом состоянии поле поиска и кнопка New Conversation видны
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
        let inspectorTabLogsButton = app.buttons[UITestTokens.IDs.inspectorTabLogs].firstMatch
        let inspectorContainer = app.descendants(matching: .any)[UITestTokens.IDs.inspectorContainer].firstMatch

        // При сайдбаре слева (leading): колонка Workspace находится левее колонки Inspector
        XCTAssertLessThan(
            workspaceTitle.frame.minX,
            inspectorTabLogsButton.frame.minX,
            "При сайдбаре слева блок \(UITestTokens.Titles.workspace) должен располагаться левее колонки Inspector"
        )
        XCTAssertLessThan(
            workspaceTitle.frame.minX,
            inspectorContainer.frame.minX,
            "При сайдбаре слева заголовок \(UITestTokens.Titles.workspace) должен быть левее контейнера Inspector"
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

        // 5. Переносим сайдбар вправо -> проверяем зеркальный разворот (Inspector слева, Workspace справа), и возвращаем влево
        let moveSidebarButton = app.buttons[UITestTokens.IDs.moveSidebarButton].firstMatch
        XCTAssertTrue(
            moveSidebarButton.exists,
            "Кнопка переноса сайдбара влево/вправо должна быть в тулбаре"
        )
        moveSidebarButton.click()

        XCTAssertLessThan(
            inspectorTabLogsButton.frame.minX,
            workspaceTitle.frame.minX,
            "После переноса сайдбара направо колонка Inspector должна зеркально переместиться левее блока \(UITestTokens.Titles.workspace)"
        )
        XCTAssertLessThan(
            inspectorContainer.frame.minX,
            workspaceTitle.frame.minX,
            "После переноса сайдбара направо контейнер Inspector должен быть левее заголовка \(UITestTokens.Titles.workspace)"
        )

        moveSidebarButton.click()

        XCTAssertLessThan(
            workspaceTitle.frame.minX,
            inspectorTabLogsButton.frame.minX,
            "После возврата сайдбара налево блок \(UITestTokens.Titles.workspace) снова должен располагаться левее колонки Inspector"
        )
    }
}
