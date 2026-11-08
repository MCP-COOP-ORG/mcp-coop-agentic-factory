//
//  AgentOutputViewModelTests.swift
//  agentic-factoryTests
//  Features/AgentOutput/ViewModels
//  Модульные тесты AgentOutputViewModel, ConversationMessage, WorkspaceAgentSession и синтаксического парсера контента (AC-1..AC-9 / SDD / Swift Testing / Zero Magic)
//

import CoreGraphics
import Foundation
import SwiftUI
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("Тестирование AgentOutputViewModel, интерактивного таймлайна диалога и отката чекпоинтов (Features.AgentOutput)")
@MainActor
struct AgentOutputViewModelTests {

    // MARK: - Централизованные тестовые константы (Zero Magic Numbers & Strings)

    private enum TestTokens {
        static let shortPrompt = "Short user prompt"
        static let longPromptCharacterCount = 250
        static let longPromptFillCharacter = "A"
        static let multilinePrompt = "Line 1\nLine 2\nLine 3\nLine 4\nLine 5"
        static let leadingWhitespaceMultiline = "\n\n  First non-empty line preview\nSecond line\nThird line"
        static let expectedFirstLinePreview = "First non-empty line preview"
        static let firstPrompt = "First user prompt"
        static let secondPrompt = "Second user prompt"
        static let initialAgentResponse = "Initial agent response"
        static let refactorPrompt = "Refactor network service"
        static let attachmentFileName = "Network.swift"
        static let stepTitleHook = "Hook SessionStart"
        static let stepTitleEdit = "Edit file"
        static let editFilePath = "Sources/Network.swift"
        static let stepDurationMs = 450
        static let addedDiffCount = 8
        static let deletedDiffCount = 3
        static let totalAddedDiffCount = 5
        static let totalDeletedDiffCount = 1
        static let customToolName = "unknown_mcp_tool"
        static let swiftLanguage = "swift"
        static let bashLanguage = "bash"
        static let sampleCodeSnippet = "let answer = 42"
        static let streamingCodeSnippet = "swift test"
        static let legacyToolFilePath = "agentic-factory/App.swift"
        static let legacyToolRawInput = "Started analysis.\n▸ [TOOL] read_file(agentic-factory/App.swift)\nCompleted analysis."
        static let diffOldLines = "alpha\nbeta"
        static let diffNewLines = "alpha\ngamma\ndelta"
        static let singleLineText = "alpha\nbeta\ngamma"
        static let viewportHeight: CGFloat = 400
        static let scrolledAboveOffsetY: CGFloat = -120
        static let upperHalfOffsetY: CGFloat = 140
        static let lowerHalfOffsetY: CGFloat = 320
    }

    // MARK: - Базовые тесты потока сообщений и скролла (Preserved 100%)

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

    // MARK: - AC-1 & AC-9: Длинные промпты (50% ↔ 80%), якоря навигации и синхронизация eventID

    @Test("AC-1: Определение длинного промпта пользователя (> 220 символов или >= 4 перевода строк) и превью первой строки")
    func isLongUserPromptAndFirstLinePreviewCalculation() {
        let shortMessage = ConversationMessage(
            role: .user,
            text: TestTokens.shortPrompt
        )
        #expect(!shortMessage.isLongUserPrompt)

        let longTextMessage = ConversationMessage(
            role: .user,
            text: String(repeating: TestTokens.longPromptFillCharacter, count: TestTokens.longPromptCharacterCount)
        )
        #expect(longTextMessage.isLongUserPrompt)

        let multilineMessage = ConversationMessage(
            role: .user,
            text: TestTokens.multilinePrompt
        )
        #expect(multilineMessage.isLongUserPrompt)

        let longAgentMessage = ConversationMessage(
            role: .agent,
            text: String(repeating: TestTokens.longPromptFillCharacter, count: TestTokens.longPromptCharacterCount)
        )
        #expect(!longAgentMessage.isLongUserPrompt)

        let previewMessage = ConversationMessage(
            role: .user,
            text: TestTokens.leadingWhitespaceMultiline
        )
        #expect(previewMessage.firstLinePreview == TestTokens.expectedFirstLinePreview)
    }

    @Test("AC-1 & AC-9: Переключение раскрытия бабблов, якоря userPromptAnchors и activeVisibleUserMessageID")
    func toggleUserMessageExpansionAndPromptAnchorsTracking() {
        let viewModel = AgentOutputViewModel()

        let firstUser = viewModel.appendUserPrompt(TestTokens.firstPrompt)
        #expect(firstUser != nil)
        #expect(viewModel.activeVisibleUserMessageID == firstUser?.id)

        let agentMsg = viewModel.appendAgentMessage(TestTokens.initialAgentResponse)
        #expect(agentMsg != nil)

        let secondUser = viewModel.appendUserPrompt(TestTokens.secondPrompt)
        #expect(secondUser != nil)
        #expect(viewModel.activeVisibleUserMessageID == secondUser?.id)

        let anchors = viewModel.userPromptAnchors
        #expect(anchors.count == 2)
        #expect(anchors.map(\.text) == [TestTokens.firstPrompt, TestTokens.secondPrompt])

        let userMsgID = firstUser!.id
        #expect(!viewModel.isUserMessageExpanded(userMsgID))

        viewModel.toggleUserMessageExpansion(userMsgID)
        #expect(viewModel.isUserMessageExpanded(userMsgID))

        viewModel.toggleUserMessageExpansion(userMsgID)
        #expect(!viewModel.isUserMessageExpanded(userMsgID))
    }

    @Test("AC-1 & AC-3: Синхронизация временного message.id с персистентным eventID из JSONL")
    func synchronizeLastUserMessageIDUpdatesStateCleanly() {
        let viewModel = AgentOutputViewModel()
        let initialUserMsg = viewModel.appendUserPrompt(TestTokens.firstPrompt)!
        let originalID = initialUserMsg.id

        viewModel.toggleUserMessageExpansion(originalID)
        viewModel.copyUserMessage(initialUserMsg)
        #expect(viewModel.isUserMessageExpanded(originalID))
        #expect(viewModel.copiedMessageID == originalID)
        #expect(viewModel.activeVisibleUserMessageID == originalID)

        let persistentEventID = UUID()
        viewModel.synchronizeLastUserMessageID(persistentEventID)

        #expect(viewModel.messages.last?.id == persistentEventID)
        #expect(viewModel.activeVisibleUserMessageID == persistentEventID)
        #expect(viewModel.copiedMessageID == persistentEventID)
        #expect(viewModel.isUserMessageExpanded(persistentEventID))
        #expect(!viewModel.isUserMessageExpanded(originalID))
    }

    // MARK: - AC-3: Подтверждение отката Confirm Undo и интеграция с WorkspaceAgentSession

    @Test("AC-3: Запрос отката автоматически детектирует наличие файловых изменений в последующем ходе агента")
    func requestUndoDetectsFileChangesAcrossTurn() {
        let viewModel = AgentOutputViewModel()
        let promptMessage = viewModel.appendUserPrompt(TestTokens.firstPrompt)!

        // Ход агента без изменения файлов
        let thinkingStep = ConversationAgentStepItem(
            kind: .thinking,
            title: "Thought",
            status: .succeeded
        )
        viewModel.upsertExecutionStep(thinkingStep)

        viewModel.requestUndo(for: promptMessage)
        #expect(viewModel.activeUndoConfirmation != nil)
        #expect(!viewModel.activeUndoConfirmation!.hasFileChangesFromTurnOnward)
        #expect(!viewModel.activeUndoConfirmation!.revertFileChanges)

        viewModel.cancelUndoConfirmation()
        #expect(viewModel.activeUndoConfirmation == nil)

        // Добавляем шаг с изменением файла (diffStat)
        let mutateFileStep = ConversationAgentStepItem(
            kind: .tool(.writeFile),
            title: "Write",
            filePath: TestTokens.editFilePath,
            diffStat: AgentDiffLineStat(addedLines: TestTokens.totalAddedDiffCount, deletedLines: TestTokens.totalDeletedDiffCount),
            status: .succeeded
        )
        viewModel.upsertExecutionStep(mutateFileStep)

        viewModel.requestUndo(for: promptMessage)
        #expect(viewModel.activeUndoConfirmation != nil)
        #expect(viewModel.activeUndoConfirmation!.hasFileChangesFromTurnOnward)
        #expect(viewModel.activeUndoConfirmation!.revertFileChanges)
    }

    @Test("AC-3: Управление состоянием отката (setUndoRevertFileChanges, cancel и confirmUndo)")
    func undoConfirmationStateFlowAndMessageTruncation() {
        let viewModel = AgentOutputViewModel()
        let promptMessage = viewModel.appendUserPrompt(TestTokens.firstPrompt)!
        viewModel.appendAgentMessage(TestTokens.initialAgentResponse)
        #expect(viewModel.messages.count == 2)

        viewModel.requestUndo(for: promptMessage)
        #expect(viewModel.activeUndoConfirmation != nil)

        viewModel.setUndoRevertFileChanges(false)
        #expect(viewModel.activeUndoConfirmation?.revertFileChanges == false)

        var confirmedStateReceived: ConversationUndoConfirmationState?
        viewModel.onUndoConfirmed = { state in
            confirmedStateReceived = state
        }

        let returnedState = viewModel.confirmUndo()
        #expect(returnedState != nil)
        #expect(confirmedStateReceived?.messageID == promptMessage.id)
        #expect(viewModel.activeUndoConfirmation == nil)
        #expect(viewModel.messages.isEmpty)
        #expect(viewModel.activeVisibleUserMessageID == nil)
    }

    @Test("AC-3: Интеграционный откат в WorkspaceAgentSession восстанавливает текст и вложения в PromptComposerViewModel")
    func workspaceAgentSessionUndoIntegrationRestoresDraftAndAttachments() {
        let session = WorkspaceAgentSession(actorTag: .mainAgent)
        let attachment = AgentArtifactItem(
            fileName: TestTokens.attachmentFileName,
            kind: .attachment,
            actorTag: .mainAgent
        )

        session.promptComposerViewModel.promptText = TestTokens.refactorPrompt
        session.promptComposerViewModel.appendPendingAttachments([attachment])

        var submittedPrompt: String?
        var submittedAttachments: [AgentArtifactItem] = []
        session.onPromptSubmitted = { _, prompt, attachments in
            submittedPrompt = prompt
            submittedAttachments = attachments
        }

        session.promptComposerViewModel.submitPrompt()

        #expect(submittedPrompt == TestTokens.refactorPrompt)
        #expect(submittedAttachments.count == 1)
        #expect(session.promptComposerViewModel.promptText.isEmpty)
        #expect(session.promptComposerViewModel.pendingAttachments.isEmpty)
        #expect(session.outputViewModel.messages.count == 1)

        let userMsg = session.outputViewModel.messages.first!
        #expect(userMsg.role == .user)
        #expect(userMsg.attachments.count == 1)

        session.outputViewModel.appendAgentMessage(TestTokens.initialAgentResponse)
        #expect(session.outputViewModel.messages.count == 2)

        var undoRequestedActor: AgentActorTag?
        var undoRequestedState: ConversationUndoConfirmationState?
        session.onUndoTurnRequested = { actor, state in
            undoRequestedActor = actor
            undoRequestedState = state
        }

        session.outputViewModel.requestUndo(for: userMsg)
        let confirmed = session.outputViewModel.confirmUndo()

        #expect(confirmed != nil)
        #expect(undoRequestedActor == .mainAgent)
        #expect(undoRequestedState?.promptText == TestTokens.refactorPrompt)
        #expect(session.promptComposerViewModel.promptText == TestTokens.refactorPrompt)
        #expect(session.promptComposerViewModel.pendingAttachments.map(\.fileName) == [TestTokens.attachmentFileName])
        #expect(session.outputViewModel.messages.isEmpty)
    }

    // MARK: - AC-4, AC-5, AC-6, AC-7: Телеметрия шагов, AgentProcessVisualMap и ConversationContentParser

    @Test("AC-4 & AC-6: Телеметрия хуков и кодинг-инструментов, расчёт длительности и переключение аккордеонов")
    func stepsTelemetryDurationCalculationAndAccordionToggles() {
        let viewModel = AgentOutputViewModel()

        let hookStep = ConversationAgentStepItem(
            kind: .externalHook(.sessionStart),
            title: TestTokens.stepTitleHook,
            status: .succeeded
        )
        viewModel.appendExternalHookStep(hookStep)

        #expect(viewModel.messages.count == 1)
        #expect(viewModel.messages[0].role == .agent)
        #expect(viewModel.messages[0].externalHookSteps.count == 1)

        let stepID = UUID()
        let runningToolStep = ConversationAgentStepItem(
            id: stepID,
            kind: .tool(.editFile),
            title: TestTokens.stepTitleEdit,
            filePath: TestTokens.editFilePath,
            status: .running
        )
        viewModel.upsertExecutionStep(runningToolStep)

        #expect(viewModel.messages[0].executionSteps.count == 1)
        #expect(viewModel.messages[0].executionSteps[0].status == .running)

        let succeededToolStep = ConversationAgentStepItem(
            id: stepID,
            kind: .tool(.editFile),
            title: TestTokens.stepTitleEdit,
            filePath: TestTokens.editFilePath,
            diffStat: AgentDiffLineStat(addedLines: TestTokens.addedDiffCount, deletedLines: TestTokens.deletedDiffCount),
            durationMilliseconds: TestTokens.stepDurationMs,
            status: .succeeded
        )
        viewModel.upsertExecutionStep(succeededToolStep)

        #expect(viewModel.messages[0].executionSteps.count == 1)
        #expect(viewModel.messages[0].executionSteps[0].status == .succeeded)
        #expect(viewModel.messages[0].hasFileChangesInTurn)

        viewModel.finishStreaming()
        #expect(!viewModel.messages[0].isStreaming)
        #expect(viewModel.messages[0].totalWorkedDurationMilliseconds == TestTokens.stepDurationMs)

        let agentMessageID = viewModel.messages[0].id
        #expect(!viewModel.isWorkedGroupCollapsed(for: agentMessageID))

        viewModel.toggleWorkedGroup(for: agentMessageID)
        #expect(viewModel.isWorkedGroupCollapsed(for: agentMessageID))

        viewModel.toggleWorkedGroup(for: agentMessageID)
        #expect(!viewModel.isWorkedGroupCollapsed(for: agentMessageID))

        #expect(!viewModel.isStepExpanded(stepID))
        viewModel.toggleStepExpansion(stepID)
        #expect(viewModel.isStepExpanded(stepID))

        viewModel.toggleStepExpansion(stepID)
        #expect(!viewModel.isStepExpanded(stepID))
    }

    @Test("AC-5: AgentProcessVisualMap возвращает валидные иконки и заголовки для всех типов процессов и дефолтного фоллбэка")
    func agentProcessVisualMapDescriptorsCoverAllProcessKinds() {
        let palette = WarmGraphiteTheme()

        let thinkingDescriptor = AgentProcessVisualMap.descriptor(for: .thinking)
        #expect(thinkingDescriptor.leadingSymbol == AppSymbols.processThinking)
        #expect(thinkingDescriptor.activitySymbol == AppSymbols.processThinkingActivity)

        let readFileDescriptor = AgentProcessVisualMap.descriptor(for: .tool(.readFile))
        #expect(readFileDescriptor.leadingSymbol == AppSymbols.processReadingFile)
        #expect(readFileDescriptor.activitySymbol == AppSymbols.processAnalyzing)

        let searchDescriptor = AgentProcessVisualMap.descriptor(for: .tool(.searchCodebase))
        #expect(searchDescriptor.leadingSymbol == AppSymbols.processAnalyzing)
        #expect(searchDescriptor.activitySymbol == AppSymbols.processAnalyzing)

        let writeFileDescriptor = AgentProcessVisualMap.descriptor(for: .tool(.writeFile))
        #expect(writeFileDescriptor.leadingSymbol == AppSymbols.processWritingFile)
        #expect(writeFileDescriptor.activitySymbol == AppSymbols.processMutatingActivity)

        let editFileDescriptor = AgentProcessVisualMap.descriptor(for: .tool(.editFile))
        #expect(editFileDescriptor.leadingSymbol == AppSymbols.processEditingFile)
        #expect(editFileDescriptor.activitySymbol == AppSymbols.processMutatingActivity)

        let runCommandDescriptor = AgentProcessVisualMap.descriptor(for: .tool(.runCommand))
        #expect(runCommandDescriptor.leadingSymbol == AppSymbols.processRunningCommand)
        #expect(runCommandDescriptor.activitySymbol == AppSymbols.processCommandActivity)

        let hookDescriptor = AgentProcessVisualMap.descriptor(for: .externalHook(.sessionStart))
        #expect(hookDescriptor.leadingSymbol == AppSymbols.processExternalHook)
        #expect(hookDescriptor.activitySymbol == AppSymbols.processHookActivity)

        let subagentDescriptor = AgentProcessVisualMap.descriptor(for: .subagentSpawn)
        #expect(subagentDescriptor.leadingSymbol == AppSymbols.processSubagent)
        #expect(subagentDescriptor.activitySymbol == AppSymbols.processSubagentActivity)

        let fallbackDescriptor = AgentProcessVisualMap.descriptor(for: .custom(TestTokens.customToolName))
        #expect(fallbackDescriptor.leadingSymbol == AgentProcessVisualMap.defaultFallback.leadingSymbol)
        #expect(fallbackDescriptor.activitySymbol == AgentProcessVisualMap.defaultFallback.activitySymbol)
        _ = fallbackDescriptor.resolveAccentColor(palette)

        let defaultTitle = AgentProcessVisualMap.localizedDefaultTitle(for: .tool(.readFile))
        #expect(!defaultTitle.isEmpty)

        // Проверка новых Clean Code хелперов (localizedTitle, displayName, isFileMutation/isFileOperation, AppAccessibilityIDs)
        #expect(AgentToolKind.writeFile.isFileMutation)
        #expect(AgentToolKind.editFile.isFileMutation)
        #expect(!AgentToolKind.readFile.isFileMutation)
        #expect(AgentToolKind.readFile.isFileOperation)
        #expect(!AgentToolKind.runCommand.isFileOperation)
        #expect(AgentHookEventKind.sessionStart.displayName == AgentHookTokens.sessionStartDisplayName)

        let hookStep = ConversationAgentStepItem(kind: .externalHook(.userPromptSubmit), title: "", status: .succeeded)
        #expect(AgentProcessVisualMap.localizedTitle(for: hookStep).contains(AgentHookTokens.userPromptSubmitDisplayName))

        let sampleID = UUID().uuidString
        #expect(AppAccessibilityIDs.workspaceOutputUserBubble(id: sampleID) == AppAccessibilityIDs.workspaceOutputUserBubblePrefix + sampleID)
        #expect(AppAccessibilityIDs.workspaceOutputStepRow(id: sampleID) == AppAccessibilityIDs.workspaceOutputStepRowPrefix + sampleID)
        #expect(AppAccessibilityIDs.workspaceOutputAnchorDot(id: sampleID) == AppAccessibilityIDs.workspaceOutputAnchorDotPrefix + sampleID)
    }

    @Test("AC-6 & AC-7: ConversationContentParser корректно парсит markdown блоки, инлайн-шаги и вычисляет диффы строк")
    func conversationContentParserMarkdownBlocksAndDiffCalculations() {
        let rawClosedMarkdown = """
        Here is the implementation:
        ```\(TestTokens.swiftLanguage)
        \(TestTokens.sampleCodeSnippet)
        ```
        Everything is verified.
        """
        let closedBlocks = ConversationContentParser.parseMarkdownBlocks(from: rawClosedMarkdown)
        #expect(closedBlocks.count == 3)
        if case let .codeBlock(id, lang, code) = closedBlocks[1] {
            #expect(id == 1)
            #expect(lang == TestTokens.swiftLanguage)
            #expect(code == TestTokens.sampleCodeSnippet)
        } else {
            Issue.record("Ожидался блок кода под индексом 1")
        }

        let rawStreamingMarkdown = "```\(TestTokens.bashLanguage)\n\(TestTokens.streamingCodeSnippet)"
        let streamingBlocks = ConversationContentParser.parseMarkdownBlocks(from: rawStreamingMarkdown)
        #expect(streamingBlocks.count == 1)
        if case let .codeBlock(_, lang, code) = streamingBlocks[0] {
            #expect(lang == TestTokens.bashLanguage)
            #expect(code == TestTokens.streamingCodeSnippet)
        } else {
            Issue.record("Ожидался незакрытый потоковый блок кода")
        }

        let (cleanedText, extractedSteps) = ConversationContentParser.extractLegacyInlineToolSteps(
            from: TestTokens.legacyToolRawInput
        )
        #expect(cleanedText.contains("Started analysis."))
        #expect(cleanedText.contains("Completed analysis."))
        #expect(!cleanedText.contains("▸ [TOOL]"))
        #expect(extractedSteps.count == 1)
        #expect(extractedSteps[0].kind == .tool(.readFile))
        #expect(extractedSteps[0].filePath == TestTokens.legacyToolFilePath)

        let newFileDiff = ConversationContentParser.computeLineDiffStat(
            oldText: nil,
            newText: TestTokens.singleLineText
        )
        #expect(newFileDiff.addedLines == 3)
        #expect(newFileDiff.deletedLines == 0)

        let identicalDiff = ConversationContentParser.computeLineDiffStat(
            oldText: TestTokens.singleLineText,
            newText: TestTokens.singleLineText
        )
        #expect(identicalDiff.addedLines == 0)
        #expect(identicalDiff.deletedLines == 0)

        let modifiedDiff = ConversationContentParser.computeLineDiffStat(
            oldText: TestTokens.diffOldLines,
            newText: TestTokens.diffNewLines
        )
        #expect(modifiedDiff.addedLines == 2)
        #expect(modifiedDiff.deletedLines == 1)
    }

    @Test("AC-9: Динамическое обновление активного якоря промпта при вертикальном скролле вверх и вниз")
    func dynamicAnchorRailUpdatesActivePromptOnScroll() {
        let viewModel = AgentOutputViewModel()
        let firstMsg = viewModel.appendUserPrompt(TestTokens.firstPrompt)!
        viewModel.appendAgentMessage(TestTokens.initialAgentResponse)
        let secondMsg = viewModel.appendUserPrompt(TestTokens.secondPrompt)!

        // Вверху ленты: первый промпт в верхней половине, второй ниже середины -> активен первый промпт
        viewModel.updateUserPromptScrollOffset(
            TestTokens.upperHalfOffsetY,
            for: firstMsg.id,
            viewportHeight: TestTokens.viewportHeight
        )
        viewModel.updateUserPromptScrollOffset(
            TestTokens.lowerHalfOffsetY,
            for: secondMsg.id,
            viewportHeight: TestTokens.viewportHeight
        )
        #expect(viewModel.activeVisibleUserMessageID == firstMsg.id)

        // Скроллим вниз: первый промпт ушёл вверх за экран, второй поднялся в верхнюю половину -> активен второй промпт
        viewModel.updateUserPromptScrollOffset(
            TestTokens.scrolledAboveOffsetY,
            for: firstMsg.id,
            viewportHeight: TestTokens.viewportHeight
        )
        viewModel.updateUserPromptScrollOffset(
            TestTokens.upperHalfOffsetY,
            for: secondMsg.id,
            viewportHeight: TestTokens.viewportHeight
        )
        #expect(viewModel.activeVisibleUserMessageID == secondMsg.id)
    }

    @Test("AC-4 & AC-8: Ошибка во время стриминга (finishStreamingWithError) сохраняет все выполненные шаги инструментов и узлов графа, не затирая диалог")
    func finishStreamingWithErrorPreservesExecutionStepsAndDialog() {
        let viewModel = AgentOutputViewModel()
        _ = viewModel.appendUserPrompt(TestTokens.firstPrompt)

        let queryStep = ConversationAgentStepItem(
            kind: .tool(.queryContext),
            title: AgentToolKind.queryContext.rawValue,
            durationMilliseconds: TestTokens.stepDurationMs,
            status: .succeeded
        )
        let decStep = ConversationAgentStepItem.cognitiveNodeStep(
            id: UUID(),
            module: .decision,
            targetLabel: TestTokens.shortPrompt,
            durationMilliseconds: TestTokens.stepDurationMs,
            status: .succeeded,
            detailContent: TestTokens.initialAgentResponse
        )
        let runningExcStep = ConversationAgentStepItem.cognitiveNodeStep(
            id: UUID(),
            module: .execution,
            targetLabel: TestTokens.editFilePath,
            status: .running,
            detailContent: TestTokens.refactorPrompt
        )

        viewModel.upsertExecutionStep(queryStep)
        viewModel.upsertExecutionStep(decStep)
        viewModel.upsertExecutionStep(runningExcStep)
        viewModel.appendStreamingChunk(TestTokens.initialAgentResponse)

        // Даже при вызове discardActiveStreamingMessageIfNeeded шаги не должны удаляться
        viewModel.discardActiveStreamingMessageIfNeeded()
        #expect(viewModel.messages.count == 2)
        #expect(viewModel.messages[1].executionSteps.count == 3)

        // При завершении с ошибкой (например 429) все 3 шага сохраняются, а незавершённый шаг переводится в .failed
        viewModel.appendStreamingChunk(TestTokens.initialAgentResponse)
        viewModel.finishStreamingWithError(TestTokens.secondPrompt)

        #expect(viewModel.messages.count == 2)
        #expect(!viewModel.messages[1].isStreaming)
        #expect(viewModel.messages[1].executionSteps.count == 3)
        #expect(viewModel.messages[1].executionSteps[0].status == .succeeded)
        #expect(viewModel.messages[1].executionSteps[1].status == .succeeded)
        #expect(viewModel.messages[1].executionSteps[2].status == .failed)
        #expect(viewModel.messages[1].text.contains(TestTokens.initialAgentResponse))
        #expect(viewModel.messages[1].text.contains(TestTokens.secondPrompt))
    }
}
