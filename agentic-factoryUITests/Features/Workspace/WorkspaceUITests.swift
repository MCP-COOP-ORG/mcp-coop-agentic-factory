//
//  WorkspaceUITests.swift
//  agentic-factoryUITests
//  Features/Workspace
//  Изолированные UI-тесты центральной рабочей области Workspace: заголовок, сплит верхней секции (250pt Agents + карточки-колонки в стиле Inspector: Pipeline=3, Harness=3, Context=1), бейдж агента на разделителе и граф сессий агентов с сохранением вкладок и черновика промпта (SRP / SOLID)
//

import XCTest

final class WorkspaceUITests: BaseUITestCase {

    /// Проверяет структуру центральной колонки `Workspace`:
    /// 1. Наличие постоянного заголовка `Workspace` у левого края шапки и свитчера вкладок (`Pipeline`, `Harness`, `Context`) по центру.
    /// 2. Наличие верхней секции (30%, min 220pt), горизонтального разделителя 1pt с бейджем `[MA]` посередине и нижней секции (70%, min 300pt).
    /// 3. Внутри верхней секции: слева панель `Agents` шириной `250pt` с заголовком `Agents` и списком `[MA]`, `[SA-1]`, `[SA-2]`, вертикальная линия `1pt` и справа контейнер карточек-колонок (`3` колонки на `Pipeline`, `3` на `Harness`, `1` на `Context`).
    /// 4. Переключение агентов (`[MA] -> [SA-1] -> [MA]`) с сохранением выбранной вкладки, обновлением бейджа на горизонтальном разделителе и восстановлением неотправленного черновика в `PromptComposer`.
    @MainActor
    func testWorkspaceHeaderTabsTopSplitAndAgentSessionGraph() throws {
        let app = launchApp()

        let workspaceTitle = app.staticTexts[UITestTokens.IDs.workspaceTitle].firstMatch
        XCTAssertTrue(
            workspaceTitle.waitForExistence(timeout: UITestTokens.launchWaitTimeout),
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
        let dividerAgentBadge = app.staticTexts[UITestTokens.IDs.workspaceSectionDividerAgentBadge].firstMatch
        let workspaceBottomArea = app.descendants(matching: .any)[UITestTokens.IDs.workspaceBottomArea].firstMatch
        XCTAssertTrue(workspaceTopArea.exists, "Верхняя область Workspace (30%, min 220pt) должна отображаться")
        XCTAssertTrue(workspaceSectionDivider.exists, "Разделительная линия 1pt между верхней и нижней областями Workspace должна отображаться")
        XCTAssertTrue(dividerAgentBadge.exists, "Посередине горизонтального разделителя должен отображаться бейдж активного агента")
        XCTAssertEqual(dividerAgentBadge.value as? String, UITestTokens.Titles.mainAgentBracketed)
        XCTAssertTrue(workspaceBottomArea.exists, "Нижняя область Workspace (70%, min 300pt) должна отображаться")
        XCTAssertLessThan(
            workspaceTopArea.frame.minY,
            workspaceBottomArea.frame.minY,
            "Верхняя область Workspace должна находиться выше нижней области"
        )

        // Проверка левой панели Agents (250pt) и списка агентов
        let agentsPanel = app.descendants(matching: .any)[UITestTokens.IDs.workspaceAgentsPanel].firstMatch
        let agentsHeader = app.descendants(matching: .any)[UITestTokens.IDs.workspaceAgentsHeader].firstMatch
        let agentsDivider = app.descendants(matching: .any)[UITestTokens.IDs.workspaceAgentsPanelDivider].firstMatch
        let columnsContainer = app.descendants(matching: .any)[UITestTokens.IDs.workspaceTopColumnsContainer].firstMatch
        XCTAssertTrue(agentsPanel.exists, "Левый контейнер Agents (250pt) должен отображаться в верхней секции")
        XCTAssertTrue(agentsHeader.exists, "Компактный заголовок Agents с иконкой должен отображаться над списком агентов")
        XCTAssertTrue(agentsDivider.exists, "Вертикальная линия 1pt после контейнера Agents должна отображаться")
        XCTAssertTrue(columnsContainer.exists, "Правый многоколоночный контейнер должен отображаться")
        XCTAssertEqual(
            agentsPanel.frame.width,
            UITestTokens.Metrics.workspaceAgentsPanelWidth,
            accuracy: UITestTokens.Metrics.workspaceAgentsPanelWidthTolerance,
            "Ширина левого контейнера Agents должна составлять 250pt"
        )
        XCTAssertLessThan(
            agentsPanel.frame.minX,
            columnsContainer.frame.minX,
            "Панель Agents должна располагаться слева от многоколоночного контейнера"
        )

        let mainAgentRow = app.buttons[UITestTokens.IDs.workspaceAgentMain].firstMatch
        let subAgent1Row = app.buttons[UITestTokens.IDs.workspaceAgentSub1].firstMatch
        let subAgent2Row = app.buttons[UITestTokens.IDs.workspaceAgentSub2].firstMatch
        XCTAssertTrue(mainAgentRow.exists, "Строка агента [MA] должна присутствовать в списке Agents")
        XCTAssertTrue(subAgent1Row.exists, "Строка агента [SA-1] должна присутствовать в списке Agents")
        XCTAssertTrue(subAgent2Row.exists, "Строка агента [SA-2] должна присутствовать в списке Agents")

        // Проверка числа карточек-колонок в правой области в зависимости от выбранного сегмента:
        // Pipeline -> 3 колонки, Harness -> 3 колонки, Context -> 1 колонка
        let column0 = app.descendants(matching: .any)[UITestTokens.IDs.workspaceTopColumn0].firstMatch
        let column1 = app.descendants(matching: .any)[UITestTokens.IDs.workspaceTopColumn1].firstMatch
        let column2 = app.descendants(matching: .any)[UITestTokens.IDs.workspaceTopColumn2].firstMatch

        XCTAssertTrue(column0.exists, "На вкладке Pipeline должна отображаться 1-я карточка-колонка")
        XCTAssertTrue(column1.exists, "На вкладке Pipeline должна отображаться 2-я карточка-колонка")
        XCTAssertTrue(column2.exists, "На вкладке Pipeline должна отображаться 3-я карточка-колонка")

        tabHarnessButton.click()
        XCTAssertTrue(column0.exists, "На вкладке Harness должна отображаться 1-я карточка-колонка")
        XCTAssertTrue(column1.exists, "На вкладке Harness должна отображаться 2-я карточка-колонка")
        XCTAssertTrue(column2.exists, "На вкладке Harness должна отображаться 3-я карточка-колонка")

        tabContextButton.click()
        XCTAssertTrue(column0.exists, "На вкладке Context должна отображаться единственная карточка-колонка")
        XCTAssertFalse(column1.exists, "На вкладке Context не должно быть 2-й колонки")
        XCTAssertFalse(column2.exists, "На вкладке Context не должно быть 3-й колонки")

        // Оставляем у [MA] открытую вкладку Context (1 колонка) и вводим неотправленный черновик промпта
        let promptInput = app.textViews[UITestTokens.IDs.workspacePromptInput].firstMatch
        XCTAssertTrue(promptInput.exists)
        promptInput.click()
        promptInput.typeText(UITestTokens.SamplePrompts.singleLine)
        XCTAssertEqual(promptInput.value as? String, UITestTokens.SamplePrompts.singleLine)

        // Переключаемся на [SA-1]:
        // - бейдж посередине горизонтального разделителя меняется на [SA-1];
        // - открывается дефолтная вкладка Pipeline (3 колонки);
        // - поле ввода промпта пустое (изолированная сессия).
        subAgent1Row.click()
        XCTAssertEqual(dividerAgentBadge.value as? String, UITestTokens.Titles.subAgent1Bracketed)
        XCTAssertTrue(column2.exists, "У [SA-1] по умолчанию должна быть открыта вкладка Pipeline с 3 колонками")
        XCTAssertEqual((promptInput.value as? String) ?? "", "")

        promptInput.click()
        promptInput.typeText(UITestTokens.SamplePrompts.secondaryAgentDraft)
        XCTAssertEqual(promptInput.value as? String, UITestTokens.SamplePrompts.secondaryAgentDraft)

        // Возвращаемся на [MA]:
        // - бейдж разделителя снова [MA];
        // - восстанавливается его вкладка Context (1 колонка);
        // - восстанавливается его неотправленный черновик промпта.
        mainAgentRow.click()
        XCTAssertEqual(dividerAgentBadge.value as? String, UITestTokens.Titles.mainAgentBracketed)
        XCTAssertTrue(column0.exists)
        XCTAssertFalse(column1.exists, "У [MA] должна восстановиться выбранная ранее вкладка Context (1 колонка)")
        XCTAssertFalse(column2.exists)
        XCTAssertEqual(
            promptInput.value as? String,
            UITestTokens.SamplePrompts.singleLine,
            "Неотправленный черновик промпта [MA] должен восстановиться при переключении назад"
        )
    }
}
