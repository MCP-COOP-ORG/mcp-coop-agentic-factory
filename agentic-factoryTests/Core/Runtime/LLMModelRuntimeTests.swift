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

@Suite("Cognitive Model Modules ([THK]/[DEC]/[EXC]), Catalog, SSE & Fallback SDD Tests (AC-1..AC-8)", .serialized)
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
    private static let customOrchestratorSystemPrompt = "Custom system prompt for testing orchestrator behavior"
    private static let sessionATitle = "Session A"
    private static let sessionBTitle = "Session B"
    private static let sessionAUnsentDraft = "Unsent draft in Session A"
    private static let quotaExhaustedStatusCode = 429
    private static let quotaExhaustedMessage = "Tokens exhausted"
    private static let manifestPersistenceDelayMilliseconds = 50
    private static let fixedModelTimestamp = Date(timeIntervalSince1970: 1_700_000_000)

    /// Изолированный тестовый харнес координатора рантайма (`100% DRY`, `Zero Boilerplate` в интеграционных тестах).
    @MainActor
    private struct IsolatedCoordinatorHarness {
        let profileStore: AppProfileStore
        let catalogStore: ModelCatalogStore
        let agentCatalogStore: AgentCatalogStore
        let keychainStore: InMemoryKeychainStore
        let mockClient: MockLLMStreamingClient
        let sessionStore: JSONLSessionEventStore
        let scratchRootURL: URL
        let projectsRootURL: URL
        let defaultSceneStateFileURL: URL
        let coordinator: WorkspaceRuntimeCoordinator

        func makeRestartedCoordinator() -> WorkspaceRuntimeCoordinator {
            let restartedKernel = AgentKernel(
                scratchProvider: ScratchWorkspaceProvider(baseSupportDirectoryURL: scratchRootURL),
                sessionStore: sessionStore,
                projectConfigStore: ProjectConfigStore(projectsRootURL: projectsRootURL)
            )
            return WorkspaceRuntimeCoordinator(
                kernel: restartedKernel,
                profileStore: profileStore,
                modelCatalogStore: catalogStore,
                agentCatalogStore: agentCatalogStore,
                keychainStore: keychainStore,
                llmClient: mockClient,
                defaultSceneStateFileURL: defaultSceneStateFileURL
            )
        }
    }

    @MainActor
    private static func withIsolatedCoordinatorHarness(
        _ body: @MainActor (IsolatedCoordinatorHarness) async throws -> Void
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
            let mockClient = MockLLMStreamingClient()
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
            let harness = IsolatedCoordinatorHarness(
                profileStore: profileStore,
                catalogStore: catalogStore,
                agentCatalogStore: agentCatalogStore,
                keychainStore: keychainStore,
                mockClient: mockClient,
                sessionStore: sessionStore,
                scratchRootURL: scratchRootURL,
                projectsRootURL: projectsRootURL,
                defaultSceneStateFileURL: defaultSceneStateFileURL,
                coordinator: coordinator
            )
            try await body(harness)
        }
    }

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
            isDefault: false,
            createdAt: Self.fixedModelTimestamp,
            updatedAt: Self.fixedModelTimestamp
        )
        let secondModel = LLMModelDescriptor(
            title: Self.fallbackTitle,
            provider: Self.anthropicProvider,
            modelIdentifier: Self.fallbackModelID,
            recommendedTag: .decision,
            isDefault: true,
            createdAt: Self.fixedModelTimestamp,
            updatedAt: Self.fixedModelTimestamp
        )

        var config = LLMModelCatalogConfiguration()
        config.upsertModel(firstModel)
        // Первая добавленная модель автоматически становится Default
        #expect(config.defaultModel?.id == firstModel.id)

        config.upsertModel(secondModel)
        // Вторая модель с isDefault = true перехватывает флаг единственной Default-модели
        #expect(config.defaultModel?.id == secondModel.id)
        #expect(config.models.filter(\.isDefault).count == 1)

        // Включаем обе модели в цепочку модуля [THK] для [MA] (у модуля [THK] уже есть профильная firstModel, secondModel добавляется следом)
        config.setModelEnabled(true, modelID: firstModel.id, for: .mainAgent, module: .thinking)
        config.setModelEnabled(true, modelID: secondModel.id, for: .mainAgent, module: .thinking)

        try catalogStore.saveCatalogConfiguration(config)
        try keychainStore.saveAPIKey(Self.primaryAPIKey, forModelID: firstModel.id)
        try keychainStore.saveAPIKey(Self.fallbackAPIKey, forModelID: secondModel.id)

        let reloadedConfig = try catalogStore.loadCatalogConfiguration()
        #expect(reloadedConfig == config)
        #expect(reloadedConfig.resolvedActiveChain(for: .mainAgent, module: .thinking).map(\.id) == [firstModel.id, secondModel.id])
        // Для модуля [DEC] активна её собственная профильная модель secondModel
        #expect(reloadedConfig.resolvedActiveChain(for: .mainAgent, module: .decision).map(\.id) == [secondModel.id])
        // Для модуля [EXC] (у которого нет своих профильных моделей) по фоллбэку активна Default-модель secondModel
        #expect(reloadedConfig.resolvedActiveChain(for: .mainAgent, module: .execution).map(\.id) == [secondModel.id])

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
            recommendedTag: .decision,
            isDefault: false
        )

        var config = LLMModelCatalogConfiguration()
        config.upsertModel(primary)
        config.upsertModel(secondary)
        viewModel.applyModelCatalogConfiguration(config)

        // Когда явная цепочка ещё не менялась (nil), модуль [THK] отображает свою профильную модель primary с Models (1) и включённым тумблером (ON — AC-1, AC-10)
        let defaultAppliedTiles = viewModel.activeSession.tileListState(for: .pipeline, kind: .models).items
        #expect(defaultAppliedTiles[0].title == Self.primaryTitle)
        #expect(defaultAppliedTiles[0].tags.first?.count == 1)
        #expect(viewModel.isModelEnabledInModule(primary.id, module: .thinking) == true)
        #expect(viewModel.isModelEnabledInModule(secondary.id, module: .thinking) == false)

        // Выключение тумблера Default-модели записывает явный пустой список [] -> Not Connected и Models (0) без скрытого фолбэка (AC-1)
        viewModel.toggleModelInModule(modelID: primary.id, isEnabled: false, module: .thinking)
        #expect(viewModel.isModelEnabledInModule(primary.id, module: .thinking) == false)
        let disabledTiles = viewModel.activeSession.tileListState(for: .pipeline, kind: .models).items
        #expect(disabledTiles[0].title == AppStrings.workspaceModelNotConnectedTitle)
        #expect(disabledTiles[0].tags.first?.count == 0)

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

        // 1. Первая загрузка автоматически инициализирует декларативный отряд ([MA] + резидентные [SA-1..3]) и сохраняет agents.json на диск (AC-1, AC-2, AC-3)
        let harnessProvider = DefaultSystemHarnessProvider.shared
        let expectedSquadCount = harnessProvider.declaredSquadAgents.count
        let expectedMainCommands = harnessProvider.roleSpec(for: .mainAgent).enabledCommandKinds.map(\.rawValue)

        let initialConfig = try catalogStore.loadCatalogConfiguration()
        #expect(FileManager.default.fileExists(atPath: configFileURL.path))
        #expect(initialConfig.schemaVersion == AgentManifestDescriptor.defaultSchemaVersion)
        #expect(initialConfig.agents.count == expectedSquadCount)

        let mainAgent = initialConfig.agents[0]
        #expect(mainAgent.actorTag == .mainAgent)
        #expect(mainAgent.name == AgentActorTag.defaultMainAgentRoleTitle)
        #expect(mainAgent.description == AgentManifestDescriptor.defaultOrchestratorDescription)
        #expect(mainAgent.systemPrompt == AgentManifestDescriptor.defaultOrchestratorSystemPrompt)
        #expect(mainAgent.capabilities.streamingSupported == true)
        #expect(mainAgent.capabilities.subagentSpawningSupported == true)
        #expect(mainAgent.capabilities.harnessMutationSupported == true)
        #expect(mainAgent.capabilities.sandboxExecutionSupported == true)
        #expect(mainAgent.boundSkills.isEmpty)
        #expect(mainAgent.boundMCPServers.isEmpty)
        #expect(mainAgent.boundHooks.isEmpty)
        #expect(mainAgent.harnessCommands.map(\.id) == expectedMainCommands)

        // Проверяем права 0o700 на родительскую директорию config (Zero Magic Tokens)
        let dirAttributes = try FileManager.default.attributesOfItem(atPath: configDirURL.path)
        let dirPermissions = (dirAttributes[.posixPermissions] as? NSNumber)?.intValue ?? 0
        #expect((dirPermissions & SandboxTestSupport.permissionMask) == SandboxTokens.ownerOnlyDirectoryPermissions)

        // 2. Модификация и сохранение кастомного systemPrompt и схемы команд с проверкой Round-Trip
        var updatedConfig = initialConfig
        var updatedMainAgent = mainAgent
        updatedMainAgent.systemPrompt = Self.customOrchestratorSystemPrompt
        updatedMainAgent.harnessCommands = [
            AgentHarnessCommandDescriptor(
                id: AgentHarnessCommandKind.spawnSubagent.rawValue,
                summary: AgentHarnessCommandKind.spawnSubagent.defaultSummary
            )
        ]
        updatedConfig.upsertAgent(updatedMainAgent)

        try catalogStore.saveCatalogConfiguration(updatedConfig)

        // Создаём новый экземпляр store для имитации перезапуска приложения
        let reloadedStore = AgentCatalogStore(homeDirectoryURL: tempHomeURL)
        let reloadedConfig = try reloadedStore.loadCatalogConfiguration()
        #expect(reloadedConfig.agents.count == expectedSquadCount)
        let reloadedMainAgent = reloadedConfig.manifest(for: .mainAgent)
        #expect(reloadedMainAgent.systemPrompt == Self.customOrchestratorSystemPrompt)
        #expect(reloadedMainAgent.name == AgentActorTag.defaultMainAgentRoleTitle)
        #expect(reloadedMainAgent.harnessCommands.count == 1)
        #expect(reloadedMainAgent.harnessCommands.first?.id == AgentHarnessCommandKind.spawnSubagent.rawValue)
    }

    @Test("AC-5, AC-6, AC-7, AC-8: WorkspaceRuntimeCoordinator streams via [THK], falls back on 429 error, persists response in JSONL, and replays multi-turn conversation")
    @MainActor
    func coordinatorStreamsFallbackAndPersistsMultiTurnHistory() async throws {
        try await Self.withIsolatedCoordinatorHarness { harness in
            let coordinator = harness.coordinator
            let mockClient = harness.mockClient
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
                throw LLMRuntimeError.rateLimitedOrQuotaExhausted(
                    statusCode: Self.quotaExhaustedStatusCode,
                    message: Self.quotaExhaustedMessage
                )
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
            let expectedSystemPrompt = HarnessSystemPromptBuilder().build(
                manifest: .defaultManifest(for: .mainAgent),
                harnessCatalog: .empty,
                disabledHarnessIDs: [],
                includeToolGuidelines: true
            ).systemPrompt
            #expect(mockClient.recordedRequests.first?.systemPrompt == expectedSystemPrompt)
            #expect(lastRequest?.systemPrompt == expectedSystemPrompt)

            // Имитируем перезапуск приложения: новый координатор + новая WorkspaceViewModel полностью восстанавливают весь диалог (4 сообщения) из JSONL (AC-7)
            let restartedCoordinator = harness.makeRestartedCoordinator()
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

    @Test("AC-1..AC-6: Isolates and persists Workspace & Inspector state per conversation across chat switches and app restart")
    @MainActor
    func perConversationWorkspaceAndInspectorPersistenceAcrossSwitchesAndRestart() async throws {
        try await Self.withIsolatedCoordinatorHarness { harness in
            let coordinator = harness.coordinator
            let workspaceVM = WorkspaceViewModel()
            let inspectorVM = InspectorViewModel()

            coordinator.onModelCatalogDidChange = { config in
                workspaceVM.applyModelCatalogConfiguration(config)
            }
            coordinator.onSessionSceneStateLoaded = { workspaceSnapshot, inspectorSnapshot in
                workspaceVM.applyWorkspaceSnapshot(workspaceSnapshot)
                inspectorVM.applyInspectorSnapshot(inspectorSnapshot)
            }
            coordinator.onSessionLogsReplaced = { records in
                inspectorVM.logsViewModel.replaceWithRuntimeRecords(records)
            }
            workspaceVM.onToggleModelInModule = { actorTag, module, modelID, isEnabled in
                coordinator.setModelEnabled(isEnabled, modelID: modelID, for: actorTag, module: module)
            }
            workspaceVM.onWorkspaceStateDidChange = { snapshot in
                coordinator.saveActiveSessionWorkspaceSnapshot(snapshot)
            }
            inspectorVM.onInspectorStateDidChange = { snapshot in
                coordinator.saveActiveSessionInspectorSnapshot(snapshot)
            }

            let defaultModel = LLMModelDescriptor(
                title: Self.primaryTitle,
                provider: Self.openRouterProvider,
                modelIdentifier: Self.primaryModelID,
                recommendedTag: .thinking,
                isDefault: true
            )
            coordinator.saveModel(defaultModel, apiKey: Self.primaryAPIKey)

            // 1. Запускаем Чат А и кастомизируем в нём Workspace и Inspector (без отправки промпта!)
            let sessionAAuthority = try await coordinator.startNewSession(title: Self.sessionATitle)
            #expect(workspaceVM.isModelEnabledInModule(defaultModel.id, module: .thinking) == true)

            workspaceVM.selectTab(.harness)
            workspaceVM.activePromptComposerViewModel.promptText = Self.sessionAUnsentDraft
            workspaceVM.toggleModelInModule(modelID: defaultModel.id, isEnabled: false, module: .thinking)

            inspectorVM.selectTab(.changes)
            inspectorVM.changesViewModel.selectCriterion(.modified)
            inspectorVM.changesViewModel.toggleDirectory(AgentChangeSampleCatalog.changesViewsDirectory)

            // Даём фоновым Task обновления manifest.json завершиться
            try await Task.sleep(for: .milliseconds(Self.manifestPersistenceDelayMilliseconds))

            // Проверяем, что в Чате А модель в [THK] честно выключена (Models (0) / Not Connected)
            let sessionAThkTile = workspaceVM.activeSession.tileListState(for: .pipeline, kind: .models).items[0]
            #expect(sessionAThkTile.title == AppStrings.workspaceModelNotConnectedTitle)
            #expect(sessionAThkTile.tags.first?.count == 0)

            // 2. Создаём новый Чат Б: его Workspace и Inspector должны сброситься к чистым дефолтам с включённой Default-моделью!
            let sessionBAuthority = try await coordinator.startNewSession(title: Self.sessionBTitle)
            #expect(sessionBAuthority.sessionID != sessionAAuthority.sessionID)
            #expect(workspaceVM.selectedTab == .pipeline)
            #expect(workspaceVM.activePromptComposerViewModel.promptText.isEmpty)
            #expect(workspaceVM.isModelEnabledInModule(defaultModel.id, module: .thinking) == true)
            let sessionBThkTile = workspaceVM.activeSession.tileListState(for: .pipeline, kind: .models).items[0]
            #expect(sessionBThkTile.title == Self.primaryTitle)
            #expect(sessionBThkTile.tags.first?.count == 1)
            #expect(inspectorVM.selectedTab == .logs)
            #expect(inspectorVM.changesViewModel.isResetSelected)

            // 3. Переключаемся обратно на Чат А (он не должен был удалиться авто-очисткой пустых Scratch-сессий, т.к. содержит слепок состояния — AC-6)
            _ = try await coordinator.switchToSession(sessionID: sessionAAuthority.sessionID)
            #expect(workspaceVM.selectedTab == .harness)
            #expect(workspaceVM.activePromptComposerViewModel.promptText == Self.sessionAUnsentDraft)
            #expect(workspaceVM.isModelEnabledInModule(defaultModel.id, module: .thinking) == false)
            let restoredSessionAThkTile = workspaceVM.activeSession.tileListState(for: .pipeline, kind: .models).items[0]
            #expect(restoredSessionAThkTile.title == AppStrings.workspaceModelNotConnectedTitle)
            #expect(restoredSessionAThkTile.tags.first?.count == 0)
            #expect(inspectorVM.selectedTab == .changes)
            #expect(inspectorVM.changesViewModel.activeCriterion == .modified)
            #expect(!inspectorVM.changesViewModel.isDirectoryExpanded(AgentChangeSampleCatalog.changesViewsDirectory))

            // 4. Имитируем полный перезапуск приложения: новый координатор + новые ViewModel восстанавливают Чат А со всем состоянием (AC-6)
            let restartedCoordinator = harness.makeRestartedCoordinator()
            let restartedWorkspaceVM = WorkspaceViewModel()
            let restartedInspectorVM = InspectorViewModel()
            restartedCoordinator.onModelCatalogDidChange = { config in
                restartedWorkspaceVM.applyModelCatalogConfiguration(config)
            }
            restartedCoordinator.onSessionSceneStateLoaded = { wsSnapshot, inspSnapshot in
                restartedWorkspaceVM.applyWorkspaceSnapshot(wsSnapshot)
                restartedInspectorVM.applyInspectorSnapshot(inspSnapshot)
            }
            restartedCoordinator.onSessionLogsReplaced = { records in
                restartedInspectorVM.logsViewModel.replaceWithRuntimeRecords(records)
            }

            await restartedCoordinator.bootstrapInitialCatalogAndSession()
            #expect(restartedCoordinator.activeSessionID == sessionAAuthority.sessionID)
            #expect(restartedWorkspaceVM.selectedTab == .harness)
            #expect(restartedWorkspaceVM.activePromptComposerViewModel.promptText == Self.sessionAUnsentDraft)
            #expect(restartedWorkspaceVM.isModelEnabledInModule(defaultModel.id, module: .thinking) == false)
            #expect(restartedInspectorVM.selectedTab == .changes)
            #expect(restartedInspectorVM.changesViewModel.activeCriterion == .modified)
            #expect(!restartedInspectorVM.changesViewModel.isDirectoryExpanded(AgentChangeSampleCatalog.changesViewsDirectory))
            #expect(!restartedInspectorVM.logsViewModel.entries.isEmpty)
        }
    }

    @Test("AC-10, AC-11, AC-12: Profile tag priority over Default, popover enabled-first sorting, and model editing preserving Keychain API key")
    @MainActor
    func profileTagPriorityPopoverSortingAndModelEditingPreservesKey() async throws {
        try await Self.withIsolatedCoordinatorHarness { harness in
            let coordinator = harness.coordinator
            let keychainStore = harness.keychainStore

            // 1. Создаём 3 модели:
            // - thk1: recommendedTag: .thinking, isDefault: true
            // - thk2: recommendedTag: .thinking, isDefault: false
            // - dec1: recommendedTag: .decision, isDefault: false
            // У модуля .execution собственных профильных моделей нет
            let thk1 = LLMModelDescriptor(
                title: "Thinking Primary",
                provider: Self.openRouterProvider,
                modelIdentifier: "openai/o3-mini",
                recommendedTag: .thinking,
                isDefault: true
            )
            let thk2 = LLMModelDescriptor(
                title: "Thinking Secondary",
                provider: Self.anthropicProvider,
                modelIdentifier: "anthropic/claude-3-7-sonnet",
                recommendedTag: .thinking,
                isDefault: false
            )
            let dec1 = LLMModelDescriptor(
                title: "Decision Architect",
                provider: Self.openRouterProvider,
                modelIdentifier: "typesafe/jev-large",
                recommendedTag: .decision,
                isDefault: false
            )

            let thk1Key = "key-thk-1"
            let thk2Key = "key-thk-2"
            let dec1Key = "key-dec-1"

            coordinator.saveModel(thk1, apiKey: thk1Key)
            coordinator.saveModel(thk2, apiKey: thk2Key)
            coordinator.saveModel(dec1, apiKey: dec1Key)

            let config = coordinator.modelCatalogConfiguration

            // AC-10: Проверка profileModels и hasProfileModels
            #expect(config.profileModels(for: .thinking).map(\.id) == [thk1.id, thk2.id])
            #expect(config.hasProfileModels(for: .thinking))
            #expect(config.profileModels(for: .decision).map(\.id) == [dec1.id])
            #expect(config.hasProfileModels(for: .decision))
            #expect(config.profileModels(for: .execution).isEmpty)
            #expect(!config.hasProfileModels(for: .execution))

            // AC-10: defaultAutomaticModelIDs
            // Модуль .thinking автоматически включает обе профильные модели в фолбэк-цепочку
            #expect(config.defaultAutomaticModelIDs(for: .thinking) == [thk1.id, thk2.id])
            #expect(config.resolvedActiveChain(for: .mainAgent, module: .thinking).map(\.id) == [thk1.id, thk2.id])

            // Модуль .decision автоматически включает свою профильную модель
            #expect(config.defaultAutomaticModelIDs(for: .decision) == [dec1.id])
            #expect(config.resolvedActiveChain(for: .mainAgent, module: .decision).map(\.id) == [dec1.id])

            // Модуль .execution не имеет профильных моделей, поэтому использует fallback на Default-модель (thk1)
            #expect(config.defaultAutomaticModelIDs(for: .execution) == [thk1.id])
            #expect(config.resolvedActiveChain(for: .mainAgent, module: .execution).map(\.id) == [thk1.id])

            // AC-10: shouldDisplayDefaultBadge
            // В общем каталоге (module == nil) бейдж Default показывается только для thk1
            #expect(config.shouldDisplayDefaultBadge(for: thk1, inModule: nil))
            #expect(!config.shouldDisplayDefaultBadge(for: thk2, inModule: nil))
            #expect(!config.shouldDisplayDefaultBadge(for: dec1, inModule: nil))

            // В поповере .thinking бейдж Default скрыт (т.к. у модуля есть профильные модели)
            #expect(!config.shouldDisplayDefaultBadge(for: thk1, inModule: .thinking))

            // В поповере .execution бейдж Default отображается для thk1 (т.к. у .execution нет профильных моделей)
            #expect(config.shouldDisplayDefaultBadge(for: thk1, inModule: .execution))

            // AC-11: Сортировка sortedModelsForModulePopover
            // Для .thinking:
            // Сначала идут активные: [thk1, thk2]
            // Неактивных профильных нет
            // Затем остальные неактивные: [dec1]
            let thkPopoverSorted = config.sortedModelsForModulePopover(for: .mainAgent, module: .thinking)
            #expect(thkPopoverSorted.map(\.id) == [thk1.id, thk2.id, dec1.id])

            // Теперь выключим thk1 из .thinking:
            coordinator.setModelEnabled(false, modelID: thk1.id, for: .mainAgent, module: .thinking)
            let configAfterDisable = coordinator.modelCatalogConfiguration

            // В поповере .thinking:
            // 1. Активные: [thk2]
            // 2. Неактивные профильные: [thk1] (т.к. recommendedTag == .thinking)
            // 3. Остальные неактивные: [dec1]
            let thkSortedAfterDisable = configAfterDisable.sortedModelsForModulePopover(for: .mainAgent, module: .thinking)
            #expect(thkSortedAfterDisable.map(\.id) == [thk2.id, thk1.id, dec1.id])

            // AC-12: Редактирование модели с сохранением API-ключа в Keychain
            // Редактируем thk1: меняем title и переводим recommendedTag в .execution, apiKey передаём пустым ("")
            var editedThk1 = thk1
            editedThk1.title = "Execution Leader (Edited)"
            editedThk1.recommendedTag = .execution

            coordinator.saveModel(editedThk1, apiKey: "")

            let configAfterEdit = coordinator.modelCatalogConfiguration
            let updatedThk1 = configAfterEdit.models.first(where: { $0.id == thk1.id })
            #expect(updatedThk1?.title == "Execution Leader (Edited)")
            #expect(updatedThk1?.recommendedTag == .execution)

            // API-ключ в Keychain не перезаписался пустой строкой, а сохранился исходный thk1Key
            #expect((try? keychainStore.loadAPIKey(forModelID: thk1.id)) == thk1Key)

            // Модуль .execution теперь имеет собственную профильную модель (thk1),
            // поэтому resolvedActiveChain для .execution возвращает [thk1.id]
            #expect(configAfterEdit.hasProfileModels(for: .execution))
            #expect(configAfterEdit.profileModels(for: .execution).map(\.id) == [thk1.id])
            #expect(configAfterEdit.resolvedActiveChain(for: .mainAgent, module: .execution).map(\.id) == [thk1.id])
        }
    }

    @Test("con-runtime-decisions-api AC-2: Strict [DEC] slot isolation prevents generative Default model from leaking into .decision when no .decision model is registered")
    @MainActor
    func decisionSlotNeverInheritsGenerativeDefaultModel() async throws {
        try await Self.withIsolatedCoordinatorHarness { harness in
            let coordinator = harness.coordinator

            let defaultThinkingModel = LLMModelDescriptor(
                title: "Generative Default Model",
                provider: Self.openRouterProvider,
                modelIdentifier: "anthropic/claude-sonnet-4",
                recommendedTag: .thinking,
                isDefault: true
            )
            coordinator.saveModel(defaultThinkingModel, apiKey: "key-default-thk")

            let configWithoutDec = coordinator.modelCatalogConfiguration

            // Генеративные модули [THK] и [EXC] получают Default-модель, а негенеративный [DEC] остаётся строго пустым (Models (0))
            #expect(configWithoutDec.defaultAutomaticModelIDs(for: .thinking) == [defaultThinkingModel.id])
            #expect(configWithoutDec.defaultAutomaticModelIDs(for: .execution) == [defaultThinkingModel.id])
            #expect(configWithoutDec.defaultAutomaticModelIDs(for: .decision).isEmpty)
            #expect(configWithoutDec.resolvedActiveChain(for: .mainAgent, module: .decision).isEmpty)
            #expect(!configWithoutDec.shouldDisplayDefaultBadge(for: defaultThinkingModel, inModule: .decision))
            #expect(configWithoutDec.shouldDisplayDefaultBadge(for: defaultThinkingModel, inModule: .execution))

            // После добавления профильной модели Decisions API слот [DEC] активирует именно её
            let nativeDecisionModel = LLMModelDescriptor(
                title: "Gemini Decision 1",
                provider: "Google",
                modelIdentifier: "gemini-decision-1",
                recommendedTag: .decision,
                isDefault: false
            )
            coordinator.saveModel(nativeDecisionModel, apiKey: "AIzaSy-test-dec")

            let configWithDec = coordinator.modelCatalogConfiguration
            #expect(configWithDec.defaultAutomaticModelIDs(for: .decision) == [nativeDecisionModel.id])
            #expect(configWithDec.resolvedActiveChain(for: .mainAgent, module: .decision).map(\.id) == [nativeDecisionModel.id])
        }
    }
}
