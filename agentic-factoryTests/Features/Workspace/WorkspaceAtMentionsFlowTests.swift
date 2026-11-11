//
//  WorkspaceAtMentionsFlowTests.swift
//  agentic-factoryTests
//  Features/Workspace
//  Сквозные интеграционные тесты подсистемы @-меншенов: инвариант 100% Server Prefix KV-Cache,
//  чистота таймлайна диалога, сохранение в events-MA.jsonl, детерминированный откат Undo и обработка предупреждений безопасности (AC-1, AC-4, AC-6, AC-7, AC-8 / Swift Testing / @MainActor)
//

import Foundation
import Synchronization
import Testing
@testable import MCP_Coop_Agentic_Factory

// MARK: - Мок потокового клиента для перехвата запросов на проводе (AC-6)

private final class MockAtMentionStreamingClient: LLMStreamingClientProtocol, Sendable {
    struct State: Sendable {
        var recordedRequests: [LLMChatRequest] = []
        var responseChunks: [String] = ["Acknowledged."]
    }

    private let state = Mutex(State())

    func setResponseChunks(_ chunks: [String]) {
        state.withLock { $0.responseChunks = chunks }
    }

    var recordedRequests: [LLMChatRequest] {
        state.withLock { $0.recordedRequests }
    }

    func streamChat(request: LLMChatRequest) -> AsyncThrowingStream<String, any Error> {
        let chunks = state.withLock { state -> [String] in
            state.recordedRequests.append(request)
            return state.responseChunks
        }
        return AsyncThrowingStream { continuation in
            for chunk in chunks {
                continuation.yield(chunk)
            }
            continuation.finish()
        }
    }
}

// MARK: - Тестовый набор WorkspaceAtMentionsFlowTests

@Suite("Сквозные интеграционные тесты @-меншенов рантайма, KV-Cache и рабочей области (Features.Workspace)", .serialized)
@MainActor
struct WorkspaceAtMentionsFlowTests {
    private static let testDirPrefix = "mcpcoop-atmentions-flow-tests-"
    private static let sampleFileRelativePath = "Sources/SampleService.swift"
    private static let sampleFileContent = "// Sample Swift Service\npublic struct SampleService {}\n"
    private static let testAPIKey = "sk-test-atmention-key"

    @MainActor
    private struct TestHarness {
        let tempHomeURL: URL
        let scratchRootURL: URL
        let sessionsRootURL: URL
        let projectsRootURL: URL
        let coordinator: WorkspaceRuntimeCoordinator
        let mockClient: MockAtMentionStreamingClient
        let sessionStore: JSONLSessionEventStore
        let profileStore: AppProfileStore
        let catalogStore: ModelCatalogStore
        let keychainStore: InMemoryKeychainStore
    }

    @MainActor
    private static func withIsolatedHarness(
        _ body: @MainActor (TestHarness) async throws -> Void
    ) async throws {
        let tempHomeURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: testDirPrefix)
        let scratchRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: testDirPrefix)
        let sessionsRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: testDirPrefix)
        let projectsRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: testDirPrefix)
        defer {
            try? FileManager.default.removeItem(at: tempHomeURL)
            try? FileManager.default.removeItem(at: scratchRootURL)
            try? FileManager.default.removeItem(at: sessionsRootURL)
            try? FileManager.default.removeItem(at: projectsRootURL)
        }

        try await AppProfileStore.withIsolatedTestStore { _, profileStore in
            let catalogStore = ModelCatalogStore(homeDirectoryURL: tempHomeURL)
            let agentCatalogStore = AgentCatalogStore(homeDirectoryURL: tempHomeURL)
            let keychainStore = InMemoryKeychainStore()
            let mockClient = MockAtMentionStreamingClient()
            let sessionStore = JSONLSessionEventStore(sessionsRootURL: sessionsRootURL)
            let defaultSceneStateFileURL = SandboxTokens.defaultSceneStateConfigFileURL(homeDirectoryURL: tempHomeURL)

            let kernel = AgentKernel(
                scratchProvider: ScratchWorkspaceProvider(baseSupportDirectoryURL: scratchRootURL),
                sessionStore: sessionStore,
                projectConfigStore: ProjectConfigStore(projectsRootURL: projectsRootURL)
            )
            let coordinator = WorkspaceRuntimeCoordinator(
                kernel: kernel,
                profileStore: profileStore,
                modelCatalogStore: catalogStore,
                agentCatalogStore: agentCatalogStore,
                keychainStore: keychainStore,
                llmClient: mockClient,
                defaultSceneStateFileURL: defaultSceneStateFileURL
            )

            // Конфигурируем активную модель мышления [THK] с валидным ключом
            let testModel = LLMModelDescriptor(
                title: "Claude 4.6 Sonnet Test",
                provider: "Anthropic",
                modelIdentifier: "claude-sonnet-test",
                recommendedTag: .thinking,
                isDefault: true
            )
            coordinator.saveModel(testModel, apiKey: testAPIKey)
            coordinator.setModelEnabled(true, modelID: testModel.id, for: .mainAgent, module: .thinking)

            let harness = TestHarness(
                tempHomeURL: tempHomeURL,
                scratchRootURL: scratchRootURL,
                sessionsRootURL: sessionsRootURL,
                projectsRootURL: projectsRootURL,
                coordinator: coordinator,
                mockClient: mockClient,
                sessionStore: sessionStore,
                profileStore: profileStore,
                catalogStore: catalogStore,
                keychainStore: keychainStore
            )
            try await body(harness)
        }
    }

    // MARK: - 1. Инвариант 100% Server KV-Cache и чистота таймлайна (AC-6, AC-8)

    @Test("AC-6 & AC-8: Системный промпт и tools идентичны на проводе, <mentioned_context> только в хвосте user message, JSONL чист")
    func kvCachePreservedAndTimelineCleanOnAtMentionSubmit() async throws {
        try await Self.withIsolatedHarness { harness in
            let coordinator = harness.coordinator
            let mockClient = harness.mockClient

            let authority = try await coordinator.startNewSession()

            // Создаём тестовый файл в рабочей области
            let sampleFileURL = authority.rootDirectoryURL.appendingPathComponent(Self.sampleFileRelativePath)
            try FileManager.default.createDirectory(at: sampleFileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(Self.sampleFileContent.utf8).write(to: sampleFileURL)

            // Ход 1: отправка обычного промпта без меншенов
            let promptWithoutMention = "Build feature scaffold"
            _ = try await coordinator.submitPrompt(promptWithoutMention, actorTag: .mainAgent)

            #expect(mockClient.recordedRequests.count == 1)
            let requestTurn1 = mockClient.recordedRequests[0]

            // Ход 2: отправка промпта с @-меншеном файла
            let descriptor = AtMentionCandidateDescriptor(
                id: "file:\(Self.sampleFileRelativePath)",
                category: .filesAndFolders,
                badge: .file,
                insertionToken: Self.sampleFileRelativePath,
                title: "SampleService.swift",
                subtitle: Self.sampleFileRelativePath,
                target: .workspaceFile(relativePath: Self.sampleFileRelativePath)
            )
            let mention = AtMentionAttachment(candidate: descriptor)
            let promptWithMention = "Refactor @\(Self.sampleFileRelativePath) with tests"

            _ = try await coordinator.submitPrompt(
                promptWithMention,
                mentions: [mention],
                actorTag: .mainAgent
            )

            #expect(mockClient.recordedRequests.count == 2)
            let requestTurn2 = mockClient.recordedRequests[1]

            // 1. Инвариант KV-Cache (AC-6): systemPrompt и tools на проводе байт-в-байт идентичны
            #expect(requestTurn2.systemPrompt == requestTurn1.systemPrompt)
            #expect(requestTurn2.tools == requestTurn1.tools)

            // 2. Блок <mentioned_context> присутствует только в теле последнего пользовательского сообщения для LLM
            let lastOutboundMessage = requestTurn2.messages.last
            #expect(lastOutboundMessage?.content.contains(AtMentionTokens.mentionedContextOpenTag) == true)
            #expect(lastOutboundMessage?.content.contains(AtMentionTokens.mentionedContextCloseTag) == true)
            #expect(lastOutboundMessage?.content.contains(Self.sampleFileRelativePath) == true)

            // 3. Чистота персистентности (AC-8): в events-MA.jsonl и loadConversationHistory текст чист от XML-конверта
            let history = try await coordinator.catalogService.loadConversationHistory(
                sessionID: authority.sessionID,
                agents: [.mainAgent]
            )
            let userMessages = history[.mainAgent]?.filter { $0.role == .user } ?? []
            #expect(userMessages.count == 2)

            let turn2UserMsg = userMessages[1]
            #expect(turn2UserMsg.text == promptWithMention)
            #expect(!turn2UserMsg.text.contains(AtMentionTokens.mentionedContextOpenTag))
            #expect(!turn2UserMsg.text.contains(AtMentionTokens.mentionedContextCloseTag))
            #expect(turn2UserMsg.mentions.count == 1)
            #expect(turn2UserMsg.mentions.first?.insertionToken == Self.sampleFileRelativePath)
        }
    }

    // MARK: - 2. Детерминированный откат Undo на уровне ядра и UI (AC-8)

    @Test("AC-8: Откат Undo усекает историю сессии, а WorkspaceAgentSession возвращает текст и меншены в композер")
    func undoRollbackRestoresComposerStateAndTruncatesSessionHistory() async throws {
        try await Self.withIsolatedHarness { harness in
            let coordinator = harness.coordinator
            let authority = try await coordinator.startNewSession()

            // 1. Проверяем откат на уровне ядра (AgentKernel / WorkspaceRuntimeCoordinator)
            let promptText = "Inspect @\(Self.sampleFileRelativePath) structure"
            _ = try await coordinator.submitPrompt(promptText, actorTag: .mainAgent)

            let history = try await coordinator.catalogService.loadConversationHistory(
                sessionID: authority.sessionID,
                agents: [.mainAgent]
            )
            let userTurn = history[.mainAgent]?.first(where: { $0.role == .user })
            #expect(userTurn != nil)

            await coordinator.rollbackConversationToUserPrompt(
                messageID: userTurn!.id,
                actorTag: .mainAgent,
                revertFileChanges: false
            )

            let rolledBackHistory = try await coordinator.catalogService.loadConversationHistory(
                sessionID: authority.sessionID,
                agents: [.mainAgent]
            )
            #expect(rolledBackHistory[.mainAgent]?.isEmpty ?? true)

            // 2. Проверяем откат на уровне сессии WorkspaceAgentSession -> PromptComposerViewModel
            let session = WorkspaceAgentSession(actorTag: .mainAgent)
            let descriptor = AtMentionCandidateDescriptor(
                id: "file:\(Self.sampleFileRelativePath)",
                category: .filesAndFolders,
                badge: .file,
                insertionToken: Self.sampleFileRelativePath,
                title: "SampleService.swift",
                subtitle: Self.sampleFileRelativePath,
                target: .workspaceFile(relativePath: Self.sampleFileRelativePath)
            )
            let mention = AtMentionAttachment(candidate: descriptor)

            session.promptComposerViewModel.promptText = promptText
            session.promptComposerViewModel.restorePendingMentions([mention])
            session.promptComposerViewModel.submitPrompt()

            #expect(session.promptComposerViewModel.promptText.isEmpty)
            #expect(session.promptComposerViewModel.pendingMentions.isEmpty)
            #expect(session.outputViewModel.messages.count == 1)

            let bubbleMsg = session.outputViewModel.messages.first!
            #expect(bubbleMsg.mentions.count == 1)

            // Добавляем ответ агента
            session.outputViewModel.appendAgentMessage("Report generated.")
            #expect(session.outputViewModel.messages.count == 2)

            // Пользователь запрашивает и подтверждает откат
            session.outputViewModel.requestUndo(for: bubbleMsg)
            let confirmedState = session.outputViewModel.confirmUndo()

            #expect(confirmedState != nil)
            #expect(session.outputViewModel.messages.isEmpty)
            #expect(session.promptComposerViewModel.promptText == promptText)
            #expect(session.promptComposerViewModel.pendingMentions.count == 1)
            #expect(session.promptComposerViewModel.pendingMentions.first?.insertionToken == Self.sampleFileRelativePath)
        }
    }

    // MARK: - 3. Отказоустойчивость и логирование в Inspector -> Logs (AC-7)

    @Test("AC-7: Несуществующий или заблокированный @-токен логирует .warning, не роняя ход и не раскрывая секреты")
    func nonexistentOrProtectedAtMentionLogsWarningWithoutFailingTurn() async throws {
        try await Self.withIsolatedHarness { harness in
            let coordinator = harness.coordinator
            let mockClient = harness.mockClient
            let authority = try await coordinator.startNewSession()

            var emittedLogs: [AgentRuntimeLogRecord] = []
            coordinator.onLogRecordEmitted = { record in
                emittedLogs.append(record)
            }

            // 1. Запрос с несуществующим файлом @nonexistent/missing.swift
            _ = try await coordinator.submitPrompt(
                "Read @nonexistent/missing.swift please",
                actorTag: .mainAgent
            )

            #expect(emittedLogs.contains { $0.level == .warning })
            #expect(mockClient.recordedRequests.count == 1)

            // 2. Создаём защищённый файл .env с секретом
            let envURL = authority.rootDirectoryURL.appendingPathComponent(".env")
            try Data("SUPER_SECRET_TOKEN=xyz987654321\n".utf8).write(to: envURL)

            emittedLogs.removeAll()

            _ = try await coordinator.submitPrompt(
                "Inspect @.env secrets",
                actorTag: .mainAgent
            )

            // Проверяем, что в логах появился .warning о защищённом пути
            #expect(emittedLogs.contains { $0.level == .warning })

            // Проверяем, что содержимое секрета не утекло на провод к LLM
            let lastRequest = mockClient.recordedRequests.last
            let lastMessageContent = lastRequest?.messages.last?.content ?? ""
            #expect(!lastMessageContent.contains("xyz987654321"))
        }
    }
}
