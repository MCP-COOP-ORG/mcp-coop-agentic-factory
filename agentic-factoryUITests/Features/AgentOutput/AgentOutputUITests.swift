//
//  AgentOutputUITests.swift
//  agentic-factoryUITests
//  Features/AgentOutput
//  Изолированные UI-тесты безрамочной области вывода текста диалога агента (Features.AgentOutput): расположение между разделителем и PromptComposer, отступы ~30pt и отображение отправленных сообщений (SRP / SOLID)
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
}
