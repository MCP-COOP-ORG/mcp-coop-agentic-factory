//
//  SidebarUITests.swift
//  agentic-factoryUITests
//  Features/Sidebar
//  Изолированные UI-тесты боковой панели: поиск, сворачивание в Mini-Rail (52pt), секции Projects/Conversations, подключение папки проекта, стабильность высоты строк при ховере (0pt jump), Pin/Unpin, свёрнутая по умолчанию папка Archived (N) и разархивация (AC-1..AC-10 / SRP / SOLID)
//  Навигация для ИИ (Related Files):
//  - Тестируемые View: Features/Sidebar/Views/SidebarView.swift, Features/Sidebar/Components/SidebarProjectRowView.swift, Features/Sidebar/Components/SidebarConversationRowView.swift, Features/Sidebar/Components/SidebarArchivedGroupView.swift
//  - Токены UI-тестов: agentic-factoryUITests/Core/UITestTokens.swift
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

        let toggleSidebarButton = app.buttons[UITestTokens.IDs.toggleSidebarButton].firstMatch
        XCTAssertTrue(toggleSidebarButton.exists, "Кнопка скрытия/раскрытия сайдбара должна быть в тулбаре")
        toggleSidebarButton.click()

        let compactSearchButton = app.buttons[UITestTokens.IDs.compactSearchButton].firstMatch
        XCTAssertTrue(
            compactSearchButton.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "В компактном режиме должна появиться иконка поиска"
        )

        compactSearchButton.click()
        XCTAssertTrue(
            searchField.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "Сайдбар должен развернуться обратно к полю поиска"
        )

        let projectsHeader = app.buttons[UITestTokens.Titles.projectsSection].firstMatch
        if projectsHeader.exists {
            projectsHeader.click()
            projectsHeader.click()
        }

        let moveSidebarButton = app.buttons[UITestTokens.IDs.moveSidebarButton].firstMatch
        XCTAssertTrue(moveSidebarButton.exists, "Кнопка переноса сайдбара влево/вправо должна быть в тулбаре")
        moveSidebarButton.click()

        XCTAssertLessThan(
            inspectorTabLogsButton.frame.minX,
            workspaceTitle.frame.minX,
            "После переноса сайдбара направо колонка Inspector должна зеркально переместиться левее блока \(UITestTokens.Titles.workspace)"
        )

        moveSidebarButton.click()

        XCTAssertLessThan(
            workspaceTitle.frame.minX,
            inspectorTabLogsButton.frame.minX,
            "После возврата сайдбара налево блок \(UITestTokens.Titles.workspace) снова должен располагаться левее колонки Inspector"
        )
    }

    /// Проверяет:
    /// 1. Подключение папки проекта (`New Project`) и появление строки проекта в `Sidebar`.
    /// 2. Отсутствие прыжка по высоте (`0pt` jump) при наведении курсора (`hover()`) на строку проекта и строку разговора.
    /// 3. Закрепление разговора (`Pin`) через ховер-кнопку.
    /// 4. Архивацию разговора (`Archive`) с появлением свёрнутой по умолчанию папки `Archived (1)`, раскрытие папки и разархивацию (`Unarchive`).
    @MainActor
    func testSidebarConnectProjectHoverStabilityPinAndArchivedFolderFlow() throws {
        let tempProjectParentURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let sampleProjectURL = tempProjectParentURL
            .appendingPathComponent(UITestTokens.sampleProjectFolderName, isDirectory: true)
        try FileManager.default.createDirectory(at: sampleProjectURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempProjectParentURL) }

        let app = launchApp(extraEnvironment: [
            UITestTokens.envKeyTestPickProjectPath: sampleProjectURL.path
        ])

        let newProjectButton = app.buttons[UITestTokens.IDs.newProjectButton].firstMatch
        XCTAssertTrue(
            newProjectButton.waitForExistence(timeout: UITestTokens.launchWaitTimeout),
            "Кнопка New Project должна быть в заголовке секции Projects"
        )
        newProjectButton.click()

        let projectPredicate = NSPredicate(format: "identifier BEGINSWITH %@", UITestTokens.IDs.projectRowPrefix)
        let firstProjectRow = app.buttons.matching(projectPredicate).firstMatch
        XCTAssertTrue(
            firstProjectRow.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "Подключённая папка проекта должна появиться в секции Projects"
        )

        // Уводим курсор на поле поиска, чтобы измерить высоту строки проекта в покое, затем проверяем hover
        let searchField = app.textFields[UITestTokens.IDs.searchField].firstMatch
        searchField.hover()
        let idleProjectRowHeight = firstProjectRow.frame.height

        firstProjectRow.hover()
        let projectNewChatPredicate = NSPredicate(format: "identifier BEGINSWITH %@", UITestTokens.IDs.projectRowNewChatPrefix)
        let projectNewChatButton = app.buttons.matching(projectNewChatPredicate).firstMatch
        XCTAssertTrue(
            projectNewChatButton.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "При наведении на папку проекта должна появиться ховер-кнопка создания разговора (+)"
        )
        XCTAssertEqual(
            firstProjectRow.frame.height,
            idleProjectRowHeight,
            accuracy: UITestTokens.Metrics.sidebarRowHoverHeightTolerance,
            "Строка проекта не должна прыгать по высоте при наведении курсора (hover)"
        )

        // Создаём разговор в секции Conversations
        let newConversationButton = app.buttons[UITestTokens.IDs.newConversationButton].firstMatch
        newConversationButton.click()

        let conversationPredicate = NSPredicate(format: "identifier BEGINSWITH %@", UITestTokens.IDs.conversationRowPrefix)
        let firstConversationRow = app.buttons.matching(conversationPredicate).firstMatch
        XCTAssertTrue(
            firstConversationRow.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "Созданный разговор должен появиться в секции Conversations"
        )
        let createdConversationID = firstConversationRow.identifier

        // Проверяем отсутствие прыжка по высоте строки разговора при наведении курсора
        searchField.hover()
        let idleConversationRowHeight = firstConversationRow.frame.height

        firstConversationRow.hover()
        let pinPredicate = NSPredicate(format: "identifier BEGINSWITH %@", UITestTokens.IDs.conversationRowPinPrefix)
        let pinButton = app.buttons.matching(pinPredicate).firstMatch
        XCTAssertTrue(
            pinButton.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "При наведении на строку разговора должна появиться ховер-кнопка Pin"
        )
        XCTAssertEqual(
            firstConversationRow.frame.height,
            idleConversationRowHeight,
            accuracy: UITestTokens.Metrics.sidebarRowHoverHeightTolerance,
            "Строка разговора не должна прыгать по высоте при наведении курсора (hover)"
        )

        // Закрепляем разговор (Pin) и проверяем, что он остаётся на месте и высота стабильна
        pinButton.click()
        searchField.hover()
        XCTAssertEqual(
            firstConversationRow.frame.height,
            idleConversationRowHeight,
            accuracy: UITestTokens.Metrics.sidebarRowHoverHeightTolerance,
            "Закреплённая строка разговора с иконкой булавки под 45° должна сохранять ту же высоту"
        )

        // Архивируем разговор через ховер-кнопку Archive
        firstConversationRow.hover()
        let archivePredicate = NSPredicate(format: "identifier BEGINSWITH %@", UITestTokens.IDs.conversationRowArchivePrefix)
        let archiveButton = app.buttons.matching(archivePredicate).firstMatch
        XCTAssertTrue(
            archiveButton.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "При наведении должна быть доступна ховер-кнопка Archive"
        )
        archiveButton.click()

        // Папка Archived (1) должна появиться и быть СВЁРНУТОЙ по умолчанию (архивный разговор скрыт внутри неё)
        let archivedFolderButton = app.buttons[UITestTokens.IDs.standaloneArchivedFolderButton].firstMatch
        XCTAssertTrue(
            archivedFolderButton.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "После архивации разговора внизу секции Conversations должна появиться папка Archived (1)"
        )
        let specificArchivedRow = app.buttons[createdConversationID].firstMatch
        XCTAssertFalse(
            specificArchivedRow.exists,
            "Папка Archived (1) должна быть свёрнута по умолчанию при появлении, скрывая архивированный разговор"
        )

        // Раскрываем папку Archived (1) кликом — архивированный разговор появляется внутри
        archivedFolderButton.click()
        XCTAssertTrue(
            specificArchivedRow.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "После клика по папке Archived (1) архивированный разговор должен отобразиться внутри неё"
        )

        // Разархивируем разговор обратно в основной список Conversations
        specificArchivedRow.hover()
        let unarchiveButton = app.buttons.matching(archivePredicate).firstMatch
        XCTAssertTrue(
            unarchiveButton.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "При наведении на архивированный разговор должна появиться кнопка Unarchive"
        )
        unarchiveButton.click()

        let folderDisappeared = NSPredicate(format: UITestTokens.Predicates.doesNotExist)
        expectation(for: folderDisappeared, evaluatedWith: archivedFolderButton)
        waitForExpectations(timeout: UITestTokens.transitionWaitTimeout)
        XCTAssertTrue(
            specificArchivedRow.exists,
            "После разархивации разговор должен вернуться в основной список Conversations"
        )
    }
}
