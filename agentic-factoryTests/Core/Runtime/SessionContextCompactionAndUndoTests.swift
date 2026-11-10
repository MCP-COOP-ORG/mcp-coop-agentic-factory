//
//  SessionContextCompactionAndUndoTests.swift
//  agentic-factoryTests
//  Core/Runtime
//  Модульные тесты Swift Testing для сервиса семантического сжатия истории /compact, дедупликации визуальной истории,
//  LLM-контекста, фильтрации когнитивных веток и детерминированного отката Undo (AC-6, AC-10, AC-11 / Zero Magic Tokens)
//

import Foundation
import Synchronization
import Testing
@testable import MCP_Coop_Agentic_Factory

// MARK: - Мок потокового клиента для сервиса сжатия

private final class MockCompactionStreamingClient: LLMStreamingClientProtocol, Sendable {
    struct State: Sendable {
        var recordedRequests: [LLMChatRequest] = []
        var stepHandlers: [@Sendable (LLMChatRequest) throws -> [LLMStreamEvent]] = []
    }

    private let state = Mutex(State())

    func enqueueStep(_ handler: @escaping @Sendable (LLMChatRequest) throws -> [LLMStreamEvent]) {
        state.withLock { $0.stepHandlers.append(handler) }
    }

    var recordedRequests: [LLMChatRequest] {
        state.withLock { $0.recordedRequests }
    }

    func streamChat(request: LLMChatRequest) -> AsyncThrowingStream<String, any Error> {
        AsyncThrowingStream { $0.finish() }
    }

    func streamChatEvents(request: LLMChatRequest) -> AsyncThrowingStream<LLMStreamEvent, any Error> {
        let handler = state.withLock { state -> (@Sendable (LLMChatRequest) throws -> [LLMStreamEvent])? in
            state.recordedRequests.append(request)
            guard !state.stepHandlers.isEmpty else { return nil }
            return state.stepHandlers.removeFirst()
        }

        return AsyncThrowingStream { continuation in
            do {
                let events = try handler?(request) ?? []
                for event in events {
                    continuation.yield(event)
                }
                continuation.finish()
            } catch {
                continuation.finish(throwing: error)
            }
        }
    }
}

// MARK: - Тестовый набор SessionContextCompactionAndUndoTests

@Suite("Session Context Compaction, History Checkpoints & Undo SDD Tests (AC-6, AC-10, AC-11)", .serialized)
struct SessionContextCompactionAndUndoTests {
    private static let testDirPrefix = "mcpcoop-compaction-tests-"
    private static let testAPIKey = "sk-test-compaction-key"
    private static let sampleCompactedMarkdown = """
    # Architecture Summary
    - Decision: Adopted SQLite embedded database.
    - Modified: Sources/Storage/SQLiteStorage.swift
    - Verified: Unit tests passed.
    """
    private static let sampleFocusInstruction = "focus on database schema decisions"
    private static let sampleCompactionPromptTemplate = "You are a concise system architect. Compact the session context."

    private static let primaryModel = LLMModelDescriptor(
        title: "Claude 4.6 Opus [THK]",
        provider: "Anthropic",
        modelIdentifier: "claude-opus-4-6",
        recommendedTag: .thinking,
        isDefault: true
    )
    private static let fallbackModel = LLMModelDescriptor(
        title: "Claude 4.5 Sonnet [THK]",
        provider: "Anthropic",
        modelIdentifier: "claude-sonnet-4-5",
        recommendedTag: .thinking,
        isDefault: false
    )

    // MARK: - 1. Сервис семантического сжатия SessionContextCompactionService (AC-6, AC-10)

    @Test("AC-10: SessionContextCompactionService compacts session context using [THK] model and formats focus directive")
    func compactionServiceSuccessfulSummarizationWithFocusDirective() async throws {
        let mockClient = MockCompactionStreamingClient()
        mockClient.enqueueStep { _ in
            [
                .textDelta(Self.sampleCompactedMarkdown)
            ]
        }

        let service = SessionContextCompactionService(llmClient: mockClient)
        let messages = [
            LLMChatMessage(role: .user, content: "Design database storage"),
            LLMChatMessage(role: .agent, content: "I suggest using SQLite for zero-dependency local storage.")
        ]

        let sessionID = UUID()
        let request = SessionContextCompactionRequest(
            sessionID: sessionID,
            actorTag: .mainAgent,
            focusInstruction: Self.sampleFocusInstruction,
            conversationMessages: messages,
            compactedTurnCount: 2,
            compactionPromptTemplate: Self.sampleCompactionPromptTemplate,
            candidateModels: [Self.primaryModel],
            apiKeysByModelID: [Self.primaryModel.id: Self.testAPIKey],
            rateLimitMode: .unlimited
        )

        let metadata = try await service.compactSessionContext(request: request)

        #expect(metadata.summaryMarkdown == Self.sampleCompactedMarkdown)
        #expect(metadata.focusInstruction == Self.sampleFocusInstruction)
        #expect(metadata.compactedTurnCount == 2)
        #expect(metadata.estimatedTokensBefore > 0)
        #expect(metadata.estimatedTokensAfter > 0)

        // Проверяем формат запроса к LLM
        let recorded = mockClient.recordedRequests
        #expect(recorded.count == 1)
        let sentRequest = recorded[0]
        #expect(sentRequest.model.id == Self.primaryModel.id)
        #expect(sentRequest.systemPrompt == Self.sampleCompactionPromptTemplate)
        #expect(sentRequest.messages.count == 1)
        #expect(sentRequest.messages[0].content.contains("The following is the conversation history to be compacted:"))
        #expect(sentRequest.messages[0].content.contains("User Focus Directive for Compaction:"))
        #expect(sentRequest.messages[0].content.contains(Self.sampleFocusInstruction))
    }

    @Test("AC-10: SessionContextCompactionService automatically falls back to secondary model on server error")
    func compactionServiceFallbackToSecondaryModelOnFailure() async throws {
        let mockClient = MockCompactionStreamingClient()

        // Модель 1 падает с ошибкой 500
        mockClient.enqueueStep { _ in
            throw LLMRuntimeError.serverError(statusCode: 500, message: "Temporary upstream outage")
        }
        // Модель 2 успешно возвращает выжимку
        mockClient.enqueueStep { _ in
            [
                .textDelta("Fallback summarized context.")
            ]
        }

        let service = SessionContextCompactionService(llmClient: mockClient)
        let sessionID = UUID()
        let request = SessionContextCompactionRequest(
            sessionID: sessionID,
            actorTag: .mainAgent,
            focusInstruction: nil,
            conversationMessages: [LLMChatMessage(role: .user, content: "Initial prompt")],
            compactedTurnCount: 1,
            compactionPromptTemplate: Self.sampleCompactionPromptTemplate,
            candidateModels: [Self.primaryModel, Self.fallbackModel],
            apiKeysByModelID: [
                Self.primaryModel.id: Self.testAPIKey,
                Self.fallbackModel.id: Self.testAPIKey
            ],
            rateLimitMode: .unlimited
        )

        let metadata = try await service.compactSessionContext(request: request)
        #expect(metadata.summaryMarkdown == "Fallback summarized context.")
        #expect(mockClient.recordedRequests.count == 2)
        #expect(mockClient.recordedRequests[0].model.id == Self.primaryModel.id)
        #expect(mockClient.recordedRequests[1].model.id == Self.fallbackModel.id)
    }

    // MARK: - 2. Ядро и запись чекпоинта .contextCompacted (AC-6, AC-10)

    @Test("AC-6: AgentKernel.recordContextCompaction invalidates caches and appends .contextCompacted event")
    func kernelRecordContextCompactionInvalidatesCachesAndPersistsEvent() async throws {
        let scratchRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let sessionsRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let projectsRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        defer {
            try? FileManager.default.removeItem(at: scratchRootURL)
            try? FileManager.default.removeItem(at: sessionsRootURL)
            try? FileManager.default.removeItem(at: projectsRootURL)
        }

        let sessionStore = JSONLSessionEventStore(sessionsRootURL: sessionsRootURL)
        let kernel = AgentKernel(
            scratchProvider: ScratchWorkspaceProvider(baseSupportDirectoryURL: scratchRootURL),
            sessionStore: sessionStore,
            projectConfigStore: ProjectConfigStore(projectsRootURL: projectsRootURL)
        )
        let authority = try await kernel.bootstrapSession()

        let summary = ContextCompactionSummaryMetadata(
            summaryMarkdown: Self.sampleCompactedMarkdown,
            focusInstruction: Self.sampleFocusInstruction,
            estimatedTokensBefore: 1200,
            estimatedTokensAfter: 250,
            compactedTurnCount: 3
        )

        let event = try await kernel.recordContextCompaction(summary, actorTag: .mainAgent)
        #expect(event.sessionID == authority.sessionID)
        #expect(event.actorTag == .mainAgent)

        if case let .contextCompacted(persistedSummary) = event.payload {
            #expect(persistedSummary.summaryMarkdown == Self.sampleCompactedMarkdown)
            #expect(persistedSummary.focusInstruction == Self.sampleFocusInstruction)
            #expect(persistedSummary.compactedTurnCount == 3)
        } else {
            Issue.record("Expected payload to be .contextCompacted")
        }

        let events = try await sessionStore.loadEvents(sessionID: authority.sessionID, actorTag: .mainAgent)
        #expect(events.contains(where: { $0.id == event.id }))
    }

    // MARK: - 3. Дедупликация визуальной истории в loadConversationHistory (AC-6)

    @Test("AC-6: SessionCatalogService.loadConversationHistory preserves full visual history with empty text divider")
    func conversationHistoryPreservesFullTimelineWithEmptyTextDivider() async throws {
        let scratchRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let sessionsRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let projectsRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        defer {
            try? FileManager.default.removeItem(at: scratchRootURL)
            try? FileManager.default.removeItem(at: sessionsRootURL)
            try? FileManager.default.removeItem(at: projectsRootURL)
        }

        let sessionStore = JSONLSessionEventStore(sessionsRootURL: sessionsRootURL)
        let kernel = AgentKernel(
            scratchProvider: ScratchWorkspaceProvider(baseSupportDirectoryURL: scratchRootURL),
            sessionStore: sessionStore,
            projectConfigStore: ProjectConfigStore(projectsRootURL: projectsRootURL)
        )
        let authority = try await kernel.bootstrapSession()

        // Ход 1 (до чекпоинта)
        _ = try await kernel.submitUserPrompt("Turn 1 user request", actorTag: .mainAgent)
        try await kernel.recordAgentResponse(
            "Turn 1 agent response",
            eventID: UUID(),
            steps: [],
            totalDurationMilliseconds: 100,
            hasFileChangesInTurn: false,
            actorTag: .mainAgent
        )

        // Чекпоинт сжатия
        let summary = ContextCompactionSummaryMetadata(
            summaryMarkdown: Self.sampleCompactedMarkdown,
            focusInstruction: nil,
            estimatedTokensBefore: 800,
            estimatedTokensAfter: 150,
            compactedTurnCount: 1
        )
        try await kernel.recordContextCompaction(summary, actorTag: .mainAgent)

        // Ход 2 (после чекпоинта)
        _ = try await kernel.submitUserPrompt("Turn 2 user follow-up", actorTag: .mainAgent)
        try await kernel.recordAgentResponse(
            "Turn 2 agent response",
            eventID: UUID(),
            steps: [],
            totalDurationMilliseconds: 120,
            hasFileChangesInTurn: false,
            actorTag: .mainAgent
        )

        // Загружаем визуальную историю через SessionCatalogService
        let history = try await kernel.catalogService.loadConversationHistory(sessionID: authority.sessionID)
        let messages = history[.mainAgent] ?? []

        // Всего сообщений: 5 (User 1, Agent 1, Divider, User 2, Agent 2)
        #expect(messages.count == 5)
        #expect(messages[0].role == .user && messages[0].text == "Turn 1 user request")
        #expect(messages[1].role == .agent && messages[1].text == "Turn 1 agent response")

        // Разделитель чекпоинта: text пустой во избежание дублирования под AgentOutputCompactionDividerView (AC-6)
        let divider = messages[2]
        #expect(divider.role == .agent)
        #expect(divider.text == "")
        #expect(divider.compactionSummary?.summaryMarkdown == Self.sampleCompactedMarkdown)

        #expect(messages[3].role == .user && messages[3].text == "Turn 2 user follow-up")
        #expect(messages[4].role == .agent && messages[4].text == "Turn 2 agent response")
    }

    // MARK: - 4. Выборка активного контекста LLM через loadActiveLLMConversationMessages (AC-6, AC-7)

    @Test("AC-6, AC-7: loadActiveLLMConversationMessages gathers synthetic compacted pair followed strictly by post-compaction turns")
    func loadActiveLLMConversationMessagesFiltersPreCompactionHistory() async throws {
        let scratchRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let sessionsRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let projectsRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        defer {
            try? FileManager.default.removeItem(at: scratchRootURL)
            try? FileManager.default.removeItem(at: sessionsRootURL)
            try? FileManager.default.removeItem(at: projectsRootURL)
        }

        let sessionStore = JSONLSessionEventStore(sessionsRootURL: sessionsRootURL)
        let kernel = AgentKernel(
            scratchProvider: ScratchWorkspaceProvider(baseSupportDirectoryURL: scratchRootURL),
            sessionStore: sessionStore,
            projectConfigStore: ProjectConfigStore(projectsRootURL: projectsRootURL)
        )
        let authority = try await kernel.bootstrapSession()

        // 1. Старые ходы до сжатия
        _ = try await kernel.submitUserPrompt("Old turn 1 prompt", actorTag: .mainAgent)
        try await kernel.recordAgentResponse(
            "Old turn 1 answer",
            eventID: UUID(),
            steps: [],
            totalDurationMilliseconds: 50,
            hasFileChangesInTurn: false,
            actorTag: .mainAgent
        )

        // 2. Чекпоинт сжатия
        let summary = ContextCompactionSummaryMetadata(
            summaryMarkdown: Self.sampleCompactedMarkdown,
            focusInstruction: nil,
            estimatedTokensBefore: 600,
            estimatedTokensAfter: 120,
            compactedTurnCount: 1
        )
        try await kernel.recordContextCompaction(summary, actorTag: .mainAgent)

        // 3. Свежий ход после сжатия
        _ = try await kernel.submitUserPrompt("Active new turn prompt", actorTag: .mainAgent)
        try await kernel.recordAgentResponse(
            "Active new turn answer",
            eventID: UUID(),
            steps: [],
            totalDurationMilliseconds: 80,
            hasFileChangesInTurn: false,
            actorTag: .mainAgent
        )

        // 4. Загружаем активный контекст для языковой модели
        let llmMessages = try await kernel.catalogService.loadActiveLLMConversationMessages(
            sessionID: authority.sessionID,
            actorTag: .mainAgent,
            artifactStore: kernel.artifactStore
        )

        // Должно быть ровно 4 сообщения:
        // [0] synthetic user: "[Compacted Session Context Summary]\n\n" + summary
        // [1] synthetic agent: "Understood. Continuing from the compacted session context summary."
        // [2] user: "Active new turn prompt"
        // [3] agent: "Active new turn answer"
        #expect(llmMessages.count == 4)

        #expect(llmMessages[0].role == .user)
        #expect(llmMessages[0].content.hasPrefix(SlashCommandTokens.compactedSummaryUserHeader))
        #expect(llmMessages[0].content.contains(Self.sampleCompactedMarkdown))

        #expect(llmMessages[1].role == .agent)
        #expect(llmMessages[1].content == SlashCommandTokens.compactedSummaryAgentAck)

        #expect(llmMessages[2].role == .user)
        #expect(llmMessages[2].content == "Active new turn prompt")

        #expect(llmMessages[3].role == .agent)
        #expect(llmMessages[3].content == "Active new turn answer")

        // Старые сообщения полностью отсечены от LLM-контекста
        #expect(!llmMessages.contains(where: { $0.content == "Old turn 1 prompt" }))
        #expect(!llmMessages.contains(where: { $0.content == "Old turn 1 answer" }))
    }

    // MARK: - 5. Фильтрация изолированных веток loadCognitiveBranchHistories (AC-10)

    @Test("AC-10: loadCognitiveBranchHistories returns branch exchanges only after the last .contextCompacted event")
    func cognitiveBranchHistoriesFilteredPostCompaction() async throws {
        let scratchRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let sessionsRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let projectsRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        defer {
            try? FileManager.default.removeItem(at: scratchRootURL)
            try? FileManager.default.removeItem(at: sessionsRootURL)
            try? FileManager.default.removeItem(at: projectsRootURL)
        }

        let sessionStore = JSONLSessionEventStore(sessionsRootURL: sessionsRootURL)
        let kernel = AgentKernel(
            scratchProvider: ScratchWorkspaceProvider(baseSupportDirectoryURL: scratchRootURL),
            sessionStore: sessionStore,
            projectConfigStore: ProjectConfigStore(projectsRootURL: projectsRootURL)
        )
        let authority = try await kernel.bootstrapSession()

        // 1. Ветка Decision до сжатия
        try await kernel.recordCognitiveBranchTurn(
            module: .decision,
            requestText: "Old Decision Request",
            responseText: "Old Decision Response",
            actorTag: .mainAgent
        )

        // 2. Чекпоинт сжатия
        let summary = ContextCompactionSummaryMetadata(
            summaryMarkdown: "Compacted branch state",
            focusInstruction: nil,
            estimatedTokensBefore: 400,
            estimatedTokensAfter: 100,
            compactedTurnCount: 1
        )
        try await kernel.recordContextCompaction(summary, actorTag: .mainAgent)

        // 3. Ветка Decision после сжатия
        try await kernel.recordCognitiveBranchTurn(
            module: .decision,
            requestText: "Post Compaction Decision Request",
            responseText: "Post Compaction Decision Response",
            actorTag: .mainAgent
        )

        let histories = try await kernel.catalogService.loadCognitiveBranchHistories(
            sessionID: authority.sessionID,
            actorTag: .mainAgent
        )

        let decisionMessages = histories[.decision] ?? []
        #expect(decisionMessages.count == 2)
        #expect(decisionMessages[0].role == .user && decisionMessages[0].content == "Post Compaction Decision Request")
        #expect(decisionMessages[1].role == .agent && decisionMessages[1].content == "Post Compaction Decision Response")
        #expect(!decisionMessages.contains(where: { $0.content == "Old Decision Request" }))
    }

    // MARK: - 6. Персистентное обновление карточки /grill-me updateSelectedGrillOption (AC-8)

    @Test("AC-8: updateSelectedGrillOption updates option choice in JSONL event store via upsertEvent")
    func updateSelectedGrillOptionPersistsSelectionInJSONL() async throws {
        let scratchRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let sessionsRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let projectsRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        defer {
            try? FileManager.default.removeItem(at: scratchRootURL)
            try? FileManager.default.removeItem(at: sessionsRootURL)
            try? FileManager.default.removeItem(at: projectsRootURL)
        }

        let sessionStore = JSONLSessionEventStore(sessionsRootURL: sessionsRootURL)
        let kernel = AgentKernel(
            scratchProvider: ScratchWorkspaceProvider(baseSupportDirectoryURL: scratchRootURL),
            sessionStore: sessionStore,
            projectConfigStore: ProjectConfigStore(projectsRootURL: projectsRootURL)
        )
        let authority = try await kernel.bootstrapSession()

        let responseEventID = UUID()
        let grillPayload = InteractiveGrillQuestionPayload(
            question: "Which pattern to use?",
            options: [
                InteractiveGrillOption(id: "opt_repository", title: "Repository", isRecommended: true),
                InteractiveGrillOption(id: "opt_active_record", title: "ActiveRecord", isRecommended: false)
            ],
            selectedOptionID: nil
        )

        try await kernel.recordAgentResponse(
            "Please choose a pattern",
            eventID: responseEventID,
            steps: [],
            totalDurationMilliseconds: 200,
            hasFileChangesInTurn: false,
            grillQuestion: grillPayload,
            hasActionablePlan: false,
            actorTag: .mainAgent
        )

        // Пользователь выбрал опцию 'opt_repository'
        try await kernel.catalogService.updateSelectedGrillOption(
            sessionID: authority.sessionID,
            actorTag: .mainAgent,
            messageID: responseEventID,
            selectedOptionID: "opt_repository"
        )

        // Проверяем, что событие в JSONL хранилище обновилось
        let events = try await sessionStore.loadEvents(sessionID: authority.sessionID, actorTag: .mainAgent)
        guard let matchingEvent = events.first(where: { $0.id == responseEventID }) else {
            Issue.record("Expected to find response event in sessionStore")
            return
        }

        if case let .agentResponseEmitted(_, _, _, _, _, updatedGrill, _) = matchingEvent.payload {
            #expect(updatedGrill?.selectedOptionID == "opt_repository")
            #expect(updatedGrill?.options.count == 2)
        } else {
            Issue.record("Expected payload to be .agentResponseEmitted")
        }
    }

    // MARK: - 7. Детерминированный откат Undo с удалением чекпоинта (AC-10, AC-11)

    @Test("AC-10, AC-11: Undo rollback before .contextCompacted removes compaction checkpoint and restores uncompacted LLM history")
    func undoRollbackBeforeCompactionRestoresFullUncompactedLLMContext() async throws {
        let scratchRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let sessionsRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let projectsRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        defer {
            try? FileManager.default.removeItem(at: scratchRootURL)
            try? FileManager.default.removeItem(at: sessionsRootURL)
            try? FileManager.default.removeItem(at: projectsRootURL)
        }

        let sessionStore = JSONLSessionEventStore(sessionsRootURL: sessionsRootURL)
        let kernel = AgentKernel(
            scratchProvider: ScratchWorkspaceProvider(baseSupportDirectoryURL: scratchRootURL),
            sessionStore: sessionStore,
            projectConfigStore: ProjectConfigStore(projectsRootURL: projectsRootURL)
        )
        let authority = try await kernel.bootstrapSession()

        // Ход 1
        let (prompt1ID, _) = try await kernel.submitUserPrompt("Turn 1 prompt", actorTag: .mainAgent)
        guard let prompt1ID else {
            Issue.record("Expected prompt1ID")
            return
        }
        try await kernel.recordAgentResponse(
            "Turn 1 response",
            eventID: UUID(),
            steps: [],
            totalDurationMilliseconds: 100,
            hasFileChangesInTurn: false,
            actorTag: .mainAgent
        )

        // Ход 2
        let (prompt2ID, _) = try await kernel.submitUserPrompt("Turn 2 prompt", actorTag: .mainAgent)
        guard let prompt2ID else {
            Issue.record("Expected prompt2ID")
            return
        }
        try await kernel.recordAgentResponse(
            "Turn 2 response",
            eventID: UUID(),
            steps: [],
            totalDurationMilliseconds: 100,
            hasFileChangesInTurn: false,
            actorTag: .mainAgent
        )

        // Записываем сжатие после Хода 2
        let summary = ContextCompactionSummaryMetadata(
            summaryMarkdown: "Compacted after Turn 2",
            focusInstruction: nil,
            estimatedTokensBefore: 1000,
            estimatedTokensAfter: 200,
            compactedTurnCount: 2
        )
        try await kernel.recordContextCompaction(summary, actorTag: .mainAgent)

        // Откатываемся к Ходу 2 (удаляя Ход 2 и всё, что было после него, включая сжатие)
        try await kernel.rollbackToUserPrompt(
            eventID: prompt2ID,
            actorTag: .mainAgent,
            revertFileChanges: false
        )

        // Проверяем: события сжатия больше нет в хранилище
        let remainingEvents = try await sessionStore.loadEvents(sessionID: authority.sessionID, actorTag: .mainAgent)
        #expect(!remainingEvents.contains(where: {
            if case .contextCompacted = $0.payload { return true }
            return false
        }))

        // Проверяем: loadActiveLLMConversationMessages теперь отдаёт исходный нескомпактированный контекст (только Ход 1)
        let activeLLMMessages = try await kernel.catalogService.loadActiveLLMConversationMessages(
            sessionID: authority.sessionID,
            actorTag: .mainAgent,
            artifactStore: kernel.artifactStore
        )
        #expect(activeLLMMessages.count == 2)
        #expect(activeLLMMessages[0].content == "Turn 1 prompt")
        #expect(activeLLMMessages[1].content == "Turn 1 response")
        #expect(!activeLLMMessages.contains(where: { $0.content.contains(SlashCommandTokens.compactedSummaryUserHeader) }))
    }

    // MARK: - 8. Пересчёт липкого режима recomputeStickyModeFromHistory при Undo (AC-11)

    @Test("AC-11: recomputeStickyModeFromHistory recalculates active sticky mode across /plan, Proceed, /grill-me and /goal")
    @MainActor
    func recomputeStickyModeFromHistoryTransitions() throws {
        let scratchRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        defer { try? FileManager.default.removeItem(at: scratchRootURL) }

        let coordinator = WorkspaceRuntimeCoordinator(
            homeDirectoryURL: scratchRootURL,
            defaultSceneStateFileURL: scratchRootURL.appendingPathComponent("state.json")
        )

        // 1. История с /plan -> Sticky Read-Only активен
        let msgPlan = ConversationMessage(
            role: .user,
            text: "design architecture",
            invokedSlashCommandSlug: BuiltInSlashCommandKind.plan.rawValue
        )
        coordinator.recomputeStickyModeFromHistory([msgPlan], for: .mainAgent)
        #expect(coordinator.activeStickyModeByAgent[AgentActorTag.mainAgent.code]?.commandKind == .plan)
        #expect(coordinator.activeStickyModeByAgent[AgentActorTag.mainAgent.code]?.blocksMutatingTools == true)

        // 2. Пользователь нажимает Proceed (slashPlanProceedPromptText) -> Sticky Read-Only сбрасывается
        let msgProceed = ConversationMessage(
            role: .user,
            text: AppStrings.slashPlanProceedPromptText
        )
        coordinator.recomputeStickyModeFromHistory([msgPlan, msgProceed], for: .mainAgent)
        #expect(coordinator.activeStickyModeByAgent[AgentActorTag.mainAgent.code] == nil)

        // 3. История с /grill-me -> Sticky Read-Only активен
        let msgGrill = ConversationMessage(
            role: .user,
            text: "interview me",
            invokedSlashCommandSlug: BuiltInSlashCommandKind.grillMe.rawValue
        )
        coordinator.recomputeStickyModeFromHistory([msgGrill], for: .mainAgent)
        #expect(coordinator.activeStickyModeByAgent[AgentActorTag.mainAgent.code]?.commandKind == .grillMe)

        // 4. История с /goal -> сбрасывает режим
        let msgGoal = ConversationMessage(
            role: .user,
            text: "finish task",
            invokedSlashCommandSlug: BuiltInSlashCommandKind.goal.rawValue
        )
        coordinator.recomputeStickyModeFromHistory([msgGrill, msgGoal], for: .mainAgent)
        #expect(coordinator.activeStickyModeByAgent[AgentActorTag.mainAgent.code] == nil)

        // 5. Откат (Undo): если список сообщений пуст, режим очищается
        coordinator.recomputeStickyModeFromHistory([], for: .mainAgent)
        #expect(coordinator.activeStickyModeByAgent[AgentActorTag.mainAgent.code] == nil)
    }
}
