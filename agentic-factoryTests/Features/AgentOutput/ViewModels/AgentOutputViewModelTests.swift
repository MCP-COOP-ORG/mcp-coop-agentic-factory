//
//  AgentOutputViewModelTests.swift
//  agentic-factoryTests
//  Features/AgentOutput/ViewModels
//  Модульные тесты AgentOutputViewModel, ConversationMessage и ScrollEdgeFadeState: поток сообщений, потоковая генерация чанков, очистка и расчёт градиентной маски скролла (SRP / SOLID / DRY)
//

import CoreGraphics
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("Тестирование AgentOutputViewModel и ScrollEdgeFadeState (Features.AgentOutput & Core.Components)")
@MainActor
struct AgentOutputViewModelTests {

    @Test("Область вывода агента по умолчанию пуста и маска скролла скрыта")
    func initialEmptyStateAndHiddenScrollFade() {
        let viewModel = AgentOutputViewModel()

        #expect(viewModel.isEmpty)
        #expect(viewModel.messages.isEmpty)
        #expect(viewModel.lastMessageID == nil)
        #expect(viewModel.scrollFadeState == .hidden)
    }

    @Test("Добавление промпта пользователя и ответа агента игнорирует пустые строки и сохраняет хронологический порядок")
    func appendUserAndAgentMessagesChronologically() {
        let viewModel = AgentOutputViewModel()

        #expect(viewModel.appendUserPrompt("   \n\t  ") == nil)
        #expect(viewModel.appendAgentMessage("   ") == nil)
        #expect(viewModel.isEmpty)

        let userMsg = viewModel.appendUserPrompt("  Analyze workspace vertical split  ")
        #expect(userMsg?.role == .user)
        #expect(userMsg?.text == "Analyze workspace vertical split")
        #expect(!viewModel.isEmpty)
        #expect(viewModel.lastMessageID == userMsg?.id)

        let agentMsg = viewModel.appendAgentMessage("Workspace split is 30% top and 70% bottom.")
        #expect(agentMsg?.role == .agent)
        #expect(agentMsg?.text == "Workspace split is 30% top and 70% bottom.")
        #expect(viewModel.messages.count == 2)
        #expect(viewModel.lastMessageID == agentMsg?.id)
    }

    @Test("Потоковая генерация (appendStreamingChunk и finishStreaming) накапливает чанки в одном сообщении агента")
    func streamingChunksAccumulateAndFinish() {
        let viewModel = AgentOutputViewModel()

        viewModel.appendUserPrompt("Explain scroll edge fade")
        viewModel.appendStreamingChunk("Top and bottom ")
        viewModel.appendStreamingChunk("edges dissolve ")
        viewModel.appendStreamingChunk("smoothly.")

        #expect(viewModel.messages.count == 2)
        #expect(viewModel.messages[1].role == .agent)
        #expect(viewModel.messages[1].text == "Top and bottom edges dissolve smoothly.")
        #expect(viewModel.messages[1].isStreaming)

        viewModel.finishStreaming()
        #expect(!viewModel.messages[1].isStreaming)

        // Следующий чанк после завершения стриминга открывает новое сообщение агента
        viewModel.appendStreamingChunk("Next response.")
        #expect(viewModel.messages.count == 3)
        #expect(viewModel.messages[2].text == "Next response.")
        #expect(viewModel.messages[2].isStreaming)
    }

    @Test("Расчёт ScrollEdgeFadeState корректно включает верхнюю и нижнюю градиентные маски в зависимости от позиции скролла")
    func scrollEdgeFadeStateCalculation() {
        let threshold = ThemeDimensions.standard.layoutSubpixelThreshold

        // Контент помещается целиком в окно просмотра — обе маски выключены
        let fitsState = ScrollEdgeFadeState.calculate(
            contentOffsetY: 0,
            contentHeight: 200,
            viewportHeight: 300,
            threshold: threshold
        )
        #expect(fitsState == .hidden)

        // Контент превышает окно просмотра, скролл в самом верху — включена только нижняя маска
        let atTopState = ScrollEdgeFadeState.calculate(
            contentOffsetY: 0,
            contentHeight: 600,
            viewportHeight: 300,
            threshold: threshold
        )
        #expect(!atTopState.showTopFade)
        #expect(atTopState.showBottomFade)

        // Скролл в середине — включены и верхняя, и нижняя маски
        let middleState = ScrollEdgeFadeState.calculate(
            contentOffsetY: 120,
            contentHeight: 600,
            viewportHeight: 300,
            threshold: threshold
        )
        #expect(middleState.showTopFade)
        #expect(middleState.showBottomFade)

        // Скролл в самом низу — включена только верхняя маска
        let atBottomState = ScrollEdgeFadeState.calculate(
            contentOffsetY: 300,
            contentHeight: 600,
            viewportHeight: 300,
            threshold: threshold
        )
        #expect(atBottomState.showTopFade)
        #expect(!atBottomState.showBottomFade)
    }

    @Test("Очистка истории сообщений сбрасывает список и состояние маски скролла")
    func clearMessagesResetsStreamAndScrollFade() {
        let viewModel = AgentOutputViewModel()
        viewModel.appendUserPrompt("First prompt")
        viewModel.updateScrollFadeState(
            ScrollEdgeFadeState.calculate(contentOffsetY: 50, contentHeight: 500, viewportHeight: 200)
        )
        #expect(!viewModel.isEmpty)
        #expect(viewModel.scrollFadeState.showTopFade)

        viewModel.clearMessages()
        #expect(viewModel.isEmpty)
        #expect(viewModel.scrollFadeState == .hidden)
    }

    @Test("Дизайн-токены отступов (30pt) и локализованный плейсхолдер области вывода валидны на EN и RU")
    func outputStreamTokensAndLocalizedPlaceholderAreValid() {
        let dimensions = ThemeDimensions.standard
        #expect(dimensions.workspaceOutputVerticalSpacing == 30)
        #expect(dimensions.workspaceOutputScrollFadeHeight > 0)
        #expect(dimensions.workspacePromptScrollFadeHeight > 0)

        let languageManager = LanguageManager.shared
        let previousLanguage = languageManager.currentLanguage
        defer { languageManager.currentLanguage = previousLanguage }

        languageManager.currentLanguage = .english
        #expect(!AppStrings.workspaceOutputEmptyPlaceholder.isEmpty)

        languageManager.currentLanguage = .russian
        #expect(!AppStrings.workspaceOutputEmptyPlaceholder.isEmpty)
    }
}
