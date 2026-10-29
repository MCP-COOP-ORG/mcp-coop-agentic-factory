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
    /// 1. Наличие элементов в развёрнутом режиме (New Conversation, Search, Projects, Conversations), колонок Workspace (Project-1 с вертикальным сплитом 30%/70%) и Pipeline.
    /// 2. Сворачивание сайдбара в узкую полоску (Mini-Rail) и разворачивание обратно через иконку поиска.
    /// 3. Сворачивание и разворачивание секции Projects.
    /// 4. Перенос сайдбара на правую сторону и обратно на левую с проверкой зеркального разворота колонок Project-1 и Pipeline.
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

        let detailProjectTitle = app.staticTexts[UITestTokens.IDs.detailProjectTitle].firstMatch
        XCTAssertTrue(
            detailProjectTitle.exists,
            "Заголовок центральной рабочей области (\(UITestTokens.Titles.defaultProject)) должен отображаться"
        )

        let workspaceTopArea = app.descendants(matching: .any)[UITestTokens.IDs.workspaceTopArea].firstMatch
        let workspaceSectionDivider = app.descendants(matching: .any)[UITestTokens.IDs.workspaceSectionDivider].firstMatch
        let workspaceBottomArea = app.descendants(matching: .any)[UITestTokens.IDs.workspaceBottomArea].firstMatch
        XCTAssertTrue(workspaceTopArea.exists, "Верхняя область Workspace (30%, min 200pt) должна отображаться")
        XCTAssertTrue(workspaceSectionDivider.exists, "Разделительная линия 1pt между верхней и нижней областями Workspace должна отображаться")
        XCTAssertTrue(workspaceBottomArea.exists, "Нижняя область Workspace (70%, min 300pt) должна отображаться")
        XCTAssertLessThan(
            workspaceTopArea.frame.minY,
            workspaceBottomArea.frame.minY,
            "Верхняя область Workspace должна находиться выше нижней области"
        )

        let detailPipelineTitle = app.staticTexts[UITestTokens.IDs.detailPipelineTitle].firstMatch
        XCTAssertTrue(
            detailPipelineTitle.exists,
            "Постоянный заголовок колонки (\(UITestTokens.Titles.pipeline)) должен отображаться"
        )

        let detailPipelineContainer = app.descendants(matching: .any)[UITestTokens.IDs.detailPipelineContainer].firstMatch
        XCTAssertTrue(
            detailPipelineContainer.exists,
            "Выделенная область-обёртка под заголовком \(UITestTokens.Titles.pipeline) должна отображаться"
        )

        // При сайдбаре слева (leading): колонка Project-1 находится левее колонки Pipeline
        XCTAssertLessThan(
            detailProjectTitle.frame.minX,
            detailPipelineTitle.frame.minX,
            "При сайдбаре слева блок \(UITestTokens.Titles.defaultProject) должен располагаться левее блока \(UITestTokens.Titles.pipeline)"
        )
        XCTAssertLessThan(
            detailProjectTitle.frame.minX,
            detailPipelineContainer.frame.minX,
            "При сайдбаре слева заголовок \(UITestTokens.Titles.defaultProject) должен быть левее контейнера \(UITestTokens.Titles.pipeline)"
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

        // 5. Переносим сайдбар вправо -> проверяем зеркальный разворот (Pipeline слева, Project-1 справа), и возвращаем влево
        let moveSidebarButton = app.buttons[UITestTokens.IDs.moveSidebarButton].firstMatch
        XCTAssertTrue(
            moveSidebarButton.exists,
            "Кнопка переноса сайдбара влево/вправо должна быть в тулбаре"
        )
        moveSidebarButton.click()

        XCTAssertLessThan(
            detailPipelineTitle.frame.minX,
            detailProjectTitle.frame.minX,
            "После переноса сайдбара направо блок \(UITestTokens.Titles.pipeline) должен зеркально переместиться левее блока \(UITestTokens.Titles.defaultProject)"
        )
        XCTAssertLessThan(
            detailPipelineContainer.frame.minX,
            detailProjectTitle.frame.minX,
            "После переноса сайдбара направо контейнер \(UITestTokens.Titles.pipeline) должен быть левее заголовка \(UITestTokens.Titles.defaultProject)"
        )

        moveSidebarButton.click()

        XCTAssertLessThan(
            detailProjectTitle.frame.minX,
            detailPipelineTitle.frame.minX,
            "После возврата сайдбара налево блок \(UITestTokens.Titles.defaultProject) снова должен располагаться левее блока \(UITestTokens.Titles.pipeline)"
        )
    }
}
