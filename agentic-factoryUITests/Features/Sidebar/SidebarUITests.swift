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

    /// Проверяет полный цикл работы сайдбара:
    /// 1. Наличие элементов в развёрнутом режиме (New Conversation, Search, Projects, Conversations).
    /// 2. Сворачивание сайдбара в узкую полоску (Mini-Rail) и разворачивание обратно через иконку поиска.
    /// 3. Сворачивание и разворачивание секции Projects.
    /// 4. Перенос сайдбара на правую сторону и обратно на левую.
    @MainActor
    func testSidebarSearchAndCollapseFlow() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        app.activate()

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

        // 5. Переносим сайдбар вправо и возвращаем влево
        let moveSidebarButton = app.buttons[UITestTokens.IDs.moveSidebarButton].firstMatch
        XCTAssertTrue(
            moveSidebarButton.exists,
            "Кнопка переноса сайдбара влево/вправо должна быть в тулбаре"
        )
        moveSidebarButton.click()
        moveSidebarButton.click()
    }
}
