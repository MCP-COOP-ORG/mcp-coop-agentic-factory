//
//  LLMModelRuntimeTests.swift
//  agentic-factoryTests
//  Core/Runtime
//  Модульные и интеграционные SDD-тесты когнитивных модулей ([THK], [DEC], [EXC]), каталога моделей (models.json), Keychain-хранилища, резолвера эндпоинтов, SSE-парсера, автоматического фолбэка [THK] и персистентного восстановления мульти-шагового диалога в JSONL (AC-1..AC-8)
//

import Foundation
import Synchronization
import Testing
@testable import MCP_Coop_Agentic_Factory

/// Заглушка потокового клиента `LLMStreamingClientProtocol` для детерминированного тестирования SSE-стриминга и цепочки фолбэка (`AC-5`, `AC-6`).
private final class MockLLMStreamingClient: LLMStreamingClientProtocol, Sendable {
    struct State: Sendable {
        var recordedRequests: [LLMChatRequest] = []
        var handlerByModelID: [UUID: @Sendable (LLMChatRequest) throws -> [String]] = [:]
    }

    private let state = Mutex(State())

    func setHandler(
        for modelID: UUID,
        handler: @escaping @Sendable (LLMChatRequest) throws -> [String]
    ) {
        state.withLock { $0.handlerByModelID[modelID] = handler }
    }

    var recordedRequests: [LLMChatRequest] {
        state.withLock { $0.recordedRequests }
    }

    func streamChat(request: LLMChatRequest) -> AsyncThrowingStream<String, any Error> {
        let handler = state.withLock { state -> (@Sendable (LLMChatRequest) throws -> [String])? in
            state.recordedRequests.append(request)
            return state.handlerByModelID[request.model.id]
        }

        return AsyncThrowingStream { continuation in
            do {
                let chunks = try handler?(request) ?? []
                for chunk in chunks {
                    continuation.yield(chunk)
                }
                continuation.finish()
            } catch {
                continuation.finish(throwing: error)
            }
        }
    }
}

@Suite("Cognitive Model Modules ([THK]/[DEC]/[EXC]), Catalog, SSE & Fallback SDD Tests (AC-1..AC-8)")
struct LLMModelRuntimeTests {
    private static let testDirPrefix = "mcpcoop-llm-tests-"
    private static let primaryTitle = "Claude 4.6 Sonnet"
    private static let fallbackTitle = "Gemini 3.1 Pro"
    private static let execTitle = "DeepSeek V3"
    private static let openRouterProvider = "OpenRouter"
    private static let anthropicProvider = "Anthropic"
    private static let customGatewayURL = "https://gateway.local:8443"
    private static let primaryModelID = "anthropic/claude-4.6-sonnet"
    private static let fallbackModelID = "google/gemini-3.1-pro"
    private static let execModelID = "deepseek/deepseek-chat"
    private static let primaryAPIKey = "sk-or-primary-secret-key"
    private static let fallbackAPIKey = "sk-or-fallback-secret-key"
    private static let firstUserPrompt = "Explain the [THK] fallback architecture"
    private static let secondUserPrompt = "Summarize the second turn"
    private static let streamedChunksTurn1 = ["Fallback ", "model ", "succeeded!"]
    private static let expectedResponseTurn1 = "Fallback model succeeded!"
    private static let streamedChunksTurn2 = ["Second ", "turn ", "complete."]
    private static let expectedResponseTurn2 = "Second turn complete."

    @Test("AC-2: ModelCatalogStore and InMemoryKeychainStore persist models, default flag invariant, module chains, and API keys")
    func modelCatalogAndKeychainRoundTrip() throws {
        let tempHomeURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        defer { try? FileManager.default.removeItem(at: tempHomeURL) }

        let catalogStore = ModelCatalogStore(homeDirectoryURL: tempHomeURL)
        let keychainStore = InMemoryKeychainStore()

        let firstModel = LLMModelDescriptor(
            title: Self.primaryTitle,
            provider: Self.openRouterProvider,
            modelIdentifier: Self.primaryModelID,
            recommendedTag: .thinking,
            isDefault: false
        )
        let secondModel = LLMModelDescriptor(
            title: Self.fallbackTitle,
            provider: Self.anthropicProvider,
            modelIdentifier: Self.fallbackModelID,
            recommendedTag: .decision,
            isDefault: true
        )

        var config = LLMModelCatalogConfiguration()
        config.upsertModel(firstModel)
        // Первая добавленная модель автоматически становится Default
        #expect(config.defaultModel?.id == firstModel.id)

        config.upsertModel(secondModel)
        // Вторая модель с isDefault = true перехватывает флаг единственной Default-модели
        #expect(config.defaultModel?.id == secondModel.id)
        #expect(config.models.filter(\.isDefault).count == 1)

        // Включаем обе модели в цепочку модуля [THK] для [MA]
        config.setModelEnabled(true, modelID: firstModel.id, for: .mainAgent, module: .thinking)
        config.setModelEnabled(true, modelID: secondModel.id, for: .mainAgent, module: .thinking)

        try catalogStore.saveCatalogConfiguration(config)
        try keychainStore.saveAPIKey(Self.primaryAPIKey, forModelID: firstModel.id)
        try keychainStore.saveAPIKey(Self.fallbackAPIKey, forModelID: secondModel.id)

        let reloadedConfig = try catalogStore.loadCatalogConfiguration()
        #expect(reloadedConfig == config)
        #expect(reloadedConfig.resolvedActiveChain(for: .mainAgent, module: .thinking).map(\.id) == [firstModel.id, secondModel.id])
        // Для модуля [DEC], где явный список пуст, автоматически подставляется Default-модель
        #expect(reloadedConfig.resolvedActiveChain(for: .mainAgent, module: .decision).map(\.id) == [secondModel.id])

        #expect(try keychainStore.loadAPIKey(forModelID: firstModel.id) == Self.primaryAPIKey)
        #expect(try keychainStore.loadAPIKey(forModelID: secondModel.id) == Self.fallbackAPIKey)

        // Удаление модели очищает её из цепочек модулей и передаёт Default оставшейся модели
        var afterDelete = reloadedConfig
        afterDelete.removeModel(id: secondModel.id)
        try keychainStore.deleteAPIKey(forModelID: secondModel.id)
        #expect(afterDelete.defaultModel?.id == firstModel.id)
        #expect(afterDelete.resolvedActiveChain(for: .mainAgent, module: .thinking).map(\.id) == [firstModel.id])
        #expect(try keychainStore.loadAPIKey(forModelID: secondModel.id) == nil)
    }

    @Test("AC-5: LLMProviderEndpointResolver and URLSessionLLMStreamingClient.parseSSEDataLine support OpenAI-compatible and Anthropic SSE streams")
    func endpointResolverAndSSELineParser() throws {
        let openRouterResolved = try LLMProviderEndpointResolver.resolve(provider: Self.openRouterProvider)
        #expect(openRouterResolved.wireProtocol == .openAICompatible)
        #expect(openRouterResolved.endpointURL.absoluteString == LLMProviderEndpointResolver.openRouterChatCompletionsURLString)

        let anthropicResolved = try LLMProviderEndpointResolver.resolve(provider: Self.anthropicProvider)
        #expect(anthropicResolved.wireProtocol == .anthropicMessages)
        #expect(anthropicResolved.endpointURL.absoluteString == LLMProviderEndpointResolver.anthropicMessagesURLString)

        let customResolved = try LLMProviderEndpointResolver.resolve(provider: Self.customGatewayURL)
        #expect(customResolved.wireProtocol == .openAICompatible)
        #expect(customResolved.endpointURL.path == "/v1/chat/completions")

        // OpenAI-compatible SSE chunk
        let openAIChunk = try URLSessionLLMStreamingClient.parseSSEDataLine(
            #"data: {"choices":[{"delta":{"content":"Hello Coop"}}]}"#,
            wireProtocol: .openAICompatible
        )
        #expect(openAIChunk == "Hello Coop")

        let doneChunk = try URLSessionLLMStreamingClient.parseSSEDataLine(
            "data: [DONE]",
            wireProtocol: .openAICompatible
        )
        #expect(doneChunk == nil)

        // Anthropic Messages SSE chunk
        let anthropicChunk = try URLSessionLLMStreamingClient.parseSSEDataLine(
            #"data: {"type":"content_block_delta","delta":{"type":"text_delta","text":"Anthropic stream"}}"#,
            wireProtocol: .anthropicMessages
        )
        #expect(anthropicChunk == "Anthropic stream")
    }

    @Test("AC-1 & AC-4: WorkspaceViewModel updates [THK]/[DEC]/[EXC] tile titles, Models (N) badges, and toggles models in module popover")
    @MainActor
    func workspaceViewModelModuleTilesAndPopoverToggle() {
        let viewModel = WorkspaceViewModel()
        let initialTiles = viewModel.activeSession.tileListState(for: .pipeline, kind: .models).items
        #expect(initialTiles.map(\.codeBadge) == ["[THK]", "[DEC]", "[EXC]"])
        #expect(initialTiles[0].pinMode == .pinnedLocked)
        #expect(initialTiles[0].title == AppStrings.workspaceModelNotConnectedTitle)
        #expect(initialTiles[0].tags.first?.count == 0)

        let primary = LLMModelDescriptor(
            title: Self.primaryTitle,
            provider: Self.openRouterProvider,
            modelIdentifier: Self.primaryModelID,
            recommendedTag: .thinking,
            isDefault: true
        )
        let secondary = LLMModelDescriptor(
            title: Self.fallbackTitle,
            provider: Self.openRouterProvider,
            modelIdentifier: Self.fallbackModelID,
            recommendedTag: .thinking,
            isDefault: false
        )

        var config = LLMModelCatalogConfiguration()
        config.upsertModel(primary)
        config.upsertModel(secondary)
        viewModel.applyModelCatalogConfiguration(config)

        // Когда явная цепочка пуста, все 3 модуля отображают Default-модель с Models (1)
        let defaultAppliedTiles = viewModel.activeSession.tileListState(for: .pipeline, kind: .models).items
        #expect(defaultAppliedTiles[0].title == Self.primaryTitle)
        #expect(defaultAppliedTiles[0].tags.first?.count == 1)

        // Нажатие на + у плитки [THK] открывает поповер для модуля .thinking
        let modelsColumn = WorkspaceTopColumnDescriptor(index: 2, tab: .pipeline, kind: .models)
        viewModel.handleColumnTileTopAccessoryTap(defaultAppliedTiles[0], in: modelsColumn)
        #expect(viewModel.activeModelPopoverModule == .thinking)

        // Включаем обе модели в цепочку [THK] через toggleModelInModule
        viewModel.toggleModelInModule(modelID: primary.id, isEnabled: true, module: .thinking)
        viewModel.toggleModelInModule(modelID: secondary.id, isEnabled: true, module: .thinking)

        let updatedTiles = viewModel.activeSession.tileListState(for: .pipeline, kind: .models).items
        #expect(updatedTiles[0].title == Self.primaryTitle)
        #expect(updatedTiles[0].tags.first?.count == 2)
        #expect(updatedTiles[0].tags.first?.detailItems.count == 2)
    }

    @Test("AC-2, AC-3, AC-4: AgentCatalogStore initializes default [MA] Orchestrator manifest in agents.json with 0o700 permissions and persists custom updates")
    func agentCatalogStoreInitializesDefaultManifestAndPersistsUpdates() throws {
        let tempHomeURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        defer { try? FileManager.default.removeItem(at: tempHomeURL) }

        let catalogStore = AgentCatalogStore(homeDirectoryURL: tempHomeURL)
        let configFileURL = catalogStore.configFileURL
        let configDirURL = catalogStore.configRootURL

        // До первой загрузки файл agents.json ещё не существует
        #expect(!FileManager.default.fileExists(atPath: configFileURL.path))

        // 1. Первая загрузка автоматически инициализирует дефолтный манифест [MA] Orchestrator и сохраняет agents.json на диск (AC-2, AC-3)
        let initialConfig = try catalogStore.loadCatalogConfiguration()
        #expect(FileManager.default.fileExists(atPath: configFileURL.path))
        #expect(initialConfig.schemaVersion == AgentManifestDescriptor.defaultSchemaVersion)
        #expect(initialConfig.agents.count == 1)

        let mainAgent = initialConfig.agents[0]
        #expect(mainAgent.actorTag == .mainAgent)
        #expect(mainAgent.name == AgentActorTag.defaultMainAgentRoleTitle)
        #expect(mainAgent.description == AgentManifestDescriptor.defaultOrchestratorDescription)
        #expect(mainAgent.systemPrompt == AgentManifestDescriptor.defaultOrchestratorSystemPrompt)
        #expect(mainAgent.capabilities.streamingSupported == true)
        #expect(mainAgent.capabilities.subagentSpawningSupported == true)
        #expect(mainAgent.capabilities.harnessMutationSupported == true)
        #expect(mainAgent.capabilities.sandboxExecutionSupported == true)
        #expect(mainAgent.boundSkills == AgentManifestDescriptor.defaultOrchestratorBoundSkills)
        #expect(mainAgent.boundMCPServers == AgentManifestDescriptor.defaultOrchestratorBoundMCPServers)

        // Проверяем наличие всех 5 базовых команд харнеса (AC-2, AC-4)
        let commands = mainAgent.harnessCommands
        #expect(commands.count == AgentHarnessCommandKind.allCases.count)
        for kind in AgentHarnessCommandKind.allCases {
            let command = commands.first(where: { $0.id == kind.rawValue })
            #expect(command != nil)
            #expect(command?.summary == kind.defaultSummary)
            #expect(command?.isEnabled == true)
        }

        // Проверяем права 0o700 на родительскую директорию config (Zero Magic Tokens)
        let dirAttributes = try FileManager.default.attributesOfItem(atPath: configDirURL.path)
        let dirPermissions = (dirAttributes[.posixPermissions] as? NSNumber)?.intValue ?? 0
        #expect((dirPermissions & SandboxTestSupport.permissionMask) == SandboxTokens.ownerOnlyDirectoryPermissions)

        // 2. Модификация и сохранение кастомного systemPrompt с проверкой Round-Trip
        var updatedConfig = initialConfig
        var updatedMainAgent = mainAgent
        let customPrompt = "Custom system prompt for testing orchestrator behavior"
        updatedMainAgent.systemPrompt = customPrompt
        updatedConfig.upsertAgent(updatedMainAgent)

        try catalogStore.saveCatalogConfiguration(updatedConfig)

        // Создаём новый экземпляр store для имитации перезапуска приложения
        let reloadedStore = AgentCatalogStore(homeDirectoryURL: tempHomeURL)
        let reloadedConfig = try reloadedStore.loadCatalogConfiguration()
        #expect(reloadedConfig.agents.count == 1)
        let reloadedMainAgent = reloadedConfig.manifest(for: .mainAgent)
        #expect(reloadedMainAgent.systemPrompt == customPrompt)
        #expect(reloadedMainAgent.name == AgentActorTag.defaultMainAgentRoleTitle)
        #expect(reloadedMainAgent.harnessCommands.count == AgentHarnessCommandKind.allCases.count)
    }

    @Test("AC-5, AC-6, AC-7, AC-8: WorkspaceRuntimeCoordinator streams via [THK], falls back on 429 error, persists response in JSONL, and replays multi-turn conversation")
    @MainActor
    func coordinatorStreamsFallbackAndPersistsMultiTurnHistory() async throws {
        let tempHomeURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let scratchRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let sessionsRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let projectsRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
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
            let mockClient = MockLLMStreamingClient()
            let sessionStore = JSONLSessionEventStore(sessionsRootURL: sessionsRootURL)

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
                llmClient: mockClient
            )

            let workspaceVM = WorkspaceViewModel()
            let logsVM = AgentLogsViewModel(initialEntries: [])

            coordinator.onLogRecordEmitted = { record in
                logsVM.appendEntry(level: record.level, actorTag: record.actorTag, message: record.message)
            }
            coordinator.onModelCatalogDidChange = { config in
                workspaceVM.applyModelCatalogConfiguration(config)
            }
            coordinator.onStreamingStateChanged = { actorTag, isStreaming, status in
                workspaceVM.applyStreamingState(for: actorTag, isStreaming: isStreaming, failureStatus: status)
            }
            coordinator.onStreamingChunkEmitted = { actorTag, chunk in
                workspaceVM.appendStreamingChunk(chunk, for: actorTag)
            }
            coordinator.onStreamingPartialReset = { actorTag in
                workspaceVM.resetPartialStreamingMessage(for: actorTag)
            }
            coordinator.onStreamingFinished = { actorTag, errorMessage in
                workspaceVM.finishStreaming(for: actorTag, errorMessage: errorMessage)
            }
            coordinator.onConversationHistoryLoaded = { history in
                workspaceVM.replaceConversationMessages(history)
            }

            // Регистрируем 2 модели и включаем обе в цепочку [THK] для [MA]
            let primaryModel = LLMModelDescriptor(
                title: Self.primaryTitle,
                provider: Self.openRouterProvider,
                modelIdentifier: Self.primaryModelID,
                recommendedTag: .thinking,
                isDefault: true
            )
            let fallbackModel = LLMModelDescriptor(
                title: Self.fallbackTitle,
                provider: Self.openRouterProvider,
                modelIdentifier: Self.fallbackModelID,
                recommendedTag: .thinking,
                isDefault: false
            )
            coordinator.saveModel(primaryModel, apiKey: Self.primaryAPIKey)
            coordinator.saveModel(fallbackModel, apiKey: Self.fallbackAPIKey)
            coordinator.setModelEnabled(true, modelID: primaryModel.id, for: .mainAgent, module: .thinking)
            coordinator.setModelEnabled(true, modelID: fallbackModel.id, for: .mainAgent, module: .thinking)

            // Первая модель возвращает 429 (Quota Exhausted), вторая — успешно стримит ответ по чанкам
            mockClient.setHandler(for: primaryModel.id) { _ in
                throw LLMRuntimeError.rateLimitedOrQuotaExhausted(statusCode: 429, message: "Tokens exhausted")
            }
            mockClient.setHandler(for: fallbackModel.id) { _ in
                Self.streamedChunksTurn1
            }

            _ = try await coordinator.startNewSession()

            // Ход 1: отправляем первый вопрос пользователя
            workspaceVM.activeOutputViewModel.appendUserPrompt(Self.firstUserPrompt)
            _ = try await coordinator.submitPrompt(Self.firstUserPrompt, actorTag: .mainAgent)

            // Проверяем, что сработал фолбэк (записан .warning лог и финальный .success лог), а ответ модели собран в ленте
            #expect(logsVM.entries.contains { $0.level == .warning })
            #expect(logsVM.entries.contains { $0.level == .success })
            #expect(workspaceVM.activeOutputViewModel.messages.count == 2)
            #expect(workspaceVM.activeOutputViewModel.messages.last?.role == .agent)
            #expect(workspaceVM.activeOutputViewModel.messages.last?.text == Self.expectedResponseTurn1)
            #expect(workspaceVM.activeOutputViewModel.messages.last?.isStreaming == false)

            // Ход 2: проверяем передачу полной multi-turn истории (Ход 1 User + Ход 1 Agent + Ход 2 User)
            mockClient.setHandler(for: primaryModel.id) { _ in
                Self.streamedChunksTurn2
            }
            workspaceVM.activeOutputViewModel.appendUserPrompt(Self.secondUserPrompt)
            _ = try await coordinator.submitPrompt(Self.secondUserPrompt, actorTag: .mainAgent)

            let lastRequest = mockClient.recordedRequests.last
            #expect(lastRequest?.messages.count == 3)
            #expect(lastRequest?.messages[0] == LLMChatMessage(role: .user, content: Self.firstUserPrompt))
            #expect(lastRequest?.messages[1] == LLMChatMessage(role: .agent, content: Self.expectedResponseTurn1))
            #expect(lastRequest?.messages[2] == LLMChatMessage(role: .user, content: Self.secondUserPrompt))
            #expect(mockClient.recordedRequests.first?.systemPrompt == AgentManifestDescriptor.defaultOrchestratorSystemPrompt)
            #expect(lastRequest?.systemPrompt == AgentManifestDescriptor.defaultOrchestratorSystemPrompt)

            // Имитируем перезапуск приложения: новый координатор + новая WorkspaceViewModel полностью восстанавливают весь диалог (4 сообщения) из JSONL (AC-7)
            let restartedKernel = AgentKernel(
                scratchProvider: ScratchWorkspaceProvider(baseSupportDirectoryURL: scratchRootURL),
                sessionStore: sessionStore,
                projectConfigStore: ProjectConfigStore(projectsRootURL: projectsRootURL)
            )
            let restartedCoordinator = WorkspaceRuntimeCoordinator(
                kernel: restartedKernel,
                profileStore: profileStore,
                modelCatalogStore: catalogStore,
                agentCatalogStore: agentCatalogStore,
                keychainStore: keychainStore,
                llmClient: mockClient
            )
            let restartedWorkspaceVM = WorkspaceViewModel()
            restartedCoordinator.onConversationHistoryLoaded = { history in
                restartedWorkspaceVM.replaceConversationMessages(history)
            }
            _ = try await restartedCoordinator.restoreLastOrStartSession()

            let restoredMessages = restartedWorkspaceVM.activeOutputViewModel.messages
            #expect(restoredMessages.count == 4)
            #expect(restoredMessages[0].text == Self.firstUserPrompt)
            #expect(restoredMessages[1].text == Self.expectedResponseTurn1)
            #expect(restoredMessages[2].text == Self.secondUserPrompt)
            #expect(restoredMessages[3].text == Self.expectedResponseTurn2)
        }
    }
}
