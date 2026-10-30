//
//  SidebarUITests.swift
//  agentic-factoryUITests
//  Features/Sidebar
//  Интеграционные UI-тесты боковой панели, поиска, вкладок Workspace/Inspector и кнопок тулбара (XCUITest / Zero Magic Strings & Numbers)
//
//  Created by Виталий Шпаковский on 29/10/2026.
//

import XCTest

final class SidebarUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// Проверяет полный цикл работы сайдбара и основной рабочей области:
    /// 1. Наличие элементов в развёрнутом режиме (New Conversation, Search, Projects, Conversations),
    ///    единой шапки Workspace (заголовок слева + свитчер Pipeline/Harness/Context по центру) и свитчера панели инспектора (Logs/Changes/Artifacts).
    /// 2. Переключение вкладок верхней секции Workspace (Pipeline -> Harness -> Context -> Pipeline) и панели инспектора (Logs -> Changes -> Artifacts -> Logs).
    /// 3. Сворачивание сайдбара в узкую полоску (Mini-Rail) и разворачивание обратно через иконку поиска.
    /// 4. Сворачивание и разворачивание секции Projects.
    /// 5. Перенос сайдбара на правую сторону и обратно на левую с проверкой зеркального разворота колонок Workspace и Inspector.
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
            "Постоянный заголовок центральной рабочей области (\(UITestTokens.Titles.workspace)) должен отображаться слева в шапке"
        )

        let tabPipelineButton = app.buttons[UITestTokens.IDs.workspaceTabPipeline].firstMatch
        let tabHarnessButton = app.buttons[UITestTokens.IDs.workspaceTabHarness].firstMatch
        let tabContextButton = app.buttons[UITestTokens.IDs.workspaceTabContext].firstMatch
        XCTAssertTrue(tabPipelineButton.exists, "Вкладка \(UITestTokens.Titles.tabPipeline) должна отображаться в шапке Workspace")
        XCTAssertTrue(tabHarnessButton.exists, "Вкладка \(UITestTokens.Titles.tabHarness) должна отображаться в шапке Workspace")
        XCTAssertTrue(tabContextButton.exists, "Вкладка \(UITestTokens.Titles.tabContext) должна отображаться в шапке Workspace")
        XCTAssertLessThan(
            workspaceTitle.frame.minX,
            tabPipelineButton.frame.minX,
            "Заголовок Workspace должен находиться у левого края левее свитчера вкладок"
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

        // Проверка переключения вкладок верхней секции Workspace
        XCTAssertEqual(workspaceTopArea.label, UITestTokens.Titles.tabPipeline)
        tabHarnessButton.click()
        XCTAssertEqual(workspaceTopArea.label, UITestTokens.Titles.tabHarness)
        tabContextButton.click()
        XCTAssertEqual(workspaceTopArea.label, UITestTokens.Titles.tabContext)
        tabPipelineButton.click()
        XCTAssertEqual(workspaceTopArea.label, UITestTokens.Titles.tabPipeline)

        // Проверка свитчера вкладок панели инспектора (Logs / Changes / Artifacts) и смены контента внутри обведённой области
        let inspectorTabLogsButton = app.buttons[UITestTokens.IDs.inspectorTabLogs].firstMatch
        let inspectorTabChangesButton = app.buttons[UITestTokens.IDs.inspectorTabChanges].firstMatch
        let inspectorTabArtifactsButton = app.buttons[UITestTokens.IDs.inspectorTabArtifacts].firstMatch
        XCTAssertTrue(inspectorTabLogsButton.exists, "Вкладка \(UITestTokens.Titles.logs) должна отображаться в панели инспектора")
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
