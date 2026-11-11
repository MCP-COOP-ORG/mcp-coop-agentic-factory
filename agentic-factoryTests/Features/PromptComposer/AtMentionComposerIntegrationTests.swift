//
//  AtMentionComposerIntegrationTests.swift
//  agentic-factoryTests
//  Features/PromptComposer
//  Модульные тесты интеграции @-меншенов (At-Mentions), гибридной навигации палитры,
//  двусторонней синхронизации inline @token ↔ чипы, отката Undo и передачи меншенов в сессию (AC-1..AC-3, AC-8 / Swift Testing / @MainActor)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("Тестирование подсистемы @-меншенов композера и рабочей области (Features.PromptComposer)", .serialized)
@MainActor
struct AtMentionComposerIntegrationTests {
    private static let sampleKernelFileName = "AgentKernel.swift"
    private static let sampleKernelRelativePath = "agentic-factory/Core/Runtime/Kernel/AgentKernel.swift"
    private static let sampleSandboxRelativePath = "agentic-factory/Core/Sandbox"
    private static let sampleSymbolName = "PathCanonicalizer"
    private static let sampleSymbolLine = 13
    private static let sampleContextNodeID = "con-runtime-sandbox"

    private static func makeSampleSnapshot() -> AtMentionCatalogSnapshot {
        let fileCandidate = AtMentionCandidateDescriptor(
            id: "file:\(sampleKernelRelativePath)",
            category: .filesAndFolders,
            badge: .file,
            insertionToken: sampleKernelRelativePath,
            title: sampleKernelFileName,
            subtitle: sampleKernelRelativePath,
            target: .workspaceFile(relativePath: sampleKernelRelativePath),
            isPrioritySessionItem: true
        )

        let dirCandidate = AtMentionCandidateDescriptor(
            id: "dir:\(sampleSandboxRelativePath)",
            category: .filesAndFolders,
            badge: .directory,
            insertionToken: sampleSandboxRelativePath,
            title: "Sandbox",
            subtitle: sampleSandboxRelativePath,
            target: .workspaceDirectory(relativePath: sampleSandboxRelativePath),
            isPrioritySessionItem: false
        )

        let symCandidate = AtMentionCandidateDescriptor(
            id: "sym:\(sampleKernelRelativePath)#L\(sampleSymbolLine):\(sampleSymbolName)",
            category: .astSymbols,
            badge: .symbol,
            insertionToken: "\(sampleSymbolName)#L\(sampleSymbolLine)",
            title: sampleSymbolName,
            subtitle: "\(sampleKernelRelativePath)#L\(sampleSymbolLine)",
            target: .astSymbol(
                relativeFilePath: sampleKernelRelativePath,
                symbolName: sampleSymbolName,
                kindRawValue: "struct",
                line: sampleSymbolLine
            ),
            isPrioritySessionItem: false
        )

        let ctxCandidate = AtMentionCandidateDescriptor(
            id: "ctx:\(sampleContextNodeID)",
            category: .contextGraph,
            badge: .contextNode,
            insertionToken: sampleContextNodeID,
            title: sampleContextNodeID,
            subtitle: ".context/entities/contracts/\(sampleContextNodeID).md",
            target: .contextNode(
                nodeID: sampleContextNodeID,
                relativeFilePath: ".context/entities/contracts/\(sampleContextNodeID).md"
            ),
            isPrioritySessionItem: false
        )

        let subagentCandidate = AtMentionCandidateDescriptor(
            id: "agent:explorer",
            category: .subagents,
            badge: .subagent,
            insertionToken: "explorer",
            title: "Explorer",
            subtitle: "Codebase Research Subagent",
            target: .subagent(
                actorTag: .subAgent(index: 1),
                roleSlug: "explorer",
                displayName: "Explorer",
                allowsFilesystemWrite: false
            ),
            isPrioritySessionItem: false
        )

        let all = [fileCandidate, dirCandidate, symCandidate, ctxCandidate, subagentCandidate]
        return AtMentionCatalogSnapshot(
            categories: [.filesAndFolders, .astSymbols, .contextGraph, .subagents],
            priorityCandidates: [fileCandidate],
            allCandidates: all
        )
    }

    // MARK: - AC-2: Гибридная навигация по палитре @-меншенов

    @Test("AC-2: Пустой запрос @ в корне отображает категории с счётчиками и приоритетные элементы сессии")
    func emptyQueryAtRootDisplaysCategoriesAndPriorityItems() {
        let viewModel = PromptComposerViewModel()
        viewModel.atMentionCatalogSnapshot = Self.makeSampleSnapshot()

        viewModel.promptText = "@"
        viewModel.updateCaretUTF16Offset(1)

        #expect(viewModel.isAtMentionPalettePresented)
        #expect(!viewModel.isSlashPalettePresented)
        #expect(viewModel.isAnyAutocompletePalettePresented)

        let items = viewModel.atMentionPaletteItems
        #expect(!items.isEmpty)

        // Первые элементы — категории
        let categories = items.compactMap { item -> AtMentionCategoryKind? in
            if case let .category(cat, _) = item { return cat }
            return nil
        }
        #expect(categories.contains(.filesAndFolders))
        #expect(categories.contains(.astSymbols))
        #expect(categories.contains(.contextGraph))
        #expect(categories.contains(.subagents))

        // Следующие элементы — приоритетные
        let candidates = items.compactMap { item -> AtMentionCandidateDescriptor? in
            if case let .candidate(cand) = item { return cand }
            return nil
        }
        #expect(candidates.count == 1)
        #expect(candidates.first?.title == Self.sampleKernelFileName)
    }

    @Test("AC-2: Выбор категории переключает палитру в режим кандидатов, Esc возвращает в корень без закрытия")
    func categorySelectionAndEscapeStepBackBehavior() {
        let viewModel = PromptComposerViewModel()
        viewModel.atMentionCatalogSnapshot = Self.makeSampleSnapshot()

        viewModel.promptText = "@"
        viewModel.updateCaretUTF16Offset(1)

        viewModel.selectAtMentionCategory(.filesAndFolders)
        #expect(viewModel.selectedAtMentionCategory == .filesAndFolders)
        #expect(viewModel.isAtMentionPalettePresented)

        let categoryItems = viewModel.atMentionPaletteItems
        let allCandidatesAreFiles = categoryItems.allSatisfy { item in
            if case let .candidate(cand) = item {
                return cand.category == .filesAndFolders
            }
            return false
        }
        #expect(allCandidatesAreFiles)

        // Нажатие Esc внутри категории возвращает в корень категорий без закрытия палитры
        viewModel.dismissAtMentionPalette()
        #expect(viewModel.selectedAtMentionCategory == nil)
        #expect(viewModel.isAtMentionPalettePresented)

        // Нажатие Esc в корне палитры закрывает её без потери текста
        viewModel.dismissAtMentionPalette()
        #expect(!viewModel.isAtMentionPalettePresented)
        #expect(viewModel.promptText == "@")
    }

    @Test("AC-2: Ранжированный поиск по запросу @ker фильтрует кандидатов с ранжированием")
    func rankedSearchFiltersCandidatesOnNonEmptyQuery() {
        let viewModel = PromptComposerViewModel()
        viewModel.atMentionCatalogSnapshot = Self.makeSampleSnapshot()

        viewModel.promptText = "@ker"
        viewModel.updateCaretUTF16Offset(4)

        #expect(viewModel.isAtMentionPalettePresented)
        let items = viewModel.atMentionPaletteItems
        let matches = items.compactMap { item -> AtMentionCandidateDescriptor? in
            if case let .candidate(cand) = item { return cand }
            return nil
        }
        #expect(!matches.isEmpty)
        #expect(matches.first?.title == Self.sampleKernelFileName)
    }

    // MARK: - AC-3: Двусторонняя синхронизация inline @token ↔ pendingMentions

    @Test("AC-3: Выбор кандидата вставляет @токен с пробелом, смещает каретку и добавляет чип")
    func selectingCandidateInsertsTokenWithSpaceAndAddsChip() {
        let viewModel = PromptComposerViewModel()
        let snapshot = Self.makeSampleSnapshot()
        viewModel.atMentionCatalogSnapshot = snapshot

        viewModel.promptText = "Review @ker carefully"
        viewModel.updateCaretUTF16Offset(11) // курсор сразу за "@ker"

        let candidate = snapshot.allCandidates.first { $0.title == Self.sampleKernelFileName }!
        viewModel.selectAtMentionCandidate(candidate)

        let expectedToken = "@\(Self.sampleKernelRelativePath) "
        #expect(viewModel.promptText.contains(expectedToken))
        #expect(viewModel.pendingMentions.count == 1)
        #expect(viewModel.pendingMentions.first?.insertionToken == Self.sampleKernelRelativePath)
        #expect(!viewModel.isAtMentionPalettePresented)
    }

    @Test("AC-3: Удаление чипа через removePendingMention вырезает @токен из текста и схлопывает пробел")
    func removingPendingMentionRemovesTokenFromPromptText() {
        let viewModel = PromptComposerViewModel()
        let snapshot = Self.makeSampleSnapshot()
        viewModel.atMentionCatalogSnapshot = snapshot

        viewModel.promptText = "Check @\(Self.sampleKernelRelativePath) please"
        viewModel.updateCaretUTF16Offset(viewModel.promptText.utf16.count)

        // Авто-синхронизация распознала меншен
        #expect(viewModel.pendingMentions.count == 1)

        let mentionID = viewModel.pendingMentions.first!.id
        viewModel.removePendingMention(id: mentionID)

        #expect(viewModel.pendingMentions.isEmpty)
        #expect(!viewModel.promptText.contains(Self.sampleKernelRelativePath))
        #expect(!viewModel.promptText.contains("  ")) // пробел схлопнут
    }

    @Test("AC-3: Ручное стирание токена автоматически удаляет чип из очереди")
    func manuallyErasingTokenRemovesMentionFromQueue() {
        let viewModel = PromptComposerViewModel()
        let snapshot = Self.makeSampleSnapshot()
        viewModel.atMentionCatalogSnapshot = snapshot

        viewModel.promptText = "Check @\(Self.sampleKernelRelativePath) and test"
        viewModel.updateCaretUTF16Offset(viewModel.promptText.utf16.count)
        #expect(viewModel.pendingMentions.count == 1)

        // Пользователь стёр имя файла
        viewModel.promptText = "Check and test"
        #expect(viewModel.pendingMentions.isEmpty)
    }

    // MARK: - AC-2 & AC-3: Краевые кейсы композера (Edge Cases)

    @Test("AC-2 & AC-3: Множественные @-меншены, Slash-команда /plan и вложение + сосуществуют независимо")
    func multipleMentionsWithSlashCommandAndFileAttachmentCoexistIndependently() {
        let viewModel = PromptComposerViewModel()
        let snapshot = Self.makeSampleSnapshot()
        viewModel.atMentionCatalogSnapshot = snapshot
        viewModel.availableSlashCommands = [
            SlashCommandDescriptor(
                id: "sys:plan",
                slug: "plan",
                title: "Plan",
                source: .systemHarness(.plan),
                symbolName: AppSymbols.slashCommandPlan,
                summary: "Implementation plan",
                executionStyle: .workflowDirective
            )
        ]

        let regularAttachment = AgentArtifactItem(
            fileName: "mock-spec.pdf",
            kind: .attachment,
            actorTag: .mainAgent
        )
        viewModel.appendPendingAttachments([regularAttachment])
        #expect(viewModel.pendingAttachments.count == 1)

        viewModel.promptText = "/plan с участием @explorer и @\(Self.sampleKernelRelativePath) согласно схеме"
        viewModel.updateCaretUTF16Offset(viewModel.promptText.utf16.count)

        #expect(viewModel.pendingMentions.count == 2)
        let mentionTokens = Set(viewModel.pendingMentions.map(\.insertionToken))
        #expect(mentionTokens.contains("explorer"))
        #expect(mentionTokens.contains(Self.sampleKernelRelativePath))
        #expect(viewModel.pendingAttachments.count == 1)
        #expect(viewModel.pendingAttachments.first?.fileName == "mock-spec.pdf")

        // Удаление файлового вложения не трогает меншены
        viewModel.removePendingAttachment(id: regularAttachment.id)
        #expect(viewModel.pendingAttachments.isEmpty)
        #expect(viewModel.pendingMentions.count == 2)

        // Удаление меншена не трогает остальные меншены
        let explorerMention = viewModel.pendingMentions.first { $0.insertionToken == "explorer" }!
        viewModel.removePendingMention(id: explorerMention.id)
        #expect(viewModel.pendingMentions.count == 1)
        #expect(!viewModel.promptText.contains("@explorer"))
        #expect(viewModel.promptText.contains("@\(Self.sampleKernelRelativePath)"))
    }

    @Test("AC-3: Вставка и удаление @-меншена в строке с кириллицей и emoji сохраняют целостность UTF-16 каретки")
    func insertionAndRemovalWithCyrillicAndEmojiPreservesUTF16Caret() {
        let viewModel = PromptComposerViewModel()
        let snapshot = Self.makeSampleSnapshot()
        viewModel.atMentionCatalogSnapshot = snapshot

        let basePrefix = "Проверь 🚀 "
        viewModel.promptText = "\(basePrefix)@ker в модуле"
        let atLocation = (basePrefix as NSString).length
        let queryLength = 4 // "@ker".utf16.count
        viewModel.updateCaretUTF16Offset(atLocation + queryLength)

        let candidate = snapshot.allCandidates.first { $0.title == Self.sampleKernelFileName }!
        viewModel.selectAtMentionCandidate(candidate)

        let expectedPrefix = "\(basePrefix)@\(Self.sampleKernelRelativePath) "
        #expect(viewModel.promptText.hasPrefix(expectedPrefix))
        #expect(viewModel.promptText.hasSuffix("в модуле"))

        let expectedCaret = (expectedPrefix as NSString).length
        #expect(viewModel.caretUTF16Offset == expectedCaret)

        let mentionID = viewModel.pendingMentions.first!.id
        viewModel.removePendingMention(id: mentionID)

        #expect(viewModel.pendingMentions.isEmpty)
        #expect(!viewModel.promptText.contains(Self.sampleKernelRelativePath))
        #expect(viewModel.promptText.contains("Проверь 🚀"))
        #expect(viewModel.promptText.contains("в модуле"))
        if let caret = viewModel.caretUTF16Offset {
            #expect(caret <= (viewModel.promptText as NSString).length)
        }
    }

    @Test("AC-2: Взаимное исключение палитр / и @ при перемещении каретки между токенами в одном тексте")
    func mutualExclusionOfSlashAndAtMentionPalettesOnCaretMove() {
        let viewModel = PromptComposerViewModel()
        viewModel.atMentionCatalogSnapshot = Self.makeSampleSnapshot()
        viewModel.availableSlashCommands = [
            SlashCommandDescriptor(
                id: "sys:plan",
                slug: "plan",
                title: "Plan",
                source: .systemHarness(.plan),
                symbolName: AppSymbols.slashCommandPlan,
                summary: "Implementation plan",
                executionStyle: .workflowDirective
            )
        ]

        viewModel.promptText = "/pla затем @ker для анализа"

        // Каретка на "/pla"
        viewModel.updateCaretUTF16Offset(4)
        #expect(viewModel.isSlashPalettePresented)
        #expect(!viewModel.isAtMentionPalettePresented)
        #expect(viewModel.isAnyAutocompletePalettePresented)

        // Перемещаем каретку на пробел между токенами
        viewModel.updateCaretUTF16Offset(7)
        #expect(!viewModel.isSlashPalettePresented)
        #expect(!viewModel.isAtMentionPalettePresented)
        #expect(!viewModel.isAnyAutocompletePalettePresented)

        // Перемещаем каретку на "@ker"
        let kerEndOffset = ("/pla затем @ker" as NSString).length
        viewModel.updateCaretUTF16Offset(kerEndOffset)
        #expect(!viewModel.isSlashPalettePresented)
        #expect(viewModel.isAtMentionPalettePresented)
        #expect(viewModel.isAnyAutocompletePalettePresented)
    }

    @Test("AC-2: Игнорирование email адресов user@domain.com и инлайн-кода `@explorer`")
    func ignoresEmailAddressesAndBacktickCodeBlocks() {
        let viewModel = PromptComposerViewModel()
        viewModel.atMentionCatalogSnapshot = Self.makeSampleSnapshot()

        viewModel.promptText = "Contact user@domain.com for access"
        let emailOffset = ("Contact user@dom" as NSString).length
        viewModel.updateCaretUTF16Offset(emailOffset)
        #expect(!viewModel.isAtMentionPalettePresented)
        #expect(viewModel.pendingMentions.isEmpty)

        viewModel.promptText = "Use `@explorer` in code block"
        let codeOffset = ("Use `@expl" as NSString).length
        viewModel.updateCaretUTF16Offset(codeOffset)
        #expect(!viewModel.isAtMentionPalettePresented)
        #expect(viewModel.pendingMentions.isEmpty)
    }

    // MARK: - AC-8: Интеграция с WorkspaceAgentSession, отправка промпта и откат Undo

    @Test("AC-8: Отправка промпта передаёт mentions подписчику и сохраняет их в таймлайне сообщений")
    func submittingPromptPassesMentionsToSessionAndMessageTimeline() {
        let session = WorkspaceAgentSession(actorTag: .mainAgent)
        let snapshot = Self.makeSampleSnapshot()
        session.promptComposerViewModel.atMentionCatalogSnapshot = snapshot

        let candidate = snapshot.allCandidates.first { $0.title == Self.sampleKernelFileName }!
        session.promptComposerViewModel.promptText = "Analyze "
        session.promptComposerViewModel.selectAtMentionCandidate(candidate)

        var capturedPrompt: String?
        var capturedMentions: [AtMentionAttachment] = []
        session.onPromptSubmittedWithMentions = { _, prompt, _, mentions in
            capturedPrompt = prompt
            capturedMentions = mentions
        }

        session.promptComposerViewModel.submitPrompt()

        #expect(capturedPrompt != nil)
        #expect(capturedMentions.count == 1)
        #expect(capturedMentions.first?.insertionToken == Self.sampleKernelRelativePath)
        #expect(session.promptComposerViewModel.promptText.isEmpty)
        #expect(session.promptComposerViewModel.pendingMentions.isEmpty)

        // Сообщение пользователя в outputViewModel сохранило меншены
        let userMessage = session.outputViewModel.messages.first
        #expect(userMessage?.role == .user)
        #expect(userMessage?.mentions.count == 1)
        #expect(userMessage?.mentions.first?.insertionToken == Self.sampleKernelRelativePath)
    }

    @Test("AC-8: Откат хода (Undo) восстанавливает черновик, вложения и меншены в композере")
    func undoTurnRestoresDraftAttachmentsAndMentionsInComposer() {
        let session = WorkspaceAgentSession(actorTag: .mainAgent)
        let snapshot = Self.makeSampleSnapshot()
        session.promptComposerViewModel.atMentionCatalogSnapshot = snapshot

        let candidate = snapshot.allCandidates.first { $0.title == Self.sampleKernelFileName }!
        session.promptComposerViewModel.selectAtMentionCandidate(candidate)
        let promptBeforeSubmit = session.promptComposerViewModel.promptText

        session.promptComposerViewModel.submitPrompt()
        #expect(session.promptComposerViewModel.promptText.isEmpty)
        #expect(session.promptComposerViewModel.pendingMentions.isEmpty)

        // Агент добавил ответ
        session.outputViewModel.appendAgentMessage("Understood.")

        let userMsg = session.outputViewModel.messages.first!
        session.outputViewModel.requestUndo(for: userMsg)
        let confirmed = session.outputViewModel.confirmUndo()

        #expect(confirmed != nil)
        #expect(session.promptComposerViewModel.promptText == promptBeforeSubmit.trimmingCharacters(in: .whitespacesAndNewlines))
        #expect(session.promptComposerViewModel.pendingMentions.count == 1)
        #expect(session.promptComposerViewModel.pendingMentions.first?.insertionToken == Self.sampleKernelRelativePath)
    }
}
