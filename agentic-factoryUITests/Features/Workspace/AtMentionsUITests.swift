//
//  AtMentionsUITests.swift
//  agentic-factoryUITests
//  Features/Workspace
//  Сквозные UI-тесты плавающего попапа @-меншенов над PromptComposerView:
//  геометрия, честная адаптация к Scratch-режиму, гибридная навигация по категориям,
//  защита от ложных срабатываний (email, backticks) и двусторонняя синхронизация чипов (AC-1..AC-3 / Zero Magic)
//

import XCTest

final class AtMentionsUITests: BaseUITestCase {

    /// Проверяет геометрию и гибридную навигацию плавающего попапа `@` строго над `PromptComposerView`:
    /// 1. Ввод `@` открывает `AtMentionPaletteView` над карточкой композера без сдвига (`0pt` jump) по Y.
    /// 2. В режиме `Scratch` отображаются только сессионные категории (`subagents`, `artifacts`, `mcp`), а проектные категории скрыты (`AC-1`).
    /// 3. Вход в категорию `subagents` показывает кнопку возврата `←` и кандидатов `@explorer`, `@implementer`, `@reviewer`.
    /// 4. Клавиша `Esc` внутри выбранной категории возвращает в корень категорий без закрытия палитры,
    ///    а повторный `Esc` в корне закрывает палитру без потери текста (`AC-2`).
    /// 5. Символ `@` внутри email (`dev@coop.local`) и инлайн-кода (`` `@explorer` ``) не открывает палитру (`AC-2`).
    /// 6. В нижней панели `PromptAccessoryBarView` отсутствует лишняя кнопка `@` (`AC-1`).
    @MainActor
    func testAtMentionFloatingPopoverGeometryCategoryNavigationAndNonTriggerGuards() throws {
        let app = launchApp()

        let promptContainer = app.descendants(matching: .any)[UITestTokens.IDs.workspacePromptContainer].firstMatch
        let promptInput = app.textViews[UITestTokens.IDs.workspacePromptInput].firstMatch
        let sendButton = app.buttons[UITestTokens.IDs.workspacePromptSendButton].firstMatch

        XCTAssertTrue(
            promptInput.waitForExistence(timeout: UITestTokens.launchWaitTimeout),
            "Нативное поле ввода композера промпта должно отображаться в Workspace"
        )

        let baselineComposerFrame = promptContainer.frame

        // 1. Проверяем отсутствие лишней кнопки '@' в PromptAccessoryBarView (AC-1)
        let strayAtButton = app.buttons.matching(NSPredicate(format: "label == '@' OR identifier == 'workspace.prompt.atMentionButton'")).firstMatch
        XCTAssertFalse(
            strayAtButton.exists,
            "В PromptAccessoryBarView не должно быть отдельной кнопки '@' — вызов строго с клавиатуры"
        )

        // 2. Вставляем символ '@' через буфер обмена для независимости от системной раскладки RU/EN
        promptInput.click()
        pasteIntoFocusedInput(UITestTokens.AtMentions.leadingAt, in: app)

        let atMentionPalette = app.descendants(matching: .any)[UITestTokens.IDs.workspacePromptAtMentionPalette].firstMatch
        XCTAssertTrue(
            atMentionPalette.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "При вводе ведущего символа '@' должен открыться плавающий попап At-Mentions"
        )

        // 3. Геометрический инвариант: попап позиционируется строго НАД композером, не сдвигая поле ввода
        let fullPaletteFrame = atMentionPalette.frame
        let composerFrameWithPalette = promptContainer.frame

        XCTAssertEqual(
            composerFrameWithPalette.minY,
            baselineComposerFrame.minY,
            accuracy: UITestTokens.Metrics.promptHeightTolerance,
            "Появление плавающего попапа '@' не должно сдвигать верхнюю границу PromptComposerView"
        )
        XCTAssertEqual(
            composerFrameWithPalette.maxY,
            baselineComposerFrame.maxY,
            accuracy: UITestTokens.Metrics.promptHeightTolerance,
            "Появление плавающего попапа '@' не должно сдвигать нижнюю границу PromptComposerView"
        )
        XCTAssertLessThanOrEqual(
            fullPaletteFrame.maxY,
            composerFrameWithPalette.minY + UITestTokens.Metrics.atMentionPaletteOffsetTolerance,
            "Нижняя грань попапа '@' должна находиться строго выше верхней грани поля ввода"
        )
        XCTAssertGreaterThan(
            fullPaletteFrame.height,
            composerFrameWithPalette.height,
            "Плавающий попап со списком категорий не должен обрезаться по высоте композера"
        )

        // 4. Проверка честного Scratch-режима (AC-1): видны сессионные категории, скрыты проектные
        for categorySlug in UITestTokens.AtMentions.allScratchCategories {
            let categoryRow = app.buttons[UITestTokens.IDs.workspacePromptAtMentionCategoryRow(category: categorySlug)].firstMatch
            XCTAssertTrue(
                categoryRow.exists,
                "Сессионная категория '\(categorySlug)' должна присутствовать в палитре Scratch-режима"
            )
        }

        let filesCategoryRow = app.buttons[UITestTokens.IDs.workspacePromptAtMentionCategoryRow(category: UITestTokens.AtMentions.categoryFilesAndFolders)].firstMatch
        let symbolsCategoryRow = app.buttons[UITestTokens.IDs.workspacePromptAtMentionCategoryRow(category: UITestTokens.AtMentions.categoryASTSymbols)].firstMatch
        let contextCategoryRow = app.buttons[UITestTokens.IDs.workspacePromptAtMentionCategoryRow(category: UITestTokens.AtMentions.categoryContextGraph)].firstMatch
        let gitCategoryRow = app.buttons[UITestTokens.IDs.workspacePromptAtMentionCategoryRow(category: UITestTokens.AtMentions.categoryGit)].firstMatch

        XCTAssertFalse(filesCategoryRow.exists, "Категория Files & Folders должна быть скрыта в Scratch-режиме")
        XCTAssertFalse(symbolsCategoryRow.exists, "Категория Code Symbols должна быть скрыта в Scratch-режиме")
        XCTAssertFalse(contextCategoryRow.exists, "Категория Context Graph должна быть скрыта в Scratch-режиме")
        XCTAssertFalse(gitCategoryRow.exists, "Категория Git должна быть скрыта в Scratch-режиме")

        // 5. Навигация в категорию subagents (AC-2)
        let subagentsRow = app.buttons[UITestTokens.IDs.workspacePromptAtMentionCategoryRow(category: UITestTokens.AtMentions.categorySubagents)].firstMatch
        XCTAssertTrue(subagentsRow.exists)
        subagentsRow.click()

        let backButton = app.buttons[UITestTokens.IDs.workspacePromptAtMentionCategoryBackButton].firstMatch
        XCTAssertTrue(
            backButton.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "После выбора категории в шапке должна появиться кнопка возврата '←'"
        )

        // Кандидаты саб-агентов отряда должны отображаться
        let explorerRow = app.buttons[UITestTokens.IDs.workspacePromptAtMentionPaletteRow(id: UITestTokens.AtMentions.candidateIDExplorer)].firstMatch
        let implementerRow = app.buttons[UITestTokens.IDs.workspacePromptAtMentionPaletteRow(id: UITestTokens.AtMentions.candidateIDImplementer)].firstMatch
        let reviewerRow = app.buttons[UITestTokens.IDs.workspacePromptAtMentionPaletteRow(id: UITestTokens.AtMentions.candidateIDReviewer)].firstMatch

        XCTAssertTrue(explorerRow.exists, "Кандидат @explorer должен отображаться в категории subagents")
        XCTAssertTrue(implementerRow.exists, "Кандидат @implementer должен отображаться в категории subagents")
        XCTAssertTrue(reviewerRow.exists, "Кандидат @reviewer должен отображаться в категории subagents")

        // 6. Нажатие Esc внутри выбранной категории: возвращает в корень категорий без закрытия палитры (AC-2)
        promptInput.typeKey(.escape, modifierFlags: [])

        XCTAssertTrue(atMentionPalette.exists, "Первое нажатие Esc внутри категории не должно закрывать саму палитру")
        XCTAssertTrue(
            waitForDisappearance(of: backButton),
            "Кнопка '←' должна скрыться при возврате в корневой список категорий"
        )
        XCTAssertTrue(subagentsRow.exists, "Корневые категории должны восстановиться после шага назад")

        // 7. Повторное нажатие Esc в корне палитры: закрывает палитру, сохраняя текст '@'
        promptInput.typeKey(.escape, modifierFlags: [])

        XCTAssertTrue(
            waitForDisappearance(of: atMentionPalette),
            "Второе нажатие Esc в корне палитры должно закрыть её"
        )
        XCTAssertTrue(sendButton.isEnabled, "Текст '@' должен сохраниться в поле ввода после закрытия палитры")

        // 8. Защита от ложных срабатываний: email не должен активировать палитру (AC-2)
        pasteIntoFocusedInput(UITestTokens.AtMentions.emailNonTriggerSample, in: app, replaceExisting: true)
        XCTAssertFalse(
            atMentionPalette.exists,
            "Символ '@' внутри email-адреса без ведущего пробела не должен открывать палитру"
        )

        // 9. Защита от ложных срабатываний: инлайн-код `...` не должен активировать палитру (AC-2)
        pasteIntoFocusedInput(UITestTokens.AtMentions.backtickNonTriggerSample, in: app, replaceExisting: true)
        XCTAssertFalse(
            atMentionPalette.exists,
            "Символ '@' внутри обратных кавычек `...` не должен открывать палитру"
        )
    }

    /// Проверяет выбор кандидата `@explorer`, появление плашки в строке чипов и двустороннюю синхронизацию (AC-2, AC-3):
    /// 1. Ввод `@exp` фильтрует список до кандидата `@explorer`.
    /// 2. Нажатие `Return` подтверждает выбор, подставляя `@explorer ` с пробелом в поле ввода.
    /// 3. Над текстовым полем появляется плашка чипа `workspace.prompt.atMention.chip.agent:explorer`.
    /// 4. Нажатие кнопки удаления `×` на чипе удаляет чип и вырезает токен `@explorer` из поля промпта.
    @MainActor
    func testAtMentionExplorerCandidateSelectionTwoWayChipSyncAndRemoval() throws {
        let app = launchApp()

        let promptInput = app.textViews[UITestTokens.IDs.workspacePromptInput].firstMatch
        XCTAssertTrue(promptInput.waitForExistence(timeout: UITestTokens.launchWaitTimeout))

        // 1. Вводим '@exp' для фильтрации саб-агента Explorer
        promptInput.click()
        pasteIntoFocusedInput(UITestTokens.AtMentions.explorerQuery, in: app)

        let atMentionPalette = app.descendants(matching: .any)[UITestTokens.IDs.workspacePromptAtMentionPalette].firstMatch
        XCTAssertTrue(
            atMentionPalette.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "Ввод '@exp' должен отобразить отфильтрованную палитру"
        )

        let explorerRow = app.buttons[UITestTokens.IDs.workspacePromptAtMentionPaletteRow(id: UITestTokens.AtMentions.candidateIDExplorer)].firstMatch
        XCTAssertTrue(
            explorerRow.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "Строка кандидата @explorer должна отображаться в отфильтрованном списке"
        )

        // 2. Выбираем кандидата клавишей Return
        promptInput.typeKey(.return, modifierFlags: [])

        XCTAssertTrue(
            waitForDisappearance(of: atMentionPalette),
            "Выбор кандидата клавишей Return должен закрыть палитру"
        )

        // 3. Проверяем вставку токена с хвостовым пробелом в поле ввода (AC-3)
        let promptTextAfterSelection = (promptInput.value as? String) ?? ""
        XCTAssertTrue(
            promptTextAfterSelection.contains(UITestTokens.AtMentions.explorerTokenWithSpace),
            "В поле ввода должен подставиться токен '@explorer ' с хвостовым пробелом"
        )

        // 4. Проверяем появление плашки чипа над текстовым полем (AC-3)
        let explorerChip = app.descendants(matching: .any)[UITestTokens.IDs.workspacePromptAtMentionChip(id: UITestTokens.AtMentions.candidateIDExplorer)].firstMatch
        XCTAssertTrue(
            explorerChip.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "Плашка прикреплённого меншена @explorer должна появиться в строке вложений над композером"
        )

        // 5. Двусторонняя синхронизация: удаление чипа через кнопку '×' (AC-3)
        let removeChipButton = app.buttons[UITestTokens.IDs.workspacePromptAtMentionChipRemoveButton(id: UITestTokens.AtMentions.candidateIDExplorer)].firstMatch
        XCTAssertTrue(
            removeChipButton.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "Кнопка '×' удаления меншена должна отображаться на плашке чипа"
        )

        removeChipButton.click()

        XCTAssertTrue(
            waitForDisappearance(of: explorerChip),
            "Плашка чипа меншена должна исчезнуть после клика по кнопке удаления '×'"
        )

        // 6. Проверяем, что токен '@explorer' удалён из текста поля ввода (AC-3)
        let promptTextAfterChipRemoval = (promptInput.value as? String) ?? ""
        XCTAssertFalse(
            promptTextAfterChipRemoval.contains(UITestTokens.AtMentions.explorerTokenWithAt),
            "Удаление плашки меншена должно вырезать токен '@explorer' из текста промпта"
        )
    }

    /// Проверяет сосуществование нескольких инлайн-меншенов и клик мышью по строке кандидата (AC-3):
    /// 1. Ввод текста + клик мыши по кандидату подставляет токен с сохранением окружающего контекста.
    /// 2. Добавление второго меншена отображает обе плашки чипов в `PromptAttachmentChipsBarView`.
    @MainActor
    func testMultipleInlineMentionsCoexistWithMouseSelection() throws {
        let app = launchApp()

        let promptInput = app.textViews[UITestTokens.IDs.workspacePromptInput].firstMatch
        XCTAssertTrue(promptInput.waitForExistence(timeout: UITestTokens.launchWaitTimeout))

        // 1. Вводим текст 'Review ' + '@exp'
        promptInput.click()
        pasteIntoFocusedInput("Review @exp", in: app)

        let atMentionPalette = app.descendants(matching: .any)[UITestTokens.IDs.workspacePromptAtMentionPalette].firstMatch
        XCTAssertTrue(atMentionPalette.waitForExistence(timeout: UITestTokens.transitionWaitTimeout))

        let explorerRow = app.buttons[UITestTokens.IDs.workspacePromptAtMentionPaletteRow(id: UITestTokens.AtMentions.candidateIDExplorer)].firstMatch
        XCTAssertTrue(explorerRow.waitForExistence(timeout: UITestTokens.transitionWaitTimeout))

        // Кликаем мышью по строке кандидата
        explorerRow.click()
        XCTAssertTrue(waitForDisappearance(of: atMentionPalette))

        let explorerChip = app.descendants(matching: .any)[UITestTokens.IDs.workspacePromptAtMentionChip(id: UITestTokens.AtMentions.candidateIDExplorer)].firstMatch
        XCTAssertTrue(explorerChip.waitForExistence(timeout: UITestTokens.transitionWaitTimeout))

        // 2. Допечатываем 'with @rev' и выбираем Reviewer
        pasteIntoFocusedInput("with @rev", in: app, replaceExisting: false)
        XCTAssertTrue(atMentionPalette.waitForExistence(timeout: UITestTokens.transitionWaitTimeout))

        let reviewerRow = app.buttons[UITestTokens.IDs.workspacePromptAtMentionPaletteRow(id: UITestTokens.AtMentions.candidateIDReviewer)].firstMatch
        XCTAssertTrue(reviewerRow.waitForExistence(timeout: UITestTokens.transitionWaitTimeout))

        reviewerRow.click()
        XCTAssertTrue(waitForDisappearance(of: atMentionPalette))

        let reviewerChip = app.descendants(matching: .any)[UITestTokens.IDs.workspacePromptAtMentionChip(id: UITestTokens.AtMentions.candidateIDReviewer)].firstMatch
        XCTAssertTrue(reviewerChip.waitForExistence(timeout: UITestTokens.transitionWaitTimeout))

        // Обе плашки должны одновременно присутствовать в строке вложений
        XCTAssertTrue(explorerChip.exists, "Плашка @explorer должна оставаться в строке вложений")
        XCTAssertTrue(reviewerChip.exists, "Плашка @reviewer должна появиться в строке вложений")

        let finalText = (promptInput.value as? String) ?? ""
        XCTAssertTrue(finalText.contains(UITestTokens.AtMentions.explorerTokenWithAt))
        XCTAssertTrue(finalText.contains("@reviewer"))
    }
}
