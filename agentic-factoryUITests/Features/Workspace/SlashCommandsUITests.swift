//
//  SlashCommandsUITests.swift
//  agentic-factoryUITests
//  Features/Workspace
//  Сквозные UI-тесты плавающего absolute-попапа Slash-команд (/) строго над PromptComposerView и интерактивного сценария /grill-me (Sticky Read-Only чип + карточка вариантов с Recommended) на детерминированном офлайн-моке (AC-1..AC-6 / SRP / Zero Magic)
//

import XCTest

final class SlashCommandsUITests: BaseUITestCase {

    /// Проверяет геометрию и интерактивность плавающего попапа `/` в нижней секции `Workspace`:
    /// 1. Ввод `/` открывает `SlashCommandPaletteView` со всеми 5 системными командами `[SYS]` без обрезки по высоте `100pt`.
    /// 2. Попап позиционируется как плавающий верхний слой строго НАД `PromptComposerView` (`palette.frame.maxY <= composer.frame.minY`),
    ///    не перекрывая текстовое поле и не вызывая прыжка (`0pt` jump) самой карточки композера.
    /// 3. Фильтрация `/gr` сужает список до `/grill-me` и компактно уменьшает высоту карточки без пустого пространства, сохраняя нижнюю привязку над композером.
    /// 4. Клавиша `Esc` закрывает попап без потери фокуса поля ввода, стрелка `↓` + `Return` вставляет выбранную команду без отправки промпта,
    ///    а прямой клик мышью по строке попапа выбирает команду с первого нажатия.
    @MainActor
    func testSlashCommandFloatingPopoverAboveComposerFilteringKeyboardAndMouseSelection() throws {
        let app = launchApp()

        let promptContainer = app.descendants(matching: .any)[UITestTokens.IDs.workspacePromptContainer].firstMatch
        let promptInput = app.textViews[UITestTokens.IDs.workspacePromptInput].firstMatch
        let sendButton = app.buttons[UITestTokens.IDs.workspacePromptSendButton].firstMatch

        XCTAssertTrue(
            promptInput.waitForExistence(timeout: UITestTokens.launchWaitTimeout),
            "Нативное поле ввода композера промпта должно отображаться в нижней секции Workspace"
        )

        let baselineComposerFrame = promptContainer.frame

        // 1. Вставляем '/' независимо от системной раскладки клавиатуры macOS (RU/EN)
        promptInput.click()
        pasteIntoFocusedInput(UITestTokens.SlashCommands.leadingSlash, in: app)

        let slashPalette = app.descendants(matching: .any)[UITestTokens.IDs.workspacePromptSlashPalette].firstMatch
        XCTAssertTrue(
            slashPalette.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "При вводе ведущего символа '/' должен появиться плавающий попап Slash-команд"
        )

        // 2. Геометрический инвариант: попап висит СТРОГО НАД карточкой композера, не перекрывая инпут и не сдвигая его
        let fullPaletteFrame = slashPalette.frame
        let composerFrameWithPalette = promptContainer.frame

        XCTAssertEqual(
            composerFrameWithPalette.minY,
            baselineComposerFrame.minY,
            accuracy: UITestTokens.Metrics.promptHeightTolerance,
            "Появление плавающего попапа '/' не должно сдвигать верхнюю границу PromptComposerView"
        )
        XCTAssertEqual(
            composerFrameWithPalette.maxY,
            baselineComposerFrame.maxY,
            accuracy: UITestTokens.Metrics.promptHeightTolerance,
            "Появление плавающего попапа '/' не должно сдвигать нижнюю границу PromptComposerView"
        )
        XCTAssertLessThanOrEqual(
            fullPaletteFrame.maxY,
            composerFrameWithPalette.minY + UITestTokens.Metrics.slashPaletteOffsetTolerance,
            "Нижняя грань плавающего попапа '/' должна находиться строго ВЫШЕ верхней грани поля ввода (не перекрывая его)"
        )
        XCTAssertGreaterThan(
            fullPaletteFrame.height,
            composerFrameWithPalette.height,
            "Плавающий попап со списком всех команд не должен зажиматься в 100pt высоты пустого композера"
        )

        // Все 5 встроенных команд [SYS] должны экспортироваться как нативные кнопки и быть в списке сразу
        for slug in UITestTokens.SlashCommands.allBuiltInSlugs {
            let rowButton = app.buttons[UITestTokens.IDs.workspacePromptSlashPaletteRow(slug: slug)].firstMatch
            XCTAssertTrue(
                rowButton.exists,
                "Системная команда /\(slug) должна отображаться в попапе как доступная кнопка"
            )
        }

        let planRowButton = app.buttons[
            UITestTokens.IDs.workspacePromptSlashPaletteRow(slug: UITestTokens.SlashCommands.slugPlan)
        ].firstMatch
        let learnRowButton = app.buttons[
            UITestTokens.IDs.workspacePromptSlashPaletteRow(slug: UITestTokens.SlashCommands.slugLearn)
        ].firstMatch

        // Проверяем, что при 5 строках попап обтягивает контент строго без пустых полей сверху (под шапкой) и снизу
        XCTAssertLessThanOrEqual(
            planRowButton.frame.minY - fullPaletteFrame.minY,
            UITestTokens.Metrics.slashPaletteTopHeaderBandMaxHeight,
            "Первая строка (/plan) должна плотно прилегать к шапке попапа без пустого поля сверху"
        )
        XCTAssertLessThanOrEqual(
            fullPaletteFrame.maxY - learnRowButton.frame.maxY,
            UITestTokens.Metrics.slashPaletteBottomInsetMaxGap,
            "Пятая строка (/learn) должна плотно прилегать к нижней грани попапа без пустого поля снизу"
        )

        // 3. Фильтрация '/gr' оставляет '/grill-me' и компактно сжимает высоту попапа сверху вниз без пустых полос
        pasteIntoFocusedInput(UITestTokens.SlashCommands.grillPrefixQuery, in: app, replaceExisting: true)

        let grillRowButton = app.buttons[
            UITestTokens.IDs.workspacePromptSlashPaletteRow(slug: UITestTokens.SlashCommands.slugGrillMe)
        ].firstMatch

        XCTAssertTrue(grillRowButton.exists, "После ввода '/gr' команда /grill-me должна остаться в попапе")
        XCTAssertTrue(
            waitForDisappearance(of: planRowButton),
            "После ввода '/gr' несовпадающая команда /plan должна скрыться из попапа"
        )

        let filteredPaletteFrame = slashPalette.frame
        XCTAssertLessThan(
            filteredPaletteFrame.height,
            fullPaletteFrame.height,
            "При фильтрации до одной команды попап должен компактно уменьшать высоту по контенту"
        )
        XCTAssertLessThanOrEqual(
            grillRowButton.frame.minY - filteredPaletteFrame.minY,
            UITestTokens.Metrics.slashPaletteTopHeaderBandMaxHeight,
            "При одной строке в попапе не должно появляться пустое пространство сверху над строкой"
        )
        XCTAssertLessThanOrEqual(
            filteredPaletteFrame.maxY - grillRowButton.frame.maxY,
            UITestTokens.Metrics.slashPaletteBottomInsetMaxGap,
            "При одной строке в попапе не должно появляться пустое пространство снизу под строкой"
        )
        XCTAssertLessThanOrEqual(
            filteredPaletteFrame.maxY,
            composerFrameWithPalette.minY + UITestTokens.Metrics.slashPaletteOffsetTolerance,
            "Отфильтрованный попап должен оставаться привязанным строго над верхней гранью PromptComposerView"
        )

        // 4. Нажатие Esc закрывает только попап, не отправляя и не очищая черновик
        promptInput.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(
            waitForDisappearance(of: slashPalette),
            "Клавиша Esc должна закрывать плавающий попап Slash-команд"
        )
        XCTAssertTrue(sendButton.isEnabled, "После закрытия попапа по Esc введённый текст остаётся в поле промпта")

        // 5. Обычный путь к файлу ('Core/plan' без пробела перед слэшем) НЕ должен открывать попап
        pasteIntoFocusedInput(UITestTokens.SlashCommands.filePathNonTriggerSample, in: app, replaceExisting: true)
        XCTAssertFalse(
            slashPalette.exists,
            "Символ '/' внутри пути к файлу без пробела перед ним не должен вызывать попап автодополнения"
        )

        // 6. Пошаговый ввод в середине текста ('волтлудвтй ' -> допечатываем '/'): попап открывается и подставляет команду на место '/' без удаления текста вокруг
        pasteIntoFocusedInput(UITestTokens.SlashCommands.cyrillicMidTextPrefix, in: app, replaceExisting: true)
        XCTAssertFalse(slashPalette.exists, "До ввода '/' попап не должен отображаться")

        pasteIntoFocusedInput(UITestTokens.SlashCommands.leadingSlash, in: app, replaceExisting: false)
        XCTAssertTrue(
            slashPalette.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "Допечатывание '/' после текста и пробела должно открывать плавающий попап в любом месте промпта"
        )

        promptInput.typeKey(.downArrow, modifierFlags: [])
        promptInput.typeKey(.return, modifierFlags: [])

        XCTAssertTrue(
            waitForDisappearance(of: slashPalette),
            "Подтверждение выбора команды клавишей Return должно закрыть попап и вставить '/grill-me '"
        )
        let currentValueAfterMidTextKeyboardSelect = (promptInput.value as? String) ?? ""
        XCTAssertEqual(
            currentValueAfterMidTextKeyboardSelect,
            "\(UITestTokens.SlashCommands.cyrillicMidTextPrefix)\(UITestTokens.SlashCommands.grillExpandedPrefix)",
            "Выбор команды в середине текста должен заменять только токен '/', сохраняя весь предшествующий текст промпта"
        )

        // 7. Перенос строки (Shift+Return) + '/' + клик мышью по '/plan' в многострочном промпте
        promptInput.typeKey(.return, modifierFlags: [.shift])
        pasteIntoFocusedInput(UITestTokens.SlashCommands.leadingSlash, in: app, replaceExisting: false)
        XCTAssertTrue(slashPalette.waitForExistence(timeout: UITestTokens.transitionWaitTimeout))
        XCTAssertTrue(planRowButton.waitForExistence(timeout: UITestTokens.transitionWaitTimeout))

        planRowButton.click()

        XCTAssertTrue(
            waitForDisappearance(of: slashPalette),
            "Клик мышью по строке /plan в плавающем попапе должен выбрать команду с первого клика и закрыть попап"
        )
        let currentValueAfterMultilineMouseSelect = (promptInput.value as? String) ?? ""
        let expectedMultilineText = "\(UITestTokens.SlashCommands.cyrillicMidTextPrefix)"
            + "\(UITestTokens.SlashCommands.grillExpandedPrefix)"
            + "\(UITestTokens.SlashCommands.newlineSeparator)"
            + "\(UITestTokens.SlashCommands.planExpandedPrefix)"
        XCTAssertEqual(
            currentValueAfterMultilineMouseSelect,
            expectedMultilineText,
            "Клик мышью по строке в попапе после переноса строки должен подставить '/plan ', сохранив предыдущие строки"
        )
    }

    /// Проверяет лимит высоты ровно в 5 строк и вертикальную прокрутку при количестве команд больше 5 (`5 [SYS] + 2 [SKILL] = 7`):
    /// 1. Карточка попапа ограничивается высотой ровно 5 строк (не растягивается на 6-ю и 7-ю строки и не оставляет пустот).
    /// 2. Навигация стрелкой `↓` прокручивает `ScrollView` до 7-й команды (`/beta-review`), а `Return` вставляет её в промпт.
    @MainActor
    func testSlashCommandPaletteCapsAtExactFiveRowsAndScrollsWhenMoreThanFiveCommandsExist() throws {
        try seedGlobalSkillsForOverflowTest()

        let app = launchApp()
        let promptInput = app.textViews[UITestTokens.IDs.workspacePromptInput].firstMatch
        XCTAssertTrue(promptInput.waitForExistence(timeout: UITestTokens.launchWaitTimeout))

        promptInput.click()
        pasteIntoFocusedInput(UITestTokens.SlashCommands.leadingSlash, in: app)

        let slashPalette = app.descendants(matching: .any)[UITestTokens.IDs.workspacePromptSlashPalette].firstMatch
        XCTAssertTrue(slashPalette.waitForExistence(timeout: UITestTokens.transitionWaitTimeout))

        let planRowButton = app.buttons[
            UITestTokens.IDs.workspacePromptSlashPaletteRow(slug: UITestTokens.SlashCommands.slugPlan)
        ].firstMatch
        let grillRowButton = app.buttons[
            UITestTokens.IDs.workspacePromptSlashPaletteRow(slug: UITestTokens.SlashCommands.slugGrillMe)
        ].firstMatch
        let betaSkillRowButton = app.buttons[
            UITestTokens.IDs.workspacePromptSlashPaletteRow(slug: UITestTokens.SlashCommands.overflowSkillBetaSlug)
        ].firstMatch

        XCTAssertTrue(planRowButton.exists)
        XCTAssertTrue(grillRowButton.exists)
        XCTAssertTrue(
            betaSkillRowButton.exists,
            "Седьмая команда (/beta-review [SKILL]) должна присутствовать внутри ScrollView попапа"
        )

        // Точный геометрический расчёт высоты 5 строк из реальных фреймов первой и второй строк + шапки + нижнего отступа
        let overflowPaletteFrame = slashPalette.frame
        let headerAndTopInset = planRowButton.frame.minY - overflowPaletteFrame.minY
        let singleRowStride = grillRowButton.frame.minY - planRowButton.frame.minY
        let visibleRowCount = Double(UITestTokens.Metrics.slashPaletteMaxVisibleRows)
        let expectedExactFiveRowHeight = headerAndTopInset
            + ((visibleRowCount - 1.0) * singleRowStride)
            + planRowButton.frame.height
            + UITestTokens.Metrics.slashPalettePadding

        XCTAssertEqual(
            overflowPaletteFrame.height,
            expectedExactFiveRowHeight,
            accuracy: UITestTokens.Metrics.slashPaletteExactRowCapTolerance,
            "При 7 командах высота попапа должна быть ограничена ровно 5 строками (с появлением скролла), не растягиваясь дальше"
        )

        // Прокручиваем стрелкой вниз с индекса 0 (/plan) до индекса 6 (/beta-review) и подтверждаем выбор клавишей Return
        for _ in 0..<6 {
            promptInput.typeKey(.downArrow, modifierFlags: [])
        }
        promptInput.typeKey(.return, modifierFlags: [])

        XCTAssertTrue(
            waitForDisappearance(of: slashPalette),
            "Выбор прокрученной 7-й команды клавишей Return должен закрыть попап"
        )
        let currentPromptValue = (promptInput.value as? String) ?? ""
        XCTAssertEqual(
            currentPromptValue,
            UITestTokens.SlashCommands.overflowSkillBetaExpandedPrefix,
            "Прокрутка стрелками ниже 5-й строки и нажатие Return должны вставить 7-ю команду '/beta-review '"
        )
    }

    /// Проверяет полный UI-сценарий режима `/grill-me` с детерминированным офлайн-моком (`MCP_COOP_TEST_SLASH_MOCK_MODE=1`):
    /// 1. Выбор `/grill-me` из попапа и отправка запроса активируют липкий чип `/grill-me · Read-Only` в композере и бейдж `/grill-me` в баббле пользователя.
    /// 2. Мок возвращает ответ с `<grill_me_question>` — сырой XML скрыт из видимого текста, а под сообщением рендерится карточка
    ///    `AgentOutputInteractiveQuestionCardView` с заголовком `Alignment Question`, бейджем `Recommended` и активными кнопками вариантов.
    /// 3. Клик по рекомендованному варианту автоматически отправляет ответ следующим ходом, переводит предыдущую карточку в отвеченное (`!isEnabled`) состояние,
    ///    доставляет финальное сообщение выравнивания и сохраняет липкий чип `Read-Only` до нажатия кнопки `×`.
    @MainActor
    func testGrillMeMockFlowRendersStickyReadOnlyChipAndInteractiveQuestionCard() throws {
        let app = launchApp(extraEnvironment: [
            UITestTokens.envKeyTestSlashMockMode: UITestTokens.envFlagEnabled
        ])

        let promptInput = app.textViews[UITestTokens.IDs.workspacePromptInput].firstMatch
        let sendButton = app.buttons[UITestTokens.IDs.workspacePromptSendButton].firstMatch

        XCTAssertTrue(
            promptInput.waitForExistence(timeout: UITestTokens.launchWaitTimeout),
            "Нативное поле ввода композера промпта должно отображаться при запуске"
        )

        // 1. Выбираем /grill-me через попап (после текста + пробела + '/gr') и отправляем
        promptInput.click()
        pasteIntoFocusedInput(
            "\(UITestTokens.SamplePrompts.singleLine) \(UITestTokens.SlashCommands.grillPrefixQuery)",
            in: app
        )

        let grillRowButton = app.buttons[
            UITestTokens.IDs.workspacePromptSlashPaletteRow(slug: UITestTokens.SlashCommands.slugGrillMe)
        ].firstMatch
        XCTAssertTrue(grillRowButton.waitForExistence(timeout: UITestTokens.transitionWaitTimeout))
        grillRowButton.click()

        XCTAssertTrue(sendButton.isEnabled)
        sendButton.click()

        // 2. Проверяем активацию липкого чипа '/grill-me · Read-Only' в нижней панели композера (AC-5)
        let stickyChip = app.descendants(matching: .any)[UITestTokens.IDs.workspacePromptStickyModeChip].firstMatch
        XCTAssertTrue(
            stickyChip.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "После отправки /grill-me в нижней панели композера должен появиться липкий чип Sticky Read-Only"
        )
        XCTAssertTrue(
            app.staticTexts[UITestTokens.SlashCommands.grillStickyChipLabel].firstMatch.exists,
            "На чипе режима должна отображаться метка '/grill-me · Read-Only'"
        )

        // Проверяем бейдж '/grill-me' внутри пользовательского баббла в ленте диалога (AC-11)
        let slashBadgePredicate = NSPredicate(
            format: "identifier BEGINSWITH %@",
            UITestTokens.IDs.workspaceOutputUserSlashBadgePrefix
        )
        let userSlashBadge = app.staticTexts.matching(slashBadgePredicate).firstMatch
        XCTAssertTrue(
            userSlashBadge.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "В баббле пользователя должен отображаться акцентный бейдж вызванной команды /grill-me"
        )
        let resolvedBadgeText = (userSlashBadge.value as? String) ?? userSlashBadge.label
        XCTAssertEqual(resolvedBadgeText, UITestTokens.SlashCommands.grillDisplayBadge)

        // 3. Проверяем рендер интерактивной карточки вопроса AgentOutputInteractiveQuestionCardView (AC-6)
        let grillCardPredicate = NSPredicate(
            format: "identifier BEGINSWITH %@",
            UITestTokens.IDs.workspaceOutputGrillCardPrefix
        )
        let grillCard = app.descendants(matching: .any).matching(grillCardPredicate).firstMatch
        XCTAssertTrue(
            grillCard.waitForExistence(timeout: UITestTokens.launchWaitTimeout),
            "Под ответом агента в режиме /grill-me должна отрендериться интерактивная карточка вопроса"
        )

        XCTAssertTrue(
            app.staticTexts[UITestTokens.SlashCommands.grillCardHeader].firstMatch.exists,
            "На карточке /grill-me должен отображаться заголовок Alignment Question"
        )

        let rawXMLPredicate = NSPredicate(
            format: "value CONTAINS %@ OR label CONTAINS %@",
            UITestTokens.SlashCommands.rawGrillXMLTag,
            UITestTokens.SlashCommands.rawGrillXMLTag
        )
        XCTAssertEqual(
            app.staticTexts.matching(rawXMLPredicate).count,
            0,
            "Сырой служебный тег <grill_me_question> должен быть полностью вырезан из видимого Markdown"
        )

        let recommendedOptionPredicate = NSPredicate(
            format: "identifier BEGINSWITH %@ AND identifier ENDSWITH %@",
            UITestTokens.IDs.workspaceOutputGrillOptionPrefix,
            UITestTokens.SlashCommands.mockRecommendedOptionSuffix
        )
        let recommendedOptionButton = app.buttons.matching(recommendedOptionPredicate).firstMatch
        XCTAssertTrue(
            recommendedOptionButton.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "Кнопка рекомендованного варианта ответа должна быть доступна в дереве доступности"
        )
        XCTAssertTrue(
            recommendedOptionButton.label.localizedCaseInsensitiveContains(UITestTokens.SlashCommands.grillRecommendedBadge),
            "Первый вариант ответа должен содержать бейдж Recommended в метке кнопки"
        )
        XCTAssertTrue(
            recommendedOptionButton.isEnabled,
            "Кнопка варианта в активной карточке /grill-me должна быть кликабельной"
        )

        // 4. Кликаем по рекомендованной опции: вариант отправляется следующим ходом, карточка блокируется, чип Read-Only сохраняется
        recommendedOptionButton.click()

        let followUpSummaryPredicate = NSPredicate(
            format: "value CONTAINS %@ OR label CONTAINS %@",
            UITestTokens.SlashCommands.mockFollowUpAlignmentSummary,
            UITestTokens.SlashCommands.mockFollowUpAlignmentSummary
        )
        let followUpText = app.staticTexts.matching(followUpSummaryPredicate).firstMatch
        XCTAssertTrue(
            followUpText.waitForExistence(timeout: UITestTokens.launchWaitTimeout),
            "Клик по варианту ответа карточки /grill-me должен автоматически отправить выбор и получить следующий ответ агента"
        )
        XCTAssertFalse(
            recommendedOptionButton.isEnabled,
            "После выбора варианта предыдущая карточка /grill-me должна перейти в неактивное (отвеченное) состояние"
        )
        XCTAssertTrue(
            stickyChip.exists,
            "Липкий режим '/grill-me · Read-Only' должен сохраняться активным между ходами интервью"
        )

        // 5. Нажатие кнопки '×' на чипе снимает липкий режим Sticky Read-Only
        let dismissChipButton = app.buttons[UITestTokens.IDs.workspacePromptStickyModeDismissButton].firstMatch
        XCTAssertTrue(dismissChipButton.exists, "На чипе Sticky Read-Only должна быть кнопка снятия режима (×)")
        dismissChipButton.click()

        XCTAssertTrue(
            waitForDisappearance(of: stickyChip),
            "Нажатие '×' на чипе должно мгновенно снимать режим Sticky Read-Only"
        )
    }

    // MARK: - Приватные фикстуры навыков для теста переполнения (> 5 строк)

    private func seedGlobalSkillsForOverflowTest() throws {
        guard let profileRootURL else {
            return
        }
        let skillsRootURL = profileRootURL
            .appendingPathComponent(UITestTokens.SlashCommands.configFolderName, isDirectory: true)
            .appendingPathComponent(UITestTokens.SlashCommands.skillsFolderName, isDirectory: true)

        let skillSlugs = [
            UITestTokens.SlashCommands.overflowSkillAlphaSlug,
            UITestTokens.SlashCommands.overflowSkillBetaSlug
        ]
        for slug in skillSlugs {
            let folderURL = skillsRootURL.appendingPathComponent(slug, isDirectory: true)
            try FileManager.default.createDirectory(at: folderURL, withIntermediateDirectories: true)
            let skillFileURL = folderURL.appendingPathComponent(
                UITestTokens.SlashCommands.skillMarkdownFileName,
                isDirectory: false
            )
            let markdown = UITestTokens.SlashCommands.sampleSkillMarkdown(
                slug: slug,
                summary: "Automated skill \(slug)"
            )
            try markdown.write(to: skillFileURL, atomically: true, encoding: .utf8)
        }
    }
}
