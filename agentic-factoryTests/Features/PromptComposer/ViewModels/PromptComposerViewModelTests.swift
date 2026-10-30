//
//  PromptComposerViewModelTests.swift
//  agentic-factoryTests
//  Features/PromptComposer/ViewModels
//  Изолированные модульные тесты PromptComposerViewModel: ввод текста, canSendPrompt, submitPrompt, фокус и динамическая высота 50pt...180pt (SRP / SOLID)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("Тестирование PromptComposerViewModel (Features.PromptComposer)")
@MainActor
struct PromptComposerViewModelTests {

    @Test("Композер промпта по умолчанию пуст, не в фокусе, а кнопка отправки неактивна для пустой и пробельной строки")
    func promptComposerInitialAndWhitespaceValidation() {
        let viewModel = PromptComposerViewModel()
        #expect(viewModel.promptText.isEmpty)
        #expect(!viewModel.canSendPrompt)
        #expect(!viewModel.isFocused)

        viewModel.promptText = "   \n\t  "
        #expect(!viewModel.canSendPrompt)

        viewModel.promptText = "Create agent pipeline"
        #expect(viewModel.canSendPrompt)
    }

    @Test("Отправка промпта передаёт введённый текст в колбэк, очищает поле ввода, сбрасывает высоту и деактивирует кнопку")
    func submitPromptClearsInputAndNotifiesCallback() {
        var submittedTexts: [String] = []
        var voiceTriggeredCount = 0

        let viewModel = PromptComposerViewModel(
            initialPromptText: "Run harness verification",
            onSubmitPrompt: { text in
                submittedTexts.append(text)
            },
            onVoiceInputTriggered: {
                voiceTriggeredCount += 1
            }
        )
        viewModel.updateMeasuredTextHeight(76)

        #expect(viewModel.canSendPrompt)
        viewModel.submitPrompt()

        #expect(submittedTexts == ["Run harness verification"])
        #expect(viewModel.promptText.isEmpty)
        #expect(viewModel.measuredTextHeight == 0)
        #expect(!viewModel.canSendPrompt)

        // Повторная отправка при пустом поле ничего не делает
        viewModel.submitPrompt()
        #expect(submittedTexts.count == 1)

        // Проверка триггера голосового ввода
        viewModel.triggerVoiceInput()
        #expect(voiceTriggeredCount == 1)
    }

    @Test("Методы focus и unfocus корректно переключают состояние фокуса композера промпта")
    func promptFocusAndUnfocusTransitions() {
        let viewModel = PromptComposerViewModel()
        #expect(!viewModel.isFocused)

        viewModel.focus()
        #expect(viewModel.isFocused)

        viewModel.unfocus()
        #expect(!viewModel.isFocused)
    }

    @Test("Высота карточки композера начинается со 100pt, растёт по мере добавления строк и ограничивается максимумом 180pt")
    func containerHeightStartsAtOneHundredAndCapsAtOneHundredEighty() {
        let viewModel = PromptComposerViewModel()
        let dimensions = WarmGraphiteTheme().dimensions

        #expect(dimensions.workspacePromptMinHeight == 100)
        #expect(dimensions.workspacePromptMaxHeight == 180)
        #expect(dimensions.workspacePromptMinInputHeight == 52)

        // 1. Пустое или короткое поле (measuredTextHeight <= 52pt) -> ровно 100pt
        #expect(viewModel.containerHeight(forMeasuredTextHeight: 0, dimensions: dimensions) == 100)
        #expect(viewModel.containerHeight(forMeasuredTextHeight: 18, dimensions: dimensions) == 100)
        #expect(viewModel.containerHeight(forMeasuredTextHeight: 52, dimensions: dimensions) == 100)

        // 2. Многострочный текст (например, 5 строк = 88pt, прирост +36pt относительно 52pt) -> 100 + 36 = 136pt
        let expandedHeight = viewModel.containerHeight(forMeasuredTextHeight: 88, dimensions: dimensions)
        #expect(expandedHeight == 136)
        #expect(expandedHeight > dimensions.workspacePromptMinHeight)
        #expect(expandedHeight < dimensions.workspacePromptMaxHeight)

        // 3. Длинный текст (> 200pt) -> ограничивается ровно 180pt, дальнейший текст уходит в нативный скролл
        let cappedHeight = viewModel.containerHeight(forMeasuredTextHeight: 240, dimensions: dimensions)
        #expect(cappedHeight == dimensions.workspacePromptMaxHeight)
        #expect(cappedHeight == 180)
    }

    @Test("Локализованные строки и дизайн-токены композера промпта валидны")
    func promptComposerStringsAndDesignTokensAreValid() {
        let dimensions = WarmGraphiteTheme().dimensions
        #expect(!AppStrings.workspacePromptPlaceholder.isEmpty)
        #expect(!AppStrings.workspacePromptVoiceTooltip.isEmpty)
        #expect(!AppStrings.workspacePromptSendTooltip.isEmpty)
        #expect(!AppSymbols.promptVoiceInput.isEmpty)
        #expect(!AppSymbols.promptSend.isEmpty)
        #expect(dimensions.workspacePromptMinHeight == 100)
        #expect(dimensions.workspacePromptMaxHeight == 180)
        #expect(dimensions.workspacePromptMinInputHeight == 52)
        #expect(dimensions.workspacePromptSendButtonSize > 0)
    }
}
