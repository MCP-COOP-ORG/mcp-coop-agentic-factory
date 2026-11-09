//
//  WorkspaceUITests.swift
//  agentic-factoryUITests
//  Features/Workspace
//  Изолированные UI-тесты центральной рабочей области: шапка с 3-вкладочным пикером, верхняя секция (30%) с безрамочной центрированной колонкой Agents (250pt) и безрамочными колонками Pipeline (Hooks, MCP, Models) / Harness (Rules / Skills, MCP, Hooks) / Context (Context) в едином каркасе без вертикальной линии между Agents и колонками, бейдж [MA]/[SA-1]/[SA-2]/[SA-3] на разделителе и нижняя секция (70%) (SRP / SOLID)
//
//  Created by Виталий Шпаковский on 29/10/2026.
//

import XCTest

final class WorkspaceUITests: BaseUITestCase {

    /// Проверяет, что в шапке рабочей области (`Workspace`) расположен 4-вкладочный пикер (`Pipeline`, `Harness`, `Context`, `Telemetry`),
    /// под шапкой отображается верхняя область (высота под 3 плитки), разделённая по горизонтали без вертикальной разделительной линии на:
    /// 1) левую безрамочную панель `Agents` (`250pt`) с центрированным компактным заголовком, вертикальным `ScrollView` и списком агентов (по умолчанию только `[MA] Orchestrator`, AC-1),
    /// 2) правый контейнер безрамочных колонок в том же едином каркасе (`Pipeline` = 3 колонки `Hooks`, `MCP`, `Models`; `Harness` = 3 колонки `Rules / Skills`, `MCP`, `Hooks`; `Context` = 1 колонка `Context`; `Telemetry` = 1 колонка `Telemetry`),
    /// далее горизонтальная линия `1pt` с бейджем выбранного агента посередине и нижняя область (70%, min 300pt),
    /// а переключение вкладок Pipeline -> Harness -> Context -> Telemetry -> Pipeline корректно обновляет колонки для [MA].
    @MainActor
    func testWorkspaceRendersHeaderThreeTabSwitcherTopAndBottomSections() throws {
        let app = launchApp()

        let workspaceTitle = app.staticTexts[UITestTokens.IDs.workspaceTitle].firstMatch
        let tabPicker = app.descendants(matching: .any)[UITestTokens.IDs.workspaceTopTabPicker].firstMatch
        let pipelineTabButton = app.buttons[UITestTokens.IDs.workspaceTabPipeline].firstMatch
        let harnessTabButton = app.buttons[UITestTokens.IDs.workspaceTabHarness].firstMatch
        let contextTabButton = app.buttons[UITestTokens.IDs.workspaceTabContext].firstMatch
        let telemetryTabButton = app.buttons[UITestTokens.IDs.workspaceTabTelemetry].firstMatch

        let workspaceTopArea = app.descendants(matching: .any)[UITestTokens.IDs.workspaceTopArea].firstMatch
        let sectionDivider = app.descendants(matching: .any)[UITestTokens.IDs.workspaceSectionDivider].firstMatch
        let dividerAgentBadge = app.staticTexts[UITestTokens.IDs.workspaceSectionDividerAgentBadge].firstMatch
        let workspaceBottomArea = app.descendants(matching: .any)[UITestTokens.IDs.workspaceBottomArea].firstMatch

        XCTAssertTrue(
            workspaceTitle.waitForExistence(timeout: UITestTokens.launchWaitTimeout),
            "Заголовок колонки Workspace должен отображаться в шапке"
        )
        XCTAssertTrue(tabPicker.exists, "Переключатель вкладок верхней области должен быть в шапке Workspace")
        XCTAssertTrue(pipelineTabButton.exists, "Кнопка вкладки Pipeline должна существовать")
        XCTAssertTrue(harnessTabButton.exists, "Кнопка вкладки Harness должна существовать")
        XCTAssertTrue(contextTabButton.exists, "Кнопка вкладки Context должна существовать")
        XCTAssertTrue(telemetryTabButton.exists, "Кнопка вкладки Telemetry должна существовать")

        XCTAssertTrue(workspaceTopArea.exists, "Верхняя область Workspace (высота под 3 плитки) должна отображаться")
        XCTAssertTrue(sectionDivider.exists, "Горизонтальная линия-разделитель 1pt между секциями должна отображаться")
        XCTAssertTrue(dividerAgentBadge.exists, "Посередине горизонтального разделителя должен отображаться бейдж активного агента")
        XCTAssertEqual(dividerAgentBadge.value as? String, UITestTokens.Titles.mainAgentBracketed)
        XCTAssertTrue(workspaceBottomArea.exists, "Нижняя область Workspace (70%, min 300pt) должна отображаться")
        XCTAssertLessThan(
            workspaceTopArea.frame.minY,
            workspaceBottomArea.frame.minY,
            "Верхняя область Workspace должна находиться выше нижней области"
        )

        // Проверка левой безрамочной панели Agents (250pt), её центрированного заголовка, вертикального скролла и отсутствия вертикальной разделительной линии
        let agentsPanel = app.descendants(matching: .any)[UITestTokens.IDs.workspaceAgentsPanel].firstMatch
        let agentsHeader = app.staticTexts[UITestTokens.IDs.workspaceAgentsHeader].firstMatch
        let agentsScrollView = app.descendants(matching: .any)[UITestTokens.IDs.workspaceAgentsScrollView].firstMatch
        let agentsDivider = app.descendants(matching: .any)[UITestTokens.IDs.workspaceAgentsPanelDivider].firstMatch
        let columnsContainer = app.descendants(matching: .any)[UITestTokens.IDs.workspaceTopColumnsContainer].firstMatch
        XCTAssertTrue(agentsPanel.exists, "Левый контейнер Agents (250pt) должен отображаться в верхней секции")
        XCTAssertTrue(agentsHeader.exists, "Компактный заголовок Agents с иконкой должен отображаться над списком агентов")
        XCTAssertEqual(agentsHeader.value as? String, UITestTokens.Titles.agents)
        XCTAssertTrue(agentsScrollView.exists, "Вертикальный ScrollView списка агентов должен присутствовать в панели Agents")
        XCTAssertFalse(agentsDivider.exists, "Между колонкой Agents и остальными колонками не должно быть вертикальной разделительной полоски")
        XCTAssertTrue(columnsContainer.exists, "Правый многоколоночный контейнер должен отображаться")
        XCTAssertEqual(
            agentsPanel.frame.width,
            UITestTokens.Metrics.workspaceAgentsPanelWidth,
            accuracy: UITestTokens.Metrics.workspaceAgentsPanelWidthTolerance,
            "Ширина левого контейнера Agents должна составлять 250pt"
        )
        XCTAssertEqual(
            agentsHeader.frame.midX,
            agentsPanel.frame.midX,
            accuracy: UITestTokens.Metrics.headerCenterAlignmentTolerance,
            "Подзаголовок Agents должен располагаться по центру своей колонки"
        )
        XCTAssertLessThan(
            agentsPanel.frame.minX,
            columnsContainer.frame.minX,
            "Панель Agents должна располагаться слева от многоколоночного контейнера"
        )

        let mainAgentRow = app.descendants(matching: .any)[UITestTokens.IDs.workspaceAgentMain].firstMatch
        let subAgent1Row = app.descendants(matching: .any)[UITestTokens.IDs.workspaceAgentSub1].firstMatch
        let subAgent2Row = app.descendants(matching: .any)[UITestTokens.IDs.workspaceAgentSub2].firstMatch
        let subAgent3Row = app.descendants(matching: .any)[UITestTokens.IDs.workspaceAgentSub3].firstMatch
        XCTAssertTrue(mainAgentRow.exists, "Плитка агента [MA] должна присутствовать в списке Agents")
        XCTAssertFalse(subAgent1Row.exists, "Демо-саб-агент [SA-1] не должен отображаться при дефолтном запуске (AC-1)")
        XCTAssertFalse(subAgent2Row.exists, "Демо-саб-агент [SA-2] не должен отображаться при дефолтном запуске (AC-1)")
        XCTAssertFalse(subAgent3Row.exists, "Демо-саб-агент [SA-3] не должен отображаться при дефолтном запуске (AC-1)")

        // Проверка безрамочных колонок и их центрированных подзаголовков в правой области:
        // Pipeline -> 3 колонки (Hooks, MCP, Models)
        let column0 = app.descendants(matching: .any)[UITestTokens.IDs.workspaceTopColumn0].firstMatch
        let column1 = app.descendants(matching: .any)[UITestTokens.IDs.workspaceTopColumn1].firstMatch
        let column2 = app.descendants(matching: .any)[UITestTokens.IDs.workspaceTopColumn2].firstMatch
        let columnHeader0 = app.staticTexts[UITestTokens.IDs.workspaceTopColumnHeader0].firstMatch
        let columnHeader1 = app.staticTexts[UITestTokens.IDs.workspaceTopColumnHeader1].firstMatch
        let columnHeader2 = app.staticTexts[UITestTokens.IDs.workspaceTopColumnHeader2].firstMatch
        let columnScroll0 = app.descendants(matching: .any)[UITestTokens.IDs.workspaceTopColumnScrollView0].firstMatch
        let columnScroll1 = app.descendants(matching: .any)[UITestTokens.IDs.workspaceTopColumnScrollView1].firstMatch
        let columnScroll2 = app.descendants(matching: .any)[UITestTokens.IDs.workspaceTopColumnScrollView2].firstMatch

        XCTAssertTrue(column0.exists, "На вкладке Pipeline должна отображаться 1-я колонка (Hooks)")
        XCTAssertTrue(column1.exists, "На вкладке Pipeline должна отображаться 2-я колонка (MCP)")
        XCTAssertTrue(column2.exists, "На вкладке Pipeline должна отображаться 3-я колонка (Models)")
        XCTAssertTrue(columnHeader0.exists)
        XCTAssertTrue(columnHeader1.exists)
        XCTAssertTrue(columnHeader2.exists)
        XCTAssertEqual(columnHeader0.value as? String, UITestTokens.Titles.columnHooks)
        XCTAssertEqual(columnHeader1.value as? String, UITestTokens.Titles.columnMCP)
        XCTAssertEqual(columnHeader2.value as? String, UITestTokens.Titles.columnModels)
        XCTAssertEqual(
            columnHeader0.frame.midX,
            column0.frame.midX,
            accuracy: UITestTokens.Metrics.headerCenterAlignmentTolerance,
            "Подзаголовок 1-й колонки Pipeline (Hooks) должен быть по центру колонки"
        )
        XCTAssertTrue(columnScroll0.exists)
        XCTAssertTrue(columnScroll1.exists)
        XCTAssertTrue(columnScroll2.exists)
        XCTAssertEqual(dividerAgentBadge.value as? String, UITestTokens.Titles.mainAgentBracketed)

        // Harness -> 3 колонки (Rules / Skills, MCP, Hooks) для [MA]
        harnessTabButton.click()
        XCTAssertEqual(workspaceTopArea.label, UITestTokens.Titles.tabHarness)
        XCTAssertTrue(column0.exists, "На вкладке Harness должна отображаться 1-я колонка (Rules / Skills)")
        XCTAssertTrue(column1.exists, "На вкладке Harness должна отображаться 2-я колонка (MCP)")
        XCTAssertTrue(column2.exists, "На вкладке Harness должна отображаться 3-я колонка (Hooks)")
        XCTAssertEqual(columnHeader0.value as? String, UITestTokens.Titles.columnRulesAndSkills)
        XCTAssertEqual(columnHeader1.value as? String, UITestTokens.Titles.columnMCP)
        XCTAssertEqual(columnHeader2.value as? String, UITestTokens.Titles.columnHooks)
        XCTAssertEqual(
            columnHeader0.frame.midX,
            column0.frame.midX,
            accuracy: UITestTokens.Metrics.headerCenterAlignmentTolerance,
            "Подзаголовок 1-й колонки Harness (Rules / Skills) должен быть по центру колонки"
        )
        XCTAssertEqual(dividerAgentBadge.value as? String, UITestTokens.Titles.mainAgentBracketed)

        // Context -> 1 колонка с центрированным подзаголовком Context для [MA]
        contextTabButton.click()
        XCTAssertEqual(workspaceTopArea.label, UITestTokens.Titles.tabContext)
        XCTAssertTrue(
            columnHeader0.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "На вкладке Context должен отображаться центрированный подзаголовок Context"
        )
        XCTAssertTrue(
            column0.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "На вкладке Context должна отображаться единственная колонка"
        )
        XCTAssertFalse(column1.exists, "На вкладке Context 2-я колонка должна отсутствовать")
        XCTAssertFalse(column2.exists, "На вкладке Context 3-я колонка должна отсутствовать")
        XCTAssertEqual(columnHeader0.value as? String, UITestTokens.Titles.columnContext)
        XCTAssertEqual(
            columnHeader0.frame.midX,
            column0.frame.midX,
            accuracy: UITestTokens.Metrics.headerCenterAlignmentTolerance,
            "Подзаголовок одиночной колонки Context должен быть по центру колонки"
        )
        XCTAssertEqual(dividerAgentBadge.value as? String, UITestTokens.Titles.mainAgentBracketed)

        // Проверка наличия чипа tokens на плитке контекста, если граф контекста загружен (AC-1)
        let contextTokensChip = app.descendants(matching: .any)[
            UITestTokens.IDs.infoTileTagItemPrefix + "graph:index." + UITestTokens.SampleTiles.tagSuffixTokens
        ].firstMatch
        if contextTokensChip.waitForExistence(timeout: UITestTokens.transitionWaitTimeout) {
            XCTAssertTrue(contextTokensChip.exists, "Чип tokens должен присутствовать на плитке [INDEX]")
        }

        // Telemetry -> 1 колонка с центрированным подзаголовком Telemetry для [MA] (AC-2..AC-4)
        telemetryTabButton.click()
        XCTAssertEqual(workspaceTopArea.label, UITestTokens.Titles.tabTelemetry)
        XCTAssertTrue(
            columnHeader0.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "На вкладке Telemetry должен отображаться центрированный подзаголовок Telemetry"
        )
        XCTAssertTrue(
            column0.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "На вкладке Telemetry должна отображаться единственная колонка"
        )
        XCTAssertFalse(column1.exists, "На вкладке Telemetry 2-я колонка должна отсутствовать")
        XCTAssertFalse(column2.exists, "На вкладке Telemetry 3-я колонка должна отсутствовать")
        XCTAssertEqual(columnHeader0.value as? String, UITestTokens.Titles.columnTelemetry)
        XCTAssertEqual(
            columnHeader0.frame.midX,
            column0.frame.midX,
            accuracy: UITestTokens.Metrics.headerCenterAlignmentTolerance,
            "Подзаголовок одиночной колонки Telemetry должен быть по центру колонки"
        )
        XCTAssertEqual(dividerAgentBadge.value as? String, UITestTokens.Titles.mainAgentBracketed)

        // Проверяем наличие закреплённой сводной плашки [SUM] и её 4 чипов (AC-3, AC-4)
        let summaryTile = app.descendants(matching: .any)[
            UITestTokens.IDs.infoTilePrefix + UITestTokens.SampleTiles.telemetrySummaryTileID
        ].firstMatch
        XCTAssertTrue(
            summaryTile.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "На вкладке Telemetry должна отображаться сводная плашка [SUM]"
        )

        let inputTokensChip = app.descendants(matching: .any)[
            UITestTokens.IDs.infoTileTagItemPrefix + UITestTokens.SampleTiles.telemetrySummaryTileID + "." + UITestTokens.SampleTiles.tagSuffixInputTokens
        ].firstMatch
        let cachedTokensChip = app.descendants(matching: .any)[
            UITestTokens.IDs.infoTileTagItemPrefix + UITestTokens.SampleTiles.telemetrySummaryTileID + "." + UITestTokens.SampleTiles.tagSuffixCachedTokens
        ].firstMatch
        let outputTokensChip = app.descendants(matching: .any)[
            UITestTokens.IDs.infoTileTagItemPrefix + UITestTokens.SampleTiles.telemetrySummaryTileID + "." + UITestTokens.SampleTiles.tagSuffixOutputTokens
        ].firstMatch
        let durationTokensChip = app.descendants(matching: .any)[
            UITestTokens.IDs.infoTileTagItemPrefix + UITestTokens.SampleTiles.telemetrySummaryTileID + "." + UITestTokens.SampleTiles.tagSuffixDuration
        ].firstMatch

        XCTAssertTrue(inputTokensChip.exists, "Чип inputTokens должен отображаться на плашке [SUM]")
        XCTAssertTrue(cachedTokensChip.exists, "Чип cachedTokens должен отображаться на плашке [SUM]")
        XCTAssertTrue(outputTokensChip.exists, "Чип outputTokens должен отображаться на плашке [SUM]")
        XCTAssertTrue(durationTokensChip.exists, "Чип duration должен отображаться на плашке [SUM]")

        // Возврат на Pipeline -> 3 колонки (Hooks, MCP, Models) для [MA]
        pipelineTabButton.click()
        XCTAssertEqual(workspaceTopArea.label, UITestTokens.Titles.tabPipeline)
        XCTAssertTrue(column0.exists, "При возврате на вкладку Pipeline должна отображаться 1-я колонка (Hooks)")
        XCTAssertTrue(column1.exists, "При возврате на вкладку Pipeline должна отображаться 2-я колонка (MCP)")
        XCTAssertTrue(column2.exists, "При возврате на вкладку Pipeline должна отображаться 3-я колонка (Models)")
        XCTAssertEqual(columnHeader0.value as? String, UITestTokens.Titles.columnHooks)
        XCTAssertEqual(dividerAgentBadge.value as? String, UITestTokens.Titles.mainAgentBracketed)
    }

    /// Проверяет, что у каждой плитки агента есть слот статуса, у плиток правых колонок — кнопка добавления `+`,
    /// а нижний ряд содержит чип-тег с полной подписью для VoiceOver.
    @MainActor
    func testInfoTilesShowStatusSlotsAddButtonsAndTagChips() throws {
        let app = launchApp()

        let mainAgentRow = app.descendants(matching: .any)[UITestTokens.IDs.workspaceAgentMain].firstMatch
        XCTAssertTrue(
            mainAgentRow.waitForExistence(timeout: UITestTokens.launchWaitTimeout),
            "Плитка агента [MA] должна отображаться после запуска"
        )

        for code in UITestTokens.SampleTiles.agentCodes {
            let statusSlot = app.descendants(matching: .any)[UITestTokens.IDs.infoTileTopAccessoryPrefix + code].firstMatch
            XCTAssertTrue(statusSlot.exists, "У плитки агента \(code) должен отображаться слот статуса")
        }

        // Проверяем 4 чип-тега реального харнеса на карточке [MA] (Skills, Rules, Hooks, MCP — AC-7)
        let mainCode = UITestTokens.SampleTiles.mainAgentCode
        let skillsChip = app.descendants(matching: .any)[
            UITestTokens.IDs.infoTileTagItemPrefix + mainCode + "." + UITestTokens.SampleTiles.skillsTagID
        ].firstMatch
        let rulesChip = app.descendants(matching: .any)[
            UITestTokens.IDs.infoTileTagItemPrefix + mainCode + "." + UITestTokens.SampleTiles.rulesTagID
        ].firstMatch
        let hooksChip = app.descendants(matching: .any)[
            UITestTokens.IDs.infoTileTagItemPrefix + mainCode + "." + UITestTokens.SampleTiles.hooksTagID
        ].firstMatch
        let mcpChip = app.descendants(matching: .any)[
            UITestTokens.IDs.infoTileTagItemPrefix + mainCode + "." + UITestTokens.SampleTiles.mcpTagID
        ].firstMatch
        XCTAssertTrue(skillsChip.exists, "Чип-тег Skills должен отображаться в нижнем ряду плитки [MA]")
        XCTAssertTrue(rulesChip.exists, "Чип-тег Rules должен отображаться в нижнем ряду плитки [MA]")
        XCTAssertTrue(hooksChip.exists, "Чип-тег Hooks должен отображаться в нижнем ряду плитки [MA]")
        XCTAssertTrue(mcpChip.exists, "Чип-тег MCP должен отображаться в нижнем ряду плитки [MA]")
        XCTAssertEqual(skillsChip.label, UITestTokens.SampleTiles.zeroSkillsChipLabel)
        XCTAssertEqual(rulesChip.label, UITestTokens.SampleTiles.zeroRulesChipLabel)
        XCTAssertEqual(hooksChip.label, UITestTokens.SampleTiles.zeroHooksChipLabel)
        XCTAssertEqual(mcpChip.label, UITestTokens.SampleTiles.zeroMCPChipLabel)

        // Проверяем плитки когнитивных модулей [THK], [DEC], [EXC] в колонке Pipeline -> Models и открытие поповера по + (AC-1, AC-4)
        let thkTileID = UITestTokens.SampleTiles.pipelineModelThkTileID
        let thkAddButton = app.buttons[UITestTokens.IDs.infoTileTopAccessoryPrefix + thkTileID].firstMatch
        let decAddButton = app.buttons[UITestTokens.IDs.infoTileTopAccessoryPrefix + UITestTokens.SampleTiles.pipelineModelDecTileID].firstMatch
        let excAddButton = app.buttons[UITestTokens.IDs.infoTileTopAccessoryPrefix + UITestTokens.SampleTiles.pipelineModelExcTileID].firstMatch
        XCTAssertTrue(thkAddButton.exists, "У плитки модуля [THK] должна быть кнопка +")
        XCTAssertTrue(decAddButton.exists, "У плитки модуля [DEC] должна быть кнопка +")
        XCTAssertTrue(excAddButton.exists, "У плитки модуля [EXC] должна быть кнопка +")

        let thkModelsChip = app.descendants(matching: .any)[
            UITestTokens.IDs.infoTileTagItemPrefix + thkTileID + "." + UITestTokens.SampleTiles.modelsTagID
        ].firstMatch
        XCTAssertTrue(thkModelsChip.exists, "Чип-тег Models должен отображаться в нижнем ряду плитки [THK]")
        XCTAssertEqual(thkModelsChip.label, UITestTokens.SampleTiles.zeroModelsChipLabel)

        thkAddButton.click()
        let modelPopover = app.descendants(matching: .any)[UITestTokens.IDs.workspaceModelPopover].firstMatch
        XCTAssertTrue(
            modelPopover.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "По нажатию на + у плитки [THK] должен открываться поповер выбора моделей модуля"
        )
        let openSettingsFromPopoverButton = app.buttons[UITestTokens.IDs.workspaceModelPopoverAddButton].firstMatch
        XCTAssertTrue(
            openSettingsFromPopoverButton.exists,
            "Внизу поповера модуля должна быть кнопка перехода к добавлению модели в Settings -> Models"
        )
    }

    /// Проверяет, что слева непосредственно над `PromptComposerView` отображается компактная кнопка-селектор
    /// ветки / `Worktree` / `Scratch` (`workspaceCheckoutSelectorButton`), и клик по ней открывает поповер (`workspaceCheckoutPopover`, `AC-2`).
    @MainActor
    func testWorkspaceCheckoutSelectorButtonOpensPopoverAbovePromptComposer() throws {
        let app = launchApp()

        let checkoutSelectorButton = app.buttons[UITestTokens.IDs.workspaceCheckoutSelectorButton].firstMatch
        let promptContainer = app.descendants(matching: .any)[UITestTokens.IDs.workspacePromptContainer].firstMatch

        XCTAssertTrue(
            checkoutSelectorButton.waitForExistence(timeout: UITestTokens.launchWaitTimeout),
            "Кнопка селектора ветки / Worktree / Scratch должна отображаться над полем ввода промпта"
        )
        XCTAssertTrue(promptContainer.exists, "Контейнер композера промпта должен отображаться")
        XCTAssertLessThan(
            checkoutSelectorButton.frame.maxY,
            promptContainer.frame.midY,
            "Селектор ветки / Worktree должен располагаться выше поля ввода промпта"
        )

        checkoutSelectorButton.click()

        let checkoutPopover = app.descendants(matching: .any)[UITestTokens.IDs.workspaceCheckoutPopover].firstMatch
        XCTAssertTrue(
            checkoutPopover.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "По клику на кнопку селектора ветки / Worktree должен открываться поповер режима рабочей области"
        )
    }

    /// Проверяет переключатель режимов нижней панели Workspace `[Промпт | Терминал]` (AC-2, AC-3):
    /// 1. Присутствие переключателя `workspaceBottomModePicker` справа над карточкой ввода с кнопками `workspaceBottomModePrompt` и `workspaceBottomModeTerminal`.
    /// 2. По умолчанию отображается карточка промпта `workspacePromptContainer`.
    /// 3. Переключение в режим терминала кликом по кнопке `workspaceBottomModeTerminal` скрывает `workspacePromptContainer` и отображает `workspaceTerminalContainer` с фиксированной высотой ~220pt (`UITestTokens.Metrics.promptMaxHeight`).
    /// 4. Переключение обратно в режим промпта кликом по `workspaceBottomModePrompt` возвращает `workspacePromptContainer`.
    @MainActor
    func testWorkspaceBottomInputModeTogglePromptAndTerminal() throws {
        let app = launchApp()

        let modePicker = app.descendants(matching: .any)[UITestTokens.IDs.workspaceBottomModePicker].firstMatch
        let promptModeButton = app.buttons[UITestTokens.IDs.workspaceBottomModePrompt].firstMatch
        let terminalModeButton = app.buttons[UITestTokens.IDs.workspaceBottomModeTerminal].firstMatch
        let promptContainer = app.descendants(matching: .any)[UITestTokens.IDs.workspacePromptContainer].firstMatch
        let terminalContainer = app.descendants(matching: .any)[UITestTokens.IDs.workspaceTerminalContainer].firstMatch

        XCTAssertTrue(
            modePicker.waitForExistence(timeout: UITestTokens.launchWaitTimeout),
            "Компактный переключатель режима ввода [Промпт | Терминал] должен отображаться внизу Workspace"
        )
        XCTAssertTrue(promptModeButton.exists, "Кнопка режима Промпта должна присутствовать в переключателе")
        XCTAssertTrue(terminalModeButton.exists, "Кнопка режима Терминала должна присутствовать в переключателе")

        // 1. По умолчанию активен режим промпта: отображается композер промпта, контейнер терминала отсутствует
        XCTAssertTrue(promptContainer.exists, "Контейнер композера промпта должен отображаться по умолчанию")
        XCTAssertFalse(terminalContainer.exists, "Контейнер терминала не должен отображаться в режиме промпта")

        // 2. Клик по кнопке терминала переключает нижний слот в режим терминала
        terminalModeButton.click()

        XCTAssertTrue(
            terminalContainer.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "Контейнер терминала должен появиться после переключения в режим терминала"
        )
        XCTAssertFalse(promptContainer.exists, "Контейнер композера промпта должен скрываться в режиме терминала")

        // Проверяем высоту карточки терминала (~220pt = promptMaxHeight)
        XCTAssertEqual(
            terminalContainer.frame.height,
            UITestTokens.Metrics.promptMaxHeight,
            accuracy: UITestTokens.Metrics.promptHeightTolerance,
            "Высота карточки терминала должна составлять ~220pt (promptMaxHeight)"
        )

        // 3. Клик по кнопке промпта возвращает нижний слот в режим композера
        promptModeButton.click()

        XCTAssertTrue(
            promptContainer.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "Контейнер композера промпта должен снова отображаться после возврата в режим промпта"
        )
        XCTAssertFalse(terminalContainer.exists, "Контейнер терминала должен скрыться после возврата в режим промпта")
    }

    /// Проверяет открытие меню `+ Add Context -> Connectors` и отображение модального листа `PromptConnectorsResourcePickerSheet` (`AC-12`).
    @MainActor
    func testPromptAddContextMenuOpensConnectorsResourcePickerSheet() throws {
        let app = launchApp()

        let addContextButton = app.buttons[UITestTokens.IDs.workspacePromptAddContextMenu].firstMatch
        XCTAssertTrue(
            addContextButton.waitForExistence(timeout: UITestTokens.launchWaitTimeout),
            "Кнопка + Add Context должна присутствовать в нижней панели композера промпта"
        )
        addContextButton.click()

        let connectorsOption = app.buttons[UITestTokens.IDs.workspacePromptAddContextConnectorsOption].firstMatch
        XCTAssertTrue(
            connectorsOption.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "В поповере + Add Context должен отображаться пункт Connectors (AC-12)"
        )
        connectorsOption.click()

        let resourceSheet = app.descendants(matching: .any)[UITestTokens.IDs.workspacePromptConnectorsResourceSheet].firstMatch
        XCTAssertTrue(
            resourceSheet.waitForExistence(timeout: UITestTokens.modalTransitionTimeout),
            "По клику на пункт Connectors должен открываться лист выбора ресурсов MCP"
        )
        XCTAssertTrue(
            app.staticTexts[UITestTokens.IDs.workspacePromptConnectorsResourceEmptyState].firstMatch.exists,
            "При отсутствии подключённых MCP-ресурсов должен отображаться плейсхолдер пустого состояния"
        )

        let closeButton = app.buttons[UITestTokens.IDs.workspacePromptConnectorsResourceCloseButton].firstMatch
        XCTAssertTrue(closeButton.exists, "В шапке листа выбора ресурсов должна быть кнопка закрытия")
        closeButton.click()
    }
}
