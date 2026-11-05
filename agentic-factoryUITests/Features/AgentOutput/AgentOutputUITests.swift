//
//  AgentOutputUITests.swift
//  agentic-factoryUITests
//  Features/AgentOutput
//  Изолированные UI-тесты безрамочной области вывода текста диалога агента (Features.AgentOutput): расположение между разделителем и PromptComposer, отступы ~30pt, бабблы пользователя, ховер-панель отката и правый dot-рейл (AC-1, AC-2, AC-3, AC-9 / SRP / Zero Magic)
//

import XCTest

final class AgentOutputUITests: BaseUITestCase {

    /// Проверяет расположение и поведение безрамочной области вывода текста (`AgentOutputView`):
    /// 1. Находится строго между разделителем верхней секции `Workspace` и нижним `PromptComposerView`.
    /// 2. Соблюдает вертикальный отступ `30pt` от верхней разделительной линии и `30pt` до `PromptComposerView`.
    /// 3. До отправки сообщений показывает ненавязчивый плейсхолдер пустого потока, а после отправки из `PromptComposer` отображает сообщение в потоке вывода.
    @MainActor
    func testAgentOutputLayoutSpacingAndMessageStreamSubmission() throws {
        let app = launchApp()

        let sectionDivider = app.descendants(matching: .any)[UITestTokens.IDs.workspaceSectionDivider].firstMatch
        let outputScrollView = app.descendants(matching: .any)[UITestTokens.IDs.workspaceOutputScrollView].firstMatch
        let checkoutSelectorButton = app.buttons[UITestTokens.IDs.workspaceCheckoutSelectorButton].firstMatch
        let promptContainer = app.descendants(matching: .any)[UITestTokens.IDs.workspacePromptContainer].firstMatch
        let promptInput = app.textViews[UITestTokens.IDs.workspacePromptInput].firstMatch
        let sendButton = app.buttons[UITestTokens.IDs.workspacePromptSendButton].firstMatch

        XCTAssertTrue(
            outputScrollView.waitForExistence(timeout: UITestTokens.launchWaitTimeout),
            "Скроллируемая безрамочная область вывода текста должна отображаться в нижней секции Workspace"
        )
        XCTAssertTrue(sectionDivider.exists, "Разделитель секций Workspace должен существовать")
        XCTAssertTrue(checkoutSelectorButton.exists, "Кнопка селектора ветки / Worktree должна существовать под областью вывода")
        XCTAssertTrue(promptContainer.exists, "Контейнер PromptComposer должен существовать под областью вывода")

        // Проверяем вертикальные отступы ~30pt сверху (от разделителя) и снизу (до селектора ветки перед PromptComposer)
        let topGap = outputScrollView.frame.minY - sectionDivider.frame.maxY
        let bottomGap = checkoutSelectorButton.frame.minY - outputScrollView.frame.maxY

        XCTAssertEqual(
            topGap,
            UITestTokens.Metrics.outputVerticalSpacing,
            accuracy: UITestTokens.Metrics.outputVerticalSpacingTolerance,
            "Отступ сверху от разделителя секций до окна вывода текста должен составлять ~30pt"
        )
        XCTAssertEqual(
            bottomGap,
            UITestTokens.Metrics.outputVerticalSpacing,
            accuracy: UITestTokens.Metrics.outputVerticalSpacingTolerance,
            "Отступ снизу от окна вывода текста до селектора ветки над PromptComposer должен составлять ~30pt"
        )

        // До отправки промпта отображается плейсхолдер пустого потока
        let emptyStateText = app.staticTexts[UITestTokens.IDs.workspaceOutputEmptyState].firstMatch
        XCTAssertTrue(emptyStateText.exists, "В пустой области вывода должен отображаться плейсхолдер")

        // Вводим и отправляем промпт (только цифры и пробелы — независимо от RU/EN раскладки)
        promptInput.click()
        promptInput.typeText(UITestTokens.SamplePrompts.singleLine)
        XCTAssertTrue(sendButton.isEnabled)
        sendButton.click()

        // Проверяем, что отправленное сообщение появилось в безрамочном окне вывода текста
        let submittedMessage = app.staticTexts[UITestTokens.SamplePrompts.singleLine].firstMatch
        XCTAssertTrue(
            submittedMessage.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "Отправленный из PromptComposer текст должен мгновенно отображаться в области вывода диалога"
        )
    }

    /// Проверяет интерактивные элементы диалога (AC-1, AC-2, AC-3, AC-9):
    /// 1. После отправки промпта появляется правосторонний баббл сообщения пользователя (`workspace.output.userBubble.*`).
    /// 2. Справа от области вывода появляется вертикальный навигационный dot-рейл якорей (`workspace.output.anchorRail`).
    /// 3. При наведении курсора (`hover()`) на баббл появляется ховер-панель (`workspace.output.userHoverBar.*`) с кнопкой отката (`workspace.output.userUndo.*`).
    /// 4. Нажатие на кнопку отката открывает модальное окно `Confirm Undo` (`workspace.output.undoModal`) с кнопками Cancel и Confirm.
    /// 5. Нажатие Cancel плавно закрывает модальное окно.
    @MainActor
    func testUserTurnBubbleInteractiveHoverUndoAndAnchorRail() throws {
        let app = launchApp()

        let promptInput = app.textViews[UITestTokens.IDs.workspacePromptInput].firstMatch
        let sendButton = app.buttons[UITestTokens.IDs.workspacePromptSendButton].firstMatch

        XCTAssertTrue(
            promptInput.waitForExistence(timeout: UITestTokens.launchWaitTimeout),
            "Поле ввода промпта должно отображаться в интерфейсе"
        )

        promptInput.click()
        promptInput.typeText(UITestTokens.SamplePrompts.singleLine)
        XCTAssertTrue(sendButton.isEnabled, "Кнопка отправки промпта должна стать активной")
        sendButton.click()

        // 1. Проверяем появление правостороннего баббла пользователя (AC-1)
        let bubblePredicate = NSPredicate(
            format: "identifier BEGINSWITH %@",
            UITestTokens.IDs.workspaceOutputUserBubblePrefix
        )
        let userBubble = app.descendants(matching: .any).matching(bubblePredicate).firstMatch
        XCTAssertTrue(
            userBubble.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "После отправки промпта в потоке вывода должен появиться адаптивный баббл пользователя"
        )

        // 2. Проверяем появление правого вертикального dot-рейла якорей (AC-9)
        let anchorRail = app.descendants(matching: .any)[UITestTokens.IDs.workspaceOutputAnchorRail].firstMatch
        XCTAssertTrue(
            anchorRail.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "Справа от области вывода должен появиться вертикальный dot-рейл навигации по якорям"
        )

        let dotPredicate = NSPredicate(
            format: "identifier BEGINSWITH %@",
            UITestTokens.IDs.workspaceOutputAnchorDotPrefix
        )
        let anchorDot = app.buttons.matching(dotPredicate).firstMatch
        XCTAssertTrue(
            anchorDot.exists,
            "В навигационном dot-рейле должна отображаться точка для отправленного пользовательского хода"
        )

        // 3. Проверяем появление ховер-панели действий при наведении курсора на баббл (AC-2)
        userBubble.hover()

        let hoverBarPredicate = NSPredicate(
            format: "identifier BEGINSWITH %@",
            UITestTokens.IDs.workspaceOutputUserHoverBarPrefix
        )
        let hoverBar = app.descendants(matching: .any).matching(hoverBarPredicate).firstMatch
        XCTAssertTrue(
            hoverBar.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "Под бабблом пользователя при наведении курсора должна появляться ховер-панель действий"
        )

        let undoButtonPredicate = NSPredicate(
            format: "identifier BEGINSWITH %@",
            UITestTokens.IDs.workspaceOutputUserUndoButtonPrefix
        )
        let undoButton = app.buttons.matching(undoButtonPredicate).firstMatch
        XCTAssertTrue(
            undoButton.waitForExistence(timeout: UITestTokens.transitionWaitTimeout),
            "На ховер-панели действий должна отображаться кнопка отката к чекпоинту"
        )

        // 4. Проверяем открытие модального окна Confirm Undo по клику на кнопку отката (AC-3)
        undoButton.click()

        let undoModal = app.descendants(matching: .any)[UITestTokens.IDs.workspaceOutputUndoModal].firstMatch
        XCTAssertTrue(
            undoModal.waitForExistence(timeout: UITestTokens.modalTransitionTimeout),
            "Нажатие на кнопку отката должно открывать модальное окно Confirm Undo"
        )

        let cancelButton = app.buttons[UITestTokens.IDs.workspaceOutputUndoModalCancelButton].firstMatch
        let confirmButton = app.buttons[UITestTokens.IDs.workspaceOutputUndoModalConfirmButton].firstMatch

        XCTAssertTrue(cancelButton.exists, "Кнопка Cancel должна присутствовать в модальном окне Confirm Undo")
        XCTAssertTrue(confirmButton.exists, "Кнопка Confirm должна присутствовать в модальном окне Confirm Undo")

        // 5. Закрываем модальное окно кнопкой Cancel
        cancelButton.click()
        XCTAssertTrue(
            waitForDisappearance(of: undoModal, timeout: UITestTokens.modalTransitionTimeout),
            "Модальное окно Confirm Undo должно закрываться при нажатии на кнопку Cancel"
        )
    }
}
