//
//  WorkspaceRuntimeCoordinator.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Kernel
//  Реактивный @MainActor координатор между актором AgentKernel, сервисом каталога SessionCatalogService, шиной AgentEventBus и представлением рабочей сцены без прямой зависимости Core от Features (AC-8, AC-9, AC-10 / Clean Architecture / DIP / @Observable)
//  Навигация для ИИ (Related Files):
//  - Конечный автомат рантайма сессии -> Core/Runtime/Kernel/AgentKernel.swift
//  - Каталог проектов, манифестов и JSONL Replay -> Core/Runtime/Catalog/SessionCatalogService.swift
//

import Foundation
import Observation

/// Реактивный координатор уровня `@MainActor`, связывающий оффлайн-ядро `AgentKernel` и шину `AgentEventBus`
/// с UI-слоем (`Workspace`, `Sidebar`, `Inspector -> Logs`) через чистые доменные колбэки (`AC-10`).
/// Строго соблюдает границы слоёв (`Core` не зависит от `Features`):
/// принимает замыкание `onLogRecordEmitted` для прямой доставки записей `AgentRuntimeLogRecord` в `AgentLogsViewModel`.
@Observable
@MainActor
public final class WorkspaceRuntimeCoordinator {
    private static let telemetrySinkIDPrefix = "runtime.coordinator.telemetry."

    public let kernel: AgentKernel
    public var catalogService: SessionCatalogService { kernel.catalogService }
    private let profileStore: any AppProfileStoring
    private let modelCatalogStore: any LLMModelCatalogStoring
    private let agentCatalogStore: any AgentCatalogStoring
    private let keychainStore: any LLMKeychainStoring
    private let llmClient: any LLMStreamingClientProtocol
    private let toolDispatcher: any AgentToolDispatching
    private let promptBuilder: HarnessSystemPromptBuilder
    private let changesScanner: any WorkspaceChangesScanning
    private let diffProvider: any WorkspaceFileDiffProviding
    private let revertService: any WorkspaceChangesReverting
    private let harnessScanner: any WorkspaceHarnessScanning
    private let contextGraphScanner: any WorkspaceContextGraphScanning
    private let homeDirectoryURL: URL
    private let defaultSceneStateFileURL: URL
    private let telemetrySinkID: String

    /// Текущий активный паспорт полномочий рабочей области (`Scratch 0o700` или `Project Folder`).
    public private(set) var activeAuthority: WorkspaceAuthority?

    /// Идентификатор текущей активной сессии разговора.
    public var activeSessionID: UUID? {
        activeAuthority?.sessionID
    }

    /// Зарегистрированные проекты из `~/.mcp-coop/config/projects/`.
    public private(set) var projects: [ProjectResourceConfig] = []

    /// Манифесты всех сессий из `~/.mcp-coop/sessions/`.
    public private(set) var sessionManifests: [AgentSessionManifest] = []

    /// Текущая конфигурация каталога моделей LLM и цепочек фолбэка (`~/.mcp-coop/config/models.json` — `AC-2`).
    public private(set) var modelCatalogConfiguration = LLMModelCatalogConfiguration()

    /// Текущая конфигурация каталога манифестов агентов (`~/.mcp-coop/config/agents.json` — `AC-2`, `AC-3`).
    public private(set) var agentCatalogConfiguration = AgentCatalogConfiguration.defaultOrchestratorConfiguration()

    /// Актуальный слепок обнаруженного каталога харнеса (`Global` + `Local` — `AC-1..AC-8`).
    public private(set) var activeHarnessCatalog: HarnessCatalogSnapshot = .empty

    /// Актуальный слепок графа контекста в оперативной памяти (`In-Memory Context Graph + AST` — `AC-1..AC-9`).
    public private(set) var activeContextGraph: ContextGraphSnapshot = .empty

    /// Дефолтное состояние сцены (`Workspace` + `Inspector`), сохранённое на диске для восстановления кликов даже без активного чата (`AC-6`).
    public private(set) var defaultSceneStateConfiguration = PersistedSceneStateConfiguration()

    /// Накопленные за время жизни координатора записи логов рантайма.
    public private(set) var emittedLogRecords: [AgentRuntimeLogRecord] = []

    /// Актуальный список изменённых файлов активной сессии для вкладки `Inspector -> Changes` (`AC-1`, `AC-4`, `AC-6`).
    public private(set) var activeSessionChangedFiles: [AgentChangedFileItem] = []

    /// Актуальный список незапушенных локальных коммитов активной сессии для нижней секции `Inspector -> Changes` (`AC-9`, `AC-10`).
    public private(set) var activeSessionUnpushedCommits: [AgentUnpushedCommitItem] = []

    /// Актуальный список артефактов активной сессии для вкладки `Inspector -> Artifacts` (`AC-1 .. AC-8`).
    public private(set) var activeSessionArtifacts: [AgentArtifactItem] = []

    /// Последние решения цепочки хуков (`SessionStart` / `UserPromptSubmit`).
    public private(set) var lastHookDecisions: [AgentHookDecision] = []

    /// Колбэк доставки новой записи лога рантайма в UI инспектора (`Inspector -> Logs`).
    public var onLogRecordEmitted: ((AgentRuntimeLogRecord) -> Void)?

    /// Колбэк доставки реконструированной истории сообщений по каждому агенту при переключении или восстановлении сессии (`AC-5`, `AC-7`).
    public var onConversationHistoryLoaded: (([AgentActorTag: [ConversationMessage]]) -> Void)?

    /// Колбэк полной замены списка логов инспектора при переключении сессии (`AC-4`, `AC-5`, `AC-7`).
    public var onSessionLogsReplaced: (([AgentRuntimeLogRecord]) -> Void)?

    /// Колбэк полной замены списка изменённых файлов во вкладке `Inspector -> Changes` (`AC-1`, `AC-4`, `AC-6`).
    public var onSessionChangesReplaced: (([AgentChangedFileItem]) -> Void)?

    /// Колбэк синхронизации списка незапушенных коммитов в нижней секции вкладки `Inspector -> Changes` (`AC-9`, `AC-10`).
    public var onSessionUnpushedCommitsReplaced: (([AgentUnpushedCommitItem]) -> Void)?

    /// Колбэк обновления индикатора выполнения `git push` во вкладке `Inspector -> Changes`.
    public var onGitPushStateChanged: ((Bool) -> Void)?

    /// Колбэк полной замены списка артефактов во вкладке `Inspector -> Artifacts` (`AC-1`, `AC-6`, `AC-7`, `AC-8`).
    public var onSessionArtifactsReplaced: (([AgentArtifactItem]) -> Void)?

    /// Колбэк синхронизации активного паспорта `WorkspaceAuthority` и списка проектов с селектором ветки и `Worktree` над `PromptComposerView` (`AC-2`, `AC-3`).
    public var onActiveAuthorityDidChange: ((WorkspaceAuthority?, [ProjectResourceConfig]) -> Void)?

    /// Колбэк восстановления персистентных слепков состояния `Workspace` и `Inspector` выбранного чата (`AC-3`, `AC-4`, `AC-5`, `AC-6`).
    public var onSessionSceneStateLoaded: ((SessionWorkspaceSnapshot?, SessionInspectorSnapshot?) -> Void)?

    /// Колбэк синхронизации каталога проектов, манифестов сессий и `activeSessionID` с `SidebarViewModel`.
    public var onSidebarCatalogDidChange: (([ProjectResourceConfig], [AgentSessionManifest], UUID?) -> Void)?

    /// Колбэк синхронизации конфигурации каталога моделей и цепочек модулей с `WorkspaceViewModel` (`AC-1..AC-4`).
    public var onModelCatalogDidChange: ((LLMModelCatalogConfiguration) -> Void)?

    /// Колбэк синхронизации каталога агентов с представлением рабочей области (`AC-3`).
    public var onAgentCatalogDidChange: ((AgentCatalogConfiguration) -> Void)?

    /// Колбэк синхронизации обнаруженного каталога харнеса (`Global` + `Local`) с `WorkspaceViewModel` (`AC-1..AC-8`).
    public var onHarnessCatalogDidChange: ((HarnessCatalogSnapshot) -> Void)?

    /// Колбэк синхронизации графа контекста (`ContextGraphSnapshot`) с `WorkspaceViewModel` (`AC-1..AC-9`).
    public var onContextGraphDidChange: ((ContextGraphSnapshot) -> Void)?

    /// Колбэк изменения статуса потоковой генерации ответа для агента (`actorTag`, `isStreaming`, `failureStatus` — `AC-8`).
    public var onStreamingStateChanged: ((AgentActorTag, Bool, InfoTileStatus?) -> Void)?

    /// Колбэк доставки очередного потокового SSE-фрагмента текста ответа (`actorTag`, `chunk` — `AC-5`).
    public var onStreamingChunkEmitted: ((AgentActorTag, String) -> Void)?

    /// Колбэк сброса незавершённого потокового сообщения при переключении на следующую фолбэк-модель (`AC-6`).
    public var onStreamingPartialReset: ((AgentActorTag) -> Void)?

    /// Колбэк завершения потоковой генерации (`actorTag`, `errorMessage` — `nil` при успехе или текст ошибки при отказе всех моделей — `AC-5`, `AC-8`).
    public var onStreamingFinished: ((AgentActorTag, String?) -> Void)?

    /// Колбэк уведомления о начале выполнения атомарного шага агента (инструмент, размышление) для UI (AC-4, AC-6).
    public var onAgentStepStarted: ((AgentActorTag, ConversationAgentStepItem) -> Void)?

    /// Колбэк уведомления о завершении выполнения атомарного шага агента для UI (AC-4, AC-6).
    public var onAgentStepCompleted: ((AgentActorTag, ConversationAgentStepItem) -> Void)?

    /// Колбэк уведомления об исполнении внешнего скриптового хука для интерактивной шкалы диалога (AC-4).
    public var onExternalHookExecuted: ((AgentActorTag, ConversationAgentStepItem) -> Void)?

    /// Колбэк синхронизации персистентного `eventID` только что записанного пользовательского промпта с UI (AC-3).
    public var onUserPromptRecorded: ((AgentActorTag, UUID) -> Void)?

    private var processedEventIDs: Set<UUID> = []
    private var emittedSecurityWarningsBySession: [UUID: Set<WorkspaceChangeSecurityWarning>] = [:]
    private var emittedArtifactWarningsBySession: [UUID: Set<AgentArtifactSecurityWarning>] = [:]
    private var revertedPathsBySession: [UUID: Set<String>] = [:]
    private var pendingWorkspaceSnapshotBySession: [UUID: SessionWorkspaceSnapshot] = [:]
    private var pendingInspectorSnapshotBySession: [UUID: SessionInspectorSnapshot] = [:]
    private var manifestPersistenceTask: Task<Void, Never>?

    public init(
        kernel: AgentKernel = AgentKernel(),
        profileStore: (any AppProfileStoring)? = nil,
        modelCatalogStore: any LLMModelCatalogStoring = ModelCatalogStore(),
        agentCatalogStore: any AgentCatalogStoring = AgentCatalogStore(),
        keychainStore: any LLMKeychainStoring = MacOSKeychainService(),
        llmClient: any LLMStreamingClientProtocol = URLSessionLLMStreamingClient(),
        toolDispatcher: any AgentToolDispatching = AgentToolDispatcher(),
        promptBuilder: HarnessSystemPromptBuilder = HarnessSystemPromptBuilder(),
        changesScanner: any WorkspaceChangesScanning = WorkspaceChangesScanner(),
        diffProvider: any WorkspaceFileDiffProviding = WorkspaceFileDiffProvider(),
        revertService: any WorkspaceChangesReverting = WorkspaceChangesRevertService(),
        harnessScanner: any WorkspaceHarnessScanning = WorkspaceHarnessScanner(),
        contextGraphScanner: any WorkspaceContextGraphScanning = WorkspaceContextGraphScanner(),
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser,
        defaultSceneStateFileURL: URL = SandboxTokens.defaultSceneStateConfigFileURL(),
        onLogRecordEmitted: ((AgentRuntimeLogRecord) -> Void)? = nil
    ) {
        self.kernel = kernel
        self.profileStore = profileStore ?? AppProfileStore.shared
        self.modelCatalogStore = modelCatalogStore
        self.agentCatalogStore = agentCatalogStore
        self.keychainStore = keychainStore
        self.llmClient = llmClient
        self.toolDispatcher = toolDispatcher
        self.promptBuilder = promptBuilder
        self.changesScanner = changesScanner
        self.diffProvider = diffProvider
        self.revertService = revertService
        self.harnessScanner = harnessScanner
        self.contextGraphScanner = contextGraphScanner
        self.homeDirectoryURL = homeDirectoryURL
        self.defaultSceneStateFileURL = defaultSceneStateFileURL
        self.modelCatalogConfiguration = Self.readModelCatalog(from: modelCatalogStore)
        self.agentCatalogConfiguration = Self.readAgentCatalog(from: agentCatalogStore)
        self.defaultSceneStateConfiguration = Self.readDefaultSceneState(from: defaultSceneStateFileURL)
        self.onLogRecordEmitted = onLogRecordEmitted
        self.telemetrySinkID = "\(Self.telemetrySinkIDPrefix)\(UUID().uuidString)"

        let mainActorHandler: @MainActor @Sendable (AgentSessionEvent) -> Void = { [weak self] event in
            self?.handleSessionEvent(event)
        }
        let sink = KnowledgeBaseIndexingSink(id: telemetrySinkID) { event in
            await mainActorHandler(event)
        }
        kernel.eventBus.registerKnowledgeBaseSink(sink)
    }

    // MARK: - Управление каталогом агентов, манифестов и обнаружением харнеса (AC-1..AC-8)

    /// Загружает конфигурацию каталога агентов из `agents.json` и синхронизирует UI (`AC-3`).
    public func loadAgentCatalog() {
        agentCatalogConfiguration = Self.readAgentCatalog(from: agentCatalogStore)
        onAgentCatalogDidChange?(agentCatalogConfiguration)
    }

    /// Сохраняет или обновляет манифест агента в `agents.json` и уведомляет UI (`AC-2`, `AC-3`).
    public func upsertAgentManifest(_ manifest: AgentManifestDescriptor) {
        mutateAgentCatalog { $0.upsertAgent(manifest) }
    }

    /// Сканирует глобальный (`~/.mcp-coop/`) и локальный (папка активного проекта/сессии) харнес (`Rules`, `Skills`, `Hooks`, `MCP`),
    /// синхронизирует привязки `[MA]` в `agents.json` и уведомляет `WorkspaceViewModel` (`AC-1`, `AC-6`, `AC-7`, `AC-8`).
    public func refreshActiveSessionHarness() {
        let scannedCatalog = harnessScanner.scanHarness(
            workspaceAuthority: activeAuthority,
            homeDirectoryURL: homeDirectoryURL
        )
        activeHarnessCatalog = scannedCatalog

        let currentDisabledIDs: Set<String>
        if let sessionID = activeSessionID,
           let sessionDisabled = pendingWorkspaceSnapshotBySession[sessionID]?.disabledHarnessIDsByAgent?[AgentActorTag.mainAgent.code] {
            currentDisabledIDs = Set(sessionDisabled)
        } else if let sceneDisabled = defaultSceneStateConfiguration.workspaceSnapshot?.disabledHarnessIDsByAgent?[AgentActorTag.mainAgent.code] {
            currentDisabledIDs = Set(sceneDisabled)
        } else {
            currentDisabledIDs = []
        }

        mutateAgentCatalog { catalog in
            catalog.applyHarnessBindings(
                from: scannedCatalog,
                disabledHarnessIDs: currentDisabledIDs,
                for: .mainAgent
            )
        }
        onHarnessCatalogDidChange?(scannedCatalog)
        refreshActiveSessionContextGraph()
    }

    /// Сканирует `.context/` активной рабочей области в оперативную память, выполняет `Swift AST`-анализ и валидацию и уведомляет UI (`AC-1`, `AC-3`, `AC-9`).
    public func refreshActiveSessionContextGraph() {
        let scannedGraph = contextGraphScanner.scanContextGraph(workspaceAuthority: activeAuthority)
        activeContextGraph = scannedGraph
        onContextGraphDidChange?(scannedGraph)
    }

    /// Возвращает канонический путь к Markdown-файлу узла графа контекста по его `nodeID` (`AC-8`).
    public func canonicalContextNodeFilePath(for nodeID: String) -> String? {
        activeContextGraph.resolveNode(matching: nodeID)?.canonicalFilePath
    }

    /// Обновляет множество явно отключённых идентификаторов харнеса для указанного агента и сохраняет актуальные привязки в `agents.json` (`AC-6`, `AC-7`, `AC-8`).
    public func setHarnessDisabledIDs(
        _ disabledIDs: Set<String>,
        for actorTag: AgentActorTag = .mainAgent
    ) {
        mutateAgentCatalog { catalog in
            catalog.applyHarnessBindings(
                from: activeHarnessCatalog,
                disabledHarnessIDs: disabledIDs,
                for: actorTag
            )
        }
    }

    private func mutateAgentCatalog(_ mutate: (inout AgentCatalogConfiguration) -> Void) {
        mutate(&agentCatalogConfiguration)
        try? agentCatalogStore.saveCatalogConfiguration(agentCatalogConfiguration)
        onAgentCatalogDidChange?(agentCatalogConfiguration)
    }

    private static func readAgentCatalog(from store: any AgentCatalogStoring) -> AgentCatalogConfiguration {
        (try? store.loadCatalogConfiguration()) ?? .defaultOrchestratorConfiguration()
    }

    // MARK: - Управление каталогом моделей LLM и цепочками модулей [THK]/[DEC]/[EXC] (AC-2, AC-3, AC-4)

    /// Загружает конфигурацию каталога моделей из `models.json` и синхронизирует `WorkspaceViewModel`.
    public func loadModelCatalog() {
        modelCatalogConfiguration = Self.readModelCatalog(from: modelCatalogStore)
        onModelCatalogDidChange?(modelCatalogConfiguration)
    }

    private static func readModelCatalog(from store: any LLMModelCatalogStoring) -> LLMModelCatalogConfiguration {
        (try? store.loadCatalogConfiguration()) ?? LLMModelCatalogConfiguration()
    }

    /// Сохраняет или обновляет модель в `models.json`, записывает API-ключ в `Keychain` и уведомляет UI (`AC-2`, `AC-3`).
    public func saveModel(_ descriptor: LLMModelDescriptor, apiKey: String) {
        try? keychainStore.saveAPIKey(apiKey, forModelID: descriptor.id)
        mutateModelCatalog { $0.upsertModel(descriptor) }
    }

    /// Назначает указанную модель глобальной моделью по умолчанию (`Default` — `AC-3`).
    public func setDefaultModel(id: UUID) {
        mutateModelCatalog { $0.setDefaultModel(id: id) }
    }

    /// Удаляет модель из `models.json`, очищает её ключ из `Keychain` и удаляет ссылки из всех цепочек модулей (`AC-2`, `AC-3`).
    public func deleteModel(id: UUID) {
        try? keychainStore.deleteAPIKey(forModelID: id)
        mutateModelCatalog { $0.removeModel(id: id) }
    }

    /// Включает или выключает модель в цепочке фолбэка указанного агента и когнитивного модуля (`[THK]`, `[DEC]`, `[EXC]` — `AC-1`, `AC-2`, `AC-4`).
    public func setModelEnabled(
        _ isEnabled: Bool,
        modelID: UUID,
        for actorTag: AgentActorTag,
        module: AgentModelModuleKind
    ) {
        mutateModelCatalog {
            $0.setModelEnabled(isEnabled, modelID: modelID, for: actorTag, module: module)
        }
        let updatedChains = modelCatalogConfiguration.moduleChainsByAgent
        if defaultSceneStateConfiguration.workspaceSnapshot != nil {
            defaultSceneStateConfiguration.workspaceSnapshot?.moduleChainsByAgent = updatedChains
        }
        if let sessionID = activeSessionID {
            var snapshot = pendingWorkspaceSnapshotBySession[sessionID]
                ?? defaultSceneStateConfiguration.workspaceSnapshot
                ?? SessionWorkspaceSnapshot(selectedAgentCode: actorTag.code)
            snapshot.moduleChainsByAgent = updatedChains
            pendingWorkspaceSnapshotBySession[sessionID] = snapshot
        }
        scheduleManifestSnapshotPersistence()
    }

    private func mutateModelCatalog(_ mutate: (inout LLMModelCatalogConfiguration) -> Void) {
        mutate(&modelCatalogConfiguration)
        try? modelCatalogStore.saveCatalogConfiguration(modelCatalogConfiguration)
        onModelCatalogDidChange?(modelCatalogConfiguration)
    }

    // MARK: - Персистентность состояния Workspace и Inspector для каждого чата (AC-3, AC-4, AC-5, AC-6)

    /// Сохраняет слепок состояния `Workspace` в `manifest.json` текущей активной сессии и в локальный кэш сцены (`AC-3`, `AC-6`).
    public func saveActiveSessionWorkspaceSnapshot(_ snapshot: SessionWorkspaceSnapshot) {
        var enrichedSnapshot = snapshot
        enrichedSnapshot.moduleChainsByAgent = modelCatalogConfiguration.moduleChainsByAgent
        defaultSceneStateConfiguration.workspaceSnapshot = enrichedSnapshot
        if let sessionID = activeSessionID {
            pendingWorkspaceSnapshotBySession[sessionID] = enrichedSnapshot
        }
        scheduleManifestSnapshotPersistence()
    }

    /// Сохраняет слепок состояния `Inspector` в `manifest.json` текущей активной сессии и в локальный кэш сцены (`AC-4`, `AC-6`).
    public func saveActiveSessionInspectorSnapshot(_ snapshot: SessionInspectorSnapshot) {
        defaultSceneStateConfiguration.inspectorSnapshot = snapshot
        if let sessionID = activeSessionID {
            pendingInspectorSnapshotBySession[sessionID] = snapshot
        }
        scheduleManifestSnapshotPersistence()
    }

    private func scheduleManifestSnapshotPersistence() {
        Self.saveDefaultSceneState(defaultSceneStateConfiguration, to: defaultSceneStateFileURL)
        guard let sessionID = activeSessionID else {
            return
        }
        let previousTask = manifestPersistenceTask
        manifestPersistenceTask = Task { @MainActor [weak self] in
            await previousTask?.value
            guard let self else { return }
            let latestWorkspace = self.pendingWorkspaceSnapshotBySession[sessionID]
            let latestInspector = self.pendingInspectorSnapshotBySession[sessionID]
            _ = try? await self.kernel.updateSessionManifest(sessionID: sessionID) { manifest in
                if let latestWorkspace {
                    manifest.workspaceSnapshot = latestWorkspace
                }
                if let latestInspector {
                    manifest.inspectorSnapshot = latestInspector
                }
            }
        }
    }

    private func flushPendingManifestUpdates() async {
        await manifestPersistenceTask?.value
    }

    /// Восстанавливает при запуске приложения либо последнюю активную (или самую свежую неархивную) сессию с диска,
    /// либо сохранённый слепок сцены `workspace-scene-state.json`, если сессий ещё нет (`AC-5`, `AC-6`).
    public func bootstrapInitialCatalogAndSession(activeHookTileIDs: [String] = []) async {
        await flushPendingManifestUpdates()
        projects = (try? catalogService.loadAllProjects()) ?? []
        sessionManifests = (try? await catalogService.loadAllSessionManifests()) ?? []

        let preferredID = profileStore.lastActiveSessionID
        let targetSessionID: UUID?
        if let preferredID, sessionManifests.contains(where: { $0.sessionID == preferredID && !$0.isArchived }) {
            targetSessionID = preferredID
        } else {
            targetSessionID = sessionManifests.first(where: { !$0.isArchived })?.sessionID
        }

        if let targetSessionID {
            profileStore.lastActiveSessionID = targetSessionID
            _ = try? await restoreLastOrStartSession(activeHookTileIDs: activeHookTileIDs)
        } else {
            if let savedChains = defaultSceneStateConfiguration.workspaceSnapshot?.moduleChainsByAgent {
                mutateModelCatalog { $0.moduleChainsByAgent = savedChains }
            }
            onSessionSceneStateLoaded?(
                defaultSceneStateConfiguration.workspaceSnapshot,
                defaultSceneStateConfiguration.inspectorSnapshot
            )
            refreshActiveSessionHarness()
            onActiveAuthorityDidChange?(activeAuthority, projects)
            onSessionChangesReplaced?([])
            onSessionArtifactsReplaced?([])
            onSidebarCatalogDidChange?(projects, sessionManifests, activeSessionID)
        }
    }

    private static func readDefaultSceneState(from fileURL: URL) -> PersistedSceneStateConfiguration {
        (try? SandboxTokens.loadJSONConfig(
            from: fileURL,
            defaultValue: PersistedSceneStateConfiguration()
        )) ?? PersistedSceneStateConfiguration()
    }

    private static func saveDefaultSceneState(_ configuration: PersistedSceneStateConfiguration, to fileURL: URL) {
        try? SandboxTokens.saveJSONConfig(configuration, to: fileURL)
    }

    // MARK: - Синхронизация каталога Sidebar (Projects & Conversations)

    /// Перезагружает список проектов и манифестов сессий через `SessionCatalogService` и уведомляет `SidebarViewModel` и селектор чекаута.
    public func refreshSidebarCatalog() async {
        projects = (try? catalogService.loadAllProjects()) ?? []
        sessionManifests = (try? await catalogService.loadAllSessionManifests()) ?? []
        onSidebarCatalogDidChange?(projects, sessionManifests, activeSessionID)
        onActiveAuthorityDidChange?(activeAuthority, projects)
    }

    // MARK: - Команды жизненного цикла сессии и промптов (AC-1, AC-5, AC-9, AC-10)

    /// Восстанавливает последнюю активную сессию из `AppProfileStore.lastActiveSessionID` (если она сохранена на диске),
    /// либо запускает новую `Scratch`-сессию.
    @discardableResult
    public func restoreLastOrStartSession(
        activeHookTileIDs: [String] = [],
        customHooks: [AgentHookDescriptor] = []
    ) async throws -> WorkspaceAuthority {
        await flushPendingManifestUpdates()
        let preferredID = profileStore.lastActiveSessionID
        let resolvedAuthority = try await kernel.restoreOrBootstrapSession(
            preferredSessionID: preferredID,
            activeHookTileIDs: activeHookTileIDs,
            customHooks: customHooks
        )
        activeAuthority = resolvedAuthority
        profileStore.lastActiveSessionID = resolvedAuthority.sessionID
        await replaySessionStateAndRefreshCatalog(for: resolvedAuthority.sessionID)
        return resolvedAuthority
    }

    /// Запускает новую сессию (`Scratch 0o700` по умолчанию или `Project Folder`), прогоняет `SessionStart`
    /// и синхронно доставляет диагностические логи в `onLogRecordEmitted`.
    @discardableResult
    public func startNewSession(
        sessionID: UUID = UUID(),
        title: String? = nil,
        authority: WorkspaceAuthority? = nil,
        projectID: UUID? = nil,
        activeHookTileIDs: [String] = [],
        customHooks: [AgentHookDescriptor] = []
    ) async throws -> WorkspaceAuthority {
        await flushPendingManifestUpdates()
        let wasUninitialized = (activeAuthority == nil)
        let preSessionChains = modelCatalogConfiguration.moduleChainsByAgent
        let shouldCleanEmpty = profileStore.autoCleanEmptyScratchSessions
        let resolvedAuthority = try await kernel.bootstrapSession(
            sessionID: sessionID,
            title: title,
            authority: authority,
            projectID: projectID,
            activeHookTileIDs: activeHookTileIDs,
            customHooks: customHooks,
            autoCleanPreviousEmptyScratch: shouldCleanEmpty
        )
        activeAuthority = resolvedAuthority
        profileStore.lastActiveSessionID = resolvedAuthority.sessionID
        if wasUninitialized, !preSessionChains.isEmpty {
            var initialSnapshot = defaultSceneStateConfiguration.workspaceSnapshot
                ?? SessionWorkspaceSnapshot(selectedAgentCode: AgentActorTag.mainAgent.code)
            initialSnapshot.moduleChainsByAgent = preSessionChains
            pendingWorkspaceSnapshotBySession[resolvedAuthority.sessionID] = initialSnapshot
            _ = try? await kernel.updateSessionManifest(sessionID: resolvedAuthority.sessionID) { manifest in
                var snapshot = manifest.workspaceSnapshot
                    ?? SessionWorkspaceSnapshot(selectedAgentCode: AgentActorTag.mainAgent.code)
                snapshot.moduleChainsByAgent = preSessionChains
                manifest.workspaceSnapshot = snapshot
            }
        }
        await replaySessionStateAndRefreshCatalog(for: resolvedAuthority.sessionID)
        return resolvedAuthority
    }

    /// Передаёт пользовательский промпт в `AgentKernel`, прогоняя контур `UserPromptSubmit`, записывая событие в `JSONL`
    /// и запуская живой потоковый вывод ответа через когнитивный модуль `[THK]` с поддержкой цепочки фолбэка (`AC-5`, `AC-6`, `AC-7`, `AC-8`).
    @discardableResult
    public func submitPrompt(
        _ prompt: String,
        attachments: [AgentArtifactItem] = [],
        actorTag: AgentActorTag = .mainAgent,
        activeHookTileIDs: [String] = [],
        customHooks: [AgentHookDescriptor] = []
    ) async throws -> [AgentHookDecision] {
        let wasUninitialized = (activeAuthority == nil)
        let contextSupplement = kernel.artifactStore.buildPromptContextSupplement(for: attachments)
        let effectivePromptForLLM = prompt + contextSupplement

        let (submittedEventID, decisions) = try await kernel.submitUserPrompt(
            prompt,
            attachments: attachments,
            actorTag: actorTag,
            activeHookTileIDs: activeHookTileIDs,
            customHooks: customHooks
        )
        lastHookDecisions = decisions
        if let submittedEventID {
            onUserPromptRecorded?(actorTag, submittedEventID)
        }

        for decision in decisions where decision.shouldDisplayInChatTimeline {
            let hookStep = ConversationAgentStepItem(
                kind: .externalHook(decision.eventKind),
                title: decision.hookID,
                status: decision.isAllowed ? .succeeded : .failed,
                detailContent: decision.contextSummary ?? decision.reason
            )
            onExternalHookExecuted?(actorTag, hookStep)
        }
        if activeAuthority == nil {
            activeAuthority = await kernel.state.activeAuthority
        }
        if let currentSessionID = activeAuthority?.sessionID {
            profileStore.lastActiveSessionID = currentSessionID
            if wasUninitialized {
                let initialWorkspace = defaultSceneStateConfiguration.workspaceSnapshot
                let initialInspector = defaultSceneStateConfiguration.inspectorSnapshot
                if initialWorkspace != nil || initialInspector != nil {
                    _ = try? await kernel.updateSessionManifest(sessionID: currentSessionID) { manifest in
                        if manifest.workspaceSnapshot == nil {
                            manifest.workspaceSnapshot = initialWorkspace
                        }
                        if manifest.inspectorSnapshot == nil {
                            manifest.inspectorSnapshot = initialInspector
                        }
                    }
                }
            }
        }
        await refreshActiveSessionArtifacts()
        await refreshSidebarCatalog()

        guard decisions.allSatisfy(\.isAllowed) else {
            return decisions
        }

        let activeChain = modelCatalogConfiguration.resolvedActiveChain(for: actorTag, module: .thinking)
        if !activeChain.isEmpty {
            await executeThinkingStreamWithFallback(
                actorTag: actorTag,
                activeChain: activeChain,
                fallbackPromptText: effectivePromptForLLM,
                contextSupplement: contextSupplement,
                currentTurnAttachments: attachments,
                activeHookTileIDs: activeHookTileIDs,
                customHooks: customHooks
            )
        } else if onStreamingFinished != nil || onStreamingStateChanged != nil {
            let noModelMessage = AppStrings.runtimeLLMNoModelConfigured
            let logRecord = AgentRuntimeLogRecord(level: .warning, actorTag: actorTag, message: noModelMessage)
            emittedLogRecords.append(logRecord)
            onLogRecordEmitted?(logRecord)
            onStreamingStateChanged?(actorTag, false, .warning)
            onStreamingFinished?(actorTag, noModelMessage)
        }

        return decisions
    }

    /// Выполняет многошаговый цикл `ReAct` (`[THK]` -> `Tool Call` -> `[EXC]`) с инъекцией активного Харнеса (`Rules` / `<available_skills>`) и автоматическим переключением на фолбэк при ошибках (`AC-2`, `AC-5`, `AC-6`, `AC-7`, `AC-8`).
    private func executeThinkingStreamWithFallback(
        actorTag: AgentActorTag,
        activeChain: [LLMModelDescriptor],
        fallbackPromptText: String,
        contextSupplement: String = "",
        currentTurnAttachments: [AgentArtifactItem] = [],
        activeHookTileIDs: [String] = [],
        customHooks: [AgentHookDescriptor] = []
    ) async {
        onStreamingStateChanged?(actorTag, true, nil)

        let artifactStore = kernel.artifactStore
        let currentTurnImages = artifactStore.loadImageAttachments(for: currentTurnAttachments)

        let chatMessages: [LLMChatMessage]
        if let sessionID = activeSessionID,
           let history = try? await catalogService.loadConversationHistory(sessionID: sessionID, agents: [actorTag]),
           let agentMessages = history[actorTag],
           !agentMessages.isEmpty {
            var mapped = agentMessages.map { msg in
                LLMChatMessage(
                    role: msg.role,
                    content: msg.text,
                    imageAttachments: artifactStore.loadImageAttachments(for: msg.attachments)
                )
            }
            if let lastIndex = mapped.indices.last, mapped[lastIndex].role == .user {
                let updatedText = contextSupplement.isEmpty
                    ? mapped[lastIndex].content
                    : mapped[lastIndex].content + contextSupplement
                let updatedImages = mapped[lastIndex].imageAttachments.isEmpty
                    ? currentTurnImages
                    : mapped[lastIndex].imageAttachments
                mapped[lastIndex] = LLMChatMessage(
                    role: .user,
                    content: updatedText,
                    imageAttachments: updatedImages
                )
            }
            chatMessages = mapped
        } else {
            chatMessages = [
                LLMChatMessage(
                    role: .user,
                    content: fallbackPromptText,
                    imageAttachments: currentTurnImages
                )
            ]
        }

        let manifest = agentCatalogConfiguration.manifest(for: actorTag)
        let disabledIDs = Set(manifest.disabledHarnessIDs)
        let promptOutput = promptBuilder.build(
            manifest: manifest,
            harnessCatalog: activeHarnessCatalog,
            disabledHarnessIDs: disabledIDs,
            contextGraph: activeContextGraph
        )

        let customExecIDs = modelCatalogConfiguration.customConfiguredModelIDs(for: actorTag, module: .execution) ?? []
        let executionChain = customExecIDs.isEmpty
            ? activeChain
            : modelCatalogConfiguration.resolvedActiveChain(for: actorTag, module: .execution)

        let currentContextGraph = activeContextGraph
        let toolContext: AgentToolExecutionContext? = activeAuthority.map { authority in
            AgentToolExecutionContext(
                sessionID: authority.sessionID,
                actorTag: actorTag,
                workspaceAuthority: authority,
                allowedReadOnlySkillDirectoryPaths: promptOutput.allowedReadOnlySkillDirectoryPaths,
                activeHookTileIDs: activeHookTileIDs,
                customHooks: customHooks,
                contextGraphSnapshot: currentContextGraph
            )
        }

        let runner = AgentReActLoopRunner(
            keychainStore: keychainStore,
            llmClient: llmClient,
            toolDispatcher: toolDispatcher
        )

        let runtimeKernel = kernel
        let turnResponseEventID = UUID()
        let outcome = await runner.run(
            actorTag: actorTag,
            initialMessages: chatMessages,
            systemPrompt: promptOutput.systemPrompt.trimmedNonEmpty,
            thinkingChain: activeChain,
            executionChain: executionChain,
            toolContext: toolContext,
            onChunkEmitted: { [weak self] chunk in
                self?.onStreamingChunkEmitted?(actorTag, chunk)
            },
            onPartialStepReset: { [weak self] in
                self?.onStreamingPartialReset?(actorTag)
            },
            onLogEmitted: { logRecord in
                try? await runtimeKernel.emitRuntimeLog(
                    level: logRecord.level,
                    actorTag: logRecord.actorTag,
                    message: logRecord.message
                )
            },
            onStepStarted: { [weak self] step in
                self?.onAgentStepStarted?(actorTag, step)
            },
            onStepCompleted: { [weak self] step in
                self?.onAgentStepCompleted?(actorTag, step)
            },
            onCaptureFileCheckpoint: { [weak self] relativePath in
                guard let self, let eventID = await self.kernel.lastSubmittedUserPromptEventID else { return }
                try? await self.kernel.captureFileCheckpointIfNeeded(
                    forTurnUserEventID: eventID,
                    relativePath: relativePath
                )
            },
            onTurnCheckpointUpdated: { partialResponse, partialSteps, durationMs, hasFileChanges in
                try? await runtimeKernel.recordAgentResponse(
                    partialResponse,
                    eventID: turnResponseEventID,
                    steps: partialSteps,
                    totalDurationMilliseconds: durationMs,
                    hasFileChangesInTurn: hasFileChanges,
                    actorTag: actorTag
                )
            }
        )

        switch outcome {
        case let .succeeded(accumulatedResponse, modifiedPaths, executedSteps, totalDuration):
            for relativePath in modifiedPaths {
                let nsPath = relativePath as NSString
                let fileName = nsPath.lastPathComponent
                let normalizedDir = InspectorFileSyntaxTokens.normalizeDirectoryPath(
                    nsPath.deletingLastPathComponent
                )
                try? await kernel.recordFileChange(
                    directoryPath: normalizedDir,
                    fileName: fileName,
                    kind: .modified,
                    actorTag: actorTag
                )
            }

            if !accumulatedResponse.isEmpty || !executedSteps.isEmpty {
                try? await kernel.recordAgentResponse(
                    accumulatedResponse,
                    eventID: turnResponseEventID,
                    steps: executedSteps,
                    totalDurationMilliseconds: totalDuration,
                    hasFileChangesInTurn: !modifiedPaths.isEmpty,
                    actorTag: actorTag
                )
                _ = try? await kernel.extractAndRecordResponseArtifacts(
                    from: accumulatedResponse,
                    actorTag: actorTag
                )
            }

            onStreamingStateChanged?(actorTag, false, nil)
            onStreamingFinished?(actorTag, nil)
            if !modifiedPaths.isEmpty {
                refreshActiveSessionContextGraph()
            }
            await refreshActiveSessionChanges()
            await refreshActiveSessionArtifacts()
            await refreshSidebarCatalog()

        case let .failed(errorMessage):
            onStreamingStateChanged?(actorTag, false, .error)
            onStreamingFinished?(actorTag, errorMessage)
        }
    }

    /// Откатывает историю диалога и (опционально) изменения файлов до выбранного хода пользователя (AC-3).
    public func rollbackConversationToUserPrompt(
        messageID: UUID,
        actorTag: AgentActorTag = .mainAgent,
        revertFileChanges: Bool
    ) async {
        do {
            try await kernel.rollbackToUserPrompt(
                eventID: messageID,
                actorTag: actorTag,
                revertFileChanges: revertFileChanges
            )
            if let sessionID = activeSessionID {
                let updatedHistory = try await catalogService.loadConversationHistory(
                    sessionID: sessionID,
                    agents: AgentActorTag.defaultWorkspaceAgents
                )
                onConversationHistoryLoaded?(updatedHistory)

                let updatedLogs = try await catalogService.loadSessionLogRecords(
                    sessionID: sessionID,
                    agents: AgentActorTag.defaultWorkspaceAgents
                )
                onSessionLogsReplaced?(updatedLogs)
            }
            await refreshActiveSessionChanges()
            await refreshActiveSessionArtifacts()
            await refreshSidebarCatalog()
        } catch {
            let errorMsg = (error as? LocalizedError)?.errorDescription ?? String(describing: error)
            try? await kernel.emitRuntimeLog(level: .error, actorTag: actorTag, message: errorMsg)
        }
    }

    // MARK: - Управление проектами и сессиями из Sidebar (AC-2, AC-4, AC-5, AC-7, AC-8)

    /// Регистрирует или обновляет проект по выбранному `URL` папки и обновляет каталог `Sidebar` (`AC-2`).
    @discardableResult
    public func registerProjectFolder(at url: URL) async throws -> ProjectResourceConfig {
        let config = try catalogService.registerOrUpdateProject(at: url)
        await refreshSidebarCatalog()
        return config
    }

    /// Удаляет паспорт проекта из конфигурации без удаления пользовательских файлов на диске (`AC-2`, `AC-8`).
    public func removeProject(id: UUID) async throws {
        try catalogService.deleteProjectConfig(id: id)
        await refreshSidebarCatalog()
    }

    /// Создаёт новую сессию, привязанную к указанному проекту (`AC-4`).
    @discardableResult
    public func startNewProjectSession(
        for project: ProjectResourceConfig,
        activeHookTileIDs: [String] = [],
        customHooks: [AgentHookDescriptor] = []
    ) async throws -> WorkspaceAuthority {
        let newSessionID = UUID()
        let rootURL = URL(fileURLWithPath: project.rootDirectoryPath, isDirectory: true)
        let projectAuthority = WorkspaceAuthority(
            sessionID: newSessionID,
            mode: .projectFolder(bookmarkData: nil, displayPath: project.rootDirectoryPath),
            rootDirectoryURL: rootURL,
            capabilities: project.capabilities
        )
        return try await startNewSession(
            sessionID: newSessionID,
            authority: projectAuthority,
            projectID: project.id,
            activeHookTileIDs: activeHookTileIDs,
            customHooks: customHooks
        )
    }

    /// Переключает активный контекст на выбранную сессию `sessionID`, снимает флаг `isUnread` и воспроизводит историю `JSONL` (`AC-5`).
    @discardableResult
    public func switchToSession(
        sessionID: UUID,
        activeHookTileIDs: [String] = [],
        customHooks: [AgentHookDescriptor] = []
    ) async throws -> WorkspaceAuthority {
        await flushPendingManifestUpdates()
        _ = try? await kernel.updateSessionManifest(sessionID: sessionID) { manifest in
            if manifest.isUnread {
                manifest.isUnread = false
            }
        }
        let resolvedAuthority = try await kernel.restoreOrBootstrapSession(
            preferredSessionID: sessionID,
            activeHookTileIDs: activeHookTileIDs,
            customHooks: customHooks
        )
        activeAuthority = resolvedAuthority
        profileStore.lastActiveSessionID = resolvedAuthority.sessionID
        await replaySessionStateAndRefreshCatalog(for: resolvedAuthority.sessionID)
        return resolvedAuthority
    }

    /// Переименовывает сессию и помечает заголовок как пользовательский (`isCustomTitle = true` — `AC-7`).
    public func renameSession(id: UUID, newTitle: String) async {
        guard let trimmed = newTitle.trimmedNonEmpty else {
            return
        }
        _ = try? await kernel.updateSessionManifest(sessionID: id) { manifest in
            manifest.title = trimmed
            manifest.isCustomTitle = true
            manifest.updatedAt = Date()
        }
        await refreshSidebarCatalog()
    }

    /// Переключает закрепление (`Pin / Unpin`) сессии (`AC-6`, `AC-7`).
    public func togglePinSession(id: UUID) async {
        _ = try? await kernel.updateSessionManifest(sessionID: id) { manifest in
            manifest.isPinned.toggle()
        }
        await refreshSidebarCatalog()
    }

    /// Переключает архивный статус (`Archive / Unarchive`) сессии (`AC-6`, `AC-7`).
    /// Если архивируется текущая активная сессия, переключается на следующую неархивную сессию или создаёт новую `Scratch`-сессию.
    public func toggleArchiveSession(id: UUID, activeHookTileIDs: [String] = []) async {
        let updated = try? await kernel.updateSessionManifest(sessionID: id) { manifest in
            manifest.isArchived.toggle()
            manifest.updatedAt = Date()
        }
        if updated?.isArchived == true, activeSessionID == id {
            await activateNextAvailableOrStartScratchSession(
                excludingSessionID: id,
                activeHookTileIDs: activeHookTileIDs
            )
        } else {
            await refreshSidebarCatalog()
        }
    }

    /// Переключает статус непрочитанности (`Mark Unread / Read`) сессии (`AC-7`).
    public func toggleUnreadSession(id: UUID) async {
        _ = try? await kernel.updateSessionManifest(sessionID: id) { manifest in
            manifest.isUnread.toggle()
        }
        await refreshSidebarCatalog()
    }

    /// Удаляет сессию; если удалена текущая активная сессия, переключается на следующую неархивную сессию или создаёт новую `Scratch`-сессию (`AC-7`).
    public func deleteSession(id: UUID, activeHookTileIDs: [String] = []) async {
        let wasActiveSession = (activeSessionID == id)
        try? await kernel.deleteSession(sessionID: id)
        if wasActiveSession {
            await activateNextAvailableOrStartScratchSession(
                excludingSessionID: id,
                activeHookTileIDs: activeHookTileIDs
            )
        } else {
            await refreshSidebarCatalog()
        }
    }

    /// Перемещает `Scratch`-сессию в выбранный проект (`Move to Project` — `AC-7`).
    public func promoteScratchSession(
        id: UUID,
        to project: ProjectResourceConfig,
        activeHookTileIDs: [String] = []
    ) async {
        if let updatedManifest = try? await kernel.promoteSessionToProject(
            sessionID: id,
            targetProject: project
        ) {
            if activeSessionID == id {
                activeAuthority = updatedManifest.authority
                refreshActiveSessionHarness()
                await refreshActiveSessionChanges()
            }
        }
        await refreshSidebarCatalog()
    }

    // MARK: - Селектор ветки / Worktree и синхронизация изменений в Inspector -> Changes (AC-1..AC-6)

    /// Переключает режим изоляции активной проектной сессии (`.directCheckout` vs `.isolatedSnapshot`)
    /// и немедленно пересканирует вкладку `Inspector -> Changes` (`AC-2`, `AC-3`, `AC-6`).
    public func setSessionIsolationMode(_ mode: WorkspaceIsolationMode) async {
        guard let updatedAuthority = try? await kernel.setSessionIsolationMode(mode) else {
            return
        }
        activeAuthority = updatedAuthority
        onActiveAuthorityDidChange?(activeAuthority, projects)
        refreshActiveSessionHarness()
        await refreshActiveSessionChanges()
        await refreshSidebarCatalog()
    }

    /// Выполняет гибридную синхронизацию изменённых файлов активной сессии (`JSONL .fileChanged` + живой `WorkspaceChangesScanner`),
    /// обновляет `Inspector -> Changes` и публикует предупреждения безопасности в `Inspector -> Logs` (`AC-4`, `AC-5`, `AC-6`).
    public func refreshActiveSessionChanges() async {
        guard let authority = activeAuthority else {
            activeSessionChangedFiles = []
            activeSessionUnpushedCommits = []
            onSessionChangesReplaced?([])
            onSessionUnpushedCommitsReplaced?([])
            return
        }

        let recordedFiles = (try? await catalogService.loadSessionChangedFiles(
            sessionID: authority.sessionID,
            workspaceRootPath: authority.rootDirectoryPath
        )) ?? []
        let scanResult = await changesScanner.scanChanges(for: authority)

        if !authority.mode.isScratch,
           scanResult.isGitRepository,
           let detectedBranch = scanResult.detectedBranchName,
           activeAuthority?.checkoutContext?.baseBranchName != detectedBranch {
            activeAuthority?.checkoutContext?.baseBranchName = detectedBranch
            onActiveAuthorityDidChange?(activeAuthority, projects)
        }

        let mergedFiles = Self.mergeSessionChangedFiles(
            recorded: recordedFiles,
            scanned: scanResult.changedFiles,
            isGitRepository: scanResult.isGitRepository,
            workspaceRootPath: authority.rootDirectoryPath,
            revertedPaths: revertedPathsBySession[authority.sessionID] ?? []
        )
        activeSessionChangedFiles = mergedFiles
        activeSessionUnpushedCommits = scanResult.unpushedCommits
        onSessionChangesReplaced?(mergedFiles)
        onSessionUnpushedCommitsReplaced?(scanResult.unpushedCommits)

        emittedSecurityWarningsBySession[authority.sessionID] = await emitDeduplicatedSecurityWarnings(
            scanResult.securityWarnings,
            alreadyEmitted: emittedSecurityWarningsBySession[authority.sessionID] ?? [],
            actorTag: .mainAgent,
            format: Self.formatSecurityWarning
        )
    }

    /// Строит упорядоченный (`A -> Z`) список документов диффа для всех текущих незакоммиченных файлов рабочей области (`AC-1`, `AC-3`).
    public func loadActiveSessionDiffDocuments(
        for filesOverride: [AgentChangedFileItem]? = nil
    ) -> [AgentFileDiffDocument] {
        let targetFiles = filesOverride ?? activeSessionChangedFiles
        guard !targetFiles.isEmpty else {
            return []
        }
        return Self.buildDiffDocuments(
            for: targetFiles,
            authority: activeAuthority,
            using: diffProvider
        )
    }

    /// Асинхронно строит документы диффа в фоновом потоке (`Task.detached`), чтобы никогда не блокировать `@MainActor` при открытии модалки.
    public func loadActiveSessionDiffDocumentsAsync(
        for filesOverride: [AgentChangedFileItem]? = nil
    ) async -> [AgentFileDiffDocument] {
        let targetFiles = filesOverride ?? activeSessionChangedFiles
        guard !targetFiles.isEmpty else {
            return []
        }
        let provider = diffProvider
        let authority = activeAuthority
        return await Task.detached(priority: .userInitiated) {
            Self.buildDiffDocuments(
                for: targetFiles,
                authority: authority,
                using: provider
            )
        }.value
    }

    /// Асинхронно строит документ диффа для одного конкретного файла (`on-demand` при открытии модалки или раскрытии карточки — Вариант 1).
    public func loadActiveSessionFileDiffDocumentAsync(
        for fileItem: AgentChangedFileItem
    ) async -> AgentFileDiffDocument {
        let provider = diffProvider
        let authority = activeAuthority
        return await Task.detached(priority: .userInitiated) {
            Self.buildSingleDiffDocument(
                for: fileItem,
                authority: authority,
                using: provider
            )
        }.value
    }

    /// Разрешает канонический `URL` изменённого файла для открытия во внешней IDE (`AC-2`).
    public func resolveFileURLForExternalIDE(_ fileItem: AgentChangedFileItem) -> URL? {
        let rootPath = fileItem.workspaceRootPath ?? activeAuthority?.rootDirectoryPath
        guard let rootPath, !rootPath.isEmpty, !fileItem.relativePath.isEmpty else {
            return nil
        }
        return URL(fileURLWithPath: rootPath, isDirectory: true)
            .appendingPathComponent(fileItem.relativePath, isDirectory: false)
    }

    /// Разрешает канонический `URL` корневой папки рабочей области для открытия во внешней IDE (`AC-4`).
    public func resolveProjectRootURLForExternalIDE(
        fallbackFiles: [AgentChangedFileItem] = []
    ) -> URL? {
        let rootPath = activeAuthority?.rootDirectoryPath
            ?? fallbackFiles.first(where: { $0.workspaceRootPath != nil })?.workspaceRootPath
        guard let rootPath, !rootPath.isEmpty else {
            return nil
        }
        return URL(fileURLWithPath: rootPath, isDirectory: true)
    }

    nonisolated private static func buildDiffDocuments(
        for targetFiles: [AgentChangedFileItem],
        authority: WorkspaceAuthority?,
        using provider: any WorkspaceFileDiffProviding
    ) -> [AgentFileDiffDocument] {
        if let authority {
            return provider.buildDiffDocuments(for: targetFiles, authority: authority)
        }
        return AgentChangedFileItem.sortDeterministically(targetFiles).map { fileItem in
            buildSingleDiffDocument(for: fileItem, authority: nil, using: provider)
        }
    }

    nonisolated private static func buildSingleDiffDocument(
        for fileItem: AgentChangedFileItem,
        authority: WorkspaceAuthority?,
        using provider: any WorkspaceFileDiffProviding
    ) -> AgentFileDiffDocument {
        if let authority {
            return provider.buildDiffDocument(for: fileItem, authority: authority)
        }
        let fallbackSessionID = UUID()
        let fallbackRoot = fileItem.workspaceRootPath ?? FileManager.default.temporaryDirectory.path
        let fallbackAuthority = WorkspaceAuthority(
            sessionID: fallbackSessionID,
            mode: .scratch(sessionID: fallbackSessionID),
            rootDirectoryURL: URL(fileURLWithPath: fallbackRoot, isDirectory: true)
        )
        return provider.buildDiffDocument(for: fileItem, authority: fallbackAuthority)
    }

    /// Безопасно откатывает изменения одного файла рабочей области (`Revert File`), обновляет `Inspector -> Changes` и пишет лог (`AC-5`).
    @discardableResult
    public func revertActiveSessionFile(
        _ fileItem: AgentChangedFileItem,
        actorTag: AgentActorTag = .mainAgent
    ) async -> Bool {
        guard let authority = activeAuthority else {
            return false
        }
        let provider = revertService
        let didRevert = await Task.detached(priority: .userInitiated) {
            provider.revertFile(fileItem, authority: authority)
        }.value

        guard didRevert else {
            return false
        }

        revertedPathsBySession[authority.sessionID, default: []].insert(fileItem.relativePath)
        let logMsg = AppStrings.runtimeChangesFileReverted(relativePath: fileItem.relativePath)
        try? await kernel.emitRuntimeLog(level: .info, actorTag: actorTag, message: logMsg)
        await refreshActiveSessionChanges()
        return true
    }

    /// Безопасно откатывает все незакоммиченные изменения в рабочей области (`Revert All Changes`), очищает `Inspector -> Changes` и пишет лог (`AC-5`).
    @discardableResult
    public func revertAllActiveSessionFiles(
        actorTag: AgentActorTag = .mainAgent
    ) async -> Int {
        guard let authority = activeAuthority else {
            return 0
        }
        let filesToRevert = activeSessionChangedFiles
        guard !filesToRevert.isEmpty else {
            return 0
        }

        let provider = revertService
        let revertedCount = await Task.detached(priority: .userInitiated) {
            provider.revertAllFiles(filesToRevert, authority: authority)
        }.value

        guard revertedCount > 0 else {
            return 0
        }

        for item in filesToRevert {
            revertedPathsBySession[authority.sessionID, default: []].insert(item.relativePath)
        }
        let logMsg = AppStrings.runtimeChangesAllFilesReverted(count: revertedCount)
        try? await kernel.emitRuntimeLog(level: .info, actorTag: actorTag, message: logMsg)
        await refreshActiveSessionChanges()
        return revertedCount
    }

    /// Выполняет безопасную отправку незапушенных коммитов (`SafeGitCommandRunner.pushUnpushedCommits`) по нажатию кнопки `Push` во вкладке `Inspector -> Changes`,
    /// записывает результат в `Inspector -> Logs` и обновляет список изменений и коммитов.
    public func pushActiveSessionUnpushedCommits(actorTag: AgentActorTag = .mainAgent) async {
        guard let authority = activeAuthority else {
            return
        }
        onGitPushStateChanged?(true)
        defer {
            onGitPushStateChanged?(false)
        }

        let rootURL = authority.rootDirectoryURL.resolvingSymlinksInPath().standardizedFileURL
        let homeURL = homeDirectoryURL
        let (branchName, pushOutput) = await Task.detached(priority: .userInitiated) {
            SafeGitCommandRunner().pushUnpushedCommits(
                in: rootURL,
                userHomeDirectoryURL: homeURL
            )
        }.value

        if pushOutput.isSuccess {
            let successMessage = AppStrings.runtimeGitPushSucceeded(branch: branchName)
            try? await kernel.emitRuntimeLog(level: .success, actorTag: actorTag, message: successMessage)
            await refreshActiveSessionChanges()
        } else {
            let rawReason = pushOutput.stderrUTF8.isEmpty ? pushOutput.stdoutUTF8 : pushOutput.stderrUTF8
            let errorMessage = AppStrings.runtimeGitPushFailed(reason: rawReason)
            try? await kernel.emitRuntimeLog(level: .error, actorTag: actorTag, message: errorMessage)
        }
    }

    // MARK: - Карантин артефактов сессии и + Add Context (AC-3, AC-4, AC-5, AC-6, AC-7, AC-8)

    /// Прикрепляет выбранные через `+ Add Context` файлы в карантин активной сессии (`SessionArtifactStore`),
    /// эмитит `.warning` логи при блокировке небезопасных объектов и синхронизирует `Inspector -> Artifacts` (`AC-3`, `AC-4`, `AC-5`, `AC-6`).
    @discardableResult
    public func attachContextFiles(
        _ fileURLs: [URL],
        actorTag: AgentActorTag = .mainAgent
    ) async -> [AgentArtifactItem] {
        guard !fileURLs.isEmpty else {
            return []
        }
        guard let ingestResult = try? await kernel.attachContextFiles(fileURLs, actorTag: actorTag) else {
            return []
        }
        if activeAuthority == nil {
            activeAuthority = await kernel.state.activeAuthority
        }
        if let sessionID = activeSessionID {
            await emitArtifactSecurityWarningsIfNeeded(ingestResult.securityWarnings, sessionID: sessionID, actorTag: actorTag)
        }
        await refreshActiveSessionArtifacts()
        await refreshSidebarCatalog()
        return ingestResult.acceptedArtifacts
    }

    /// Удаляет черновой прикреплённый артефакт (при нажатии `×` на чипсе в композере до отправки промпта)
    /// и синхронизирует `Inspector -> Artifacts` (`AC-6`, `AC-8`).
    public func removeAttachedArtifact(
        _ item: AgentArtifactItem,
        actorTag: AgentActorTag = .mainAgent
    ) async {
        _ = try? await kernel.removeAttachedArtifact(
            fileName: item.fileName,
            kind: item.kind,
            actorTag: actorTag
        )
        await refreshActiveSessionArtifacts()
    }

    /// Выполняет гибридную синхронизацию артефактов активной сессии (`JSONL .artifactProduced / .artifactRemoved` + `SessionArtifactStore.scanSessionArtifacts`)
    /// и обновляет вкладку `Inspector -> Artifacts` (`AC-1`, `AC-6`, `AC-7`, `AC-8`).
    public func refreshActiveSessionArtifacts() async {
        guard let authority = activeAuthority else {
            activeSessionArtifacts = []
            onSessionArtifactsReplaced?([])
            return
        }

        let recordedArtifacts = (try? await catalogService.loadSessionArtifacts(
            sessionID: authority.sessionID
        )) ?? []
        let scanResult = kernel.artifactStore.scanSessionArtifacts(
            sessionID: authority.sessionID,
            workspaceAuthority: authority,
            actorTag: .mainAgent
        )

        let mergedArtifacts = Self.mergeSessionArtifacts(
            recorded: recordedArtifacts,
            scanned: scanResult.acceptedArtifacts
        )
        activeSessionArtifacts = mergedArtifacts
        onSessionArtifactsReplaced?(mergedArtifacts)

        await emitArtifactSecurityWarningsIfNeeded(
            scanResult.securityWarnings,
            sessionID: authority.sessionID,
            actorTag: .mainAgent
        )
    }

    private static func mergeSessionArtifacts(
        recorded: [AgentArtifactItem],
        scanned: [AgentArtifactItem]
    ) -> [AgentArtifactItem] {
        var mergedByKey: [String: AgentArtifactItem] = [:]
        for item in recorded {
            if let path = item.artifactFilePath, !path.isEmpty,
               !FileManager.default.fileExists(atPath: path) {
                continue
            }
            mergedByKey[item.runtimeIdentityKey] = item
        }
        for scannedItem in scanned {
            if let existing = mergedByKey[scannedItem.runtimeIdentityKey] {
                mergedByKey[scannedItem.runtimeIdentityKey] = existing.mergingRuntimeState(from: scannedItem)
            } else {
                mergedByKey[scannedItem.runtimeIdentityKey] = scannedItem
            }
        }
        return AgentArtifactItem.sortDeterministically(Array(mergedByKey.values))
    }

    private func emitArtifactSecurityWarningsIfNeeded(
        _ warnings: [AgentArtifactSecurityWarning],
        sessionID: UUID,
        actorTag: AgentActorTag
    ) async {
        emittedArtifactWarningsBySession[sessionID] = await emitDeduplicatedSecurityWarnings(
            warnings,
            alreadyEmitted: emittedArtifactWarningsBySession[sessionID] ?? [],
            actorTag: actorTag,
            format: Self.formatArtifactSecurityWarning
        )
    }

    /// Обобщённый дедуплицированный эмиттер предупреждений безопасности (`.warning` в `Inspector -> Logs`) без дублирования циклов (`100% DRY`).
    private func emitDeduplicatedSecurityWarnings<Warning: Hashable>(
        _ warnings: [Warning],
        alreadyEmitted: Set<Warning>,
        actorTag: AgentActorTag = .mainAgent,
        format: (Warning) -> String
    ) async -> Set<Warning> {
        guard !warnings.isEmpty else {
            return alreadyEmitted
        }
        var emittedSet = alreadyEmitted
        for warning in warnings where emittedSet.insert(warning).inserted {
            let warningMessage = format(warning)
            try? await kernel.emitRuntimeLog(level: .warning, actorTag: actorTag, message: warningMessage)
        }
        return emittedSet
    }

    private static func formatArtifactSecurityWarning(_ warning: AgentArtifactSecurityWarning) -> String {
        switch warning {
        case let .symlinkRejected(path):
            return AppStrings.runtimeArtifactSymlinkBlockedWarning(path: path)
        case let .protectedOrSecretFileBlocked(path):
            return AppStrings.runtimeArtifactSecretBlockedWarning(path: path)
        case let .fileTooLarge(path, _, _):
            return AppStrings.runtimeArtifactSizeExceededWarning(path: path)
        case let .invalidFileType(path):
            return AppStrings.runtimeArtifactInvalidTypeWarning(path: path)
        }
    }

    private static func mergeSessionChangedFiles(
        recorded: [AgentChangedFileItem],
        scanned: [AgentChangedFileItem],
        isGitRepository: Bool,
        workspaceRootPath: String,
        revertedPaths: Set<String> = []
    ) -> [AgentChangedFileItem] {
        var recordedByRelativePath: [String: AgentChangedFileItem] = [:]
        for item in recorded where !revertedPaths.contains(item.relativePath) {
            recordedByRelativePath[item.relativePath] = item
        }

        var mergedByRelativePath: [String: AgentChangedFileItem] = [:]
        if !isGitRepository {
            let rootURL = URL(fileURLWithPath: workspaceRootPath, isDirectory: true)
            for item in recorded where !revertedPaths.contains(item.relativePath) {
                if item.kind == .deleted {
                    mergedByRelativePath[item.relativePath] = item
                } else {
                    let fileURL = rootURL.appendingPathComponent(item.relativePath)
                    if FileManager.default.fileExists(atPath: fileURL.path) {
                        mergedByRelativePath[item.relativePath] = item
                    }
                }
            }
        }

        for scannedItem in scanned {
            if let existing = recordedByRelativePath[scannedItem.relativePath] {
                mergedByRelativePath[scannedItem.relativePath] = existing.mergingUpdatedState(
                    from: scannedItem,
                    preserveExistingActorTag: true,
                    workspaceRootPathOverride: workspaceRootPath
                )
            } else {
                mergedByRelativePath[scannedItem.relativePath] = scannedItem
            }
        }
        return AgentChangedFileItem.sortDeterministically(Array(mergedByRelativePath.values))
    }

    private static func formatSecurityWarning(_ warning: WorkspaceChangeSecurityWarning) -> String {
        switch warning {
        case let .protectedPathModified(relativePath):
            return AppStrings.runtimeChangesProtectedPathWarning(relativePath: relativePath)
        case let .symlinkEscapeBlocked(path):
            return AppStrings.runtimeChangesSymlinkEscapeWarning(relativePath: path)
        }
    }

    // MARK: - Приватные помощники синхронизации состояния

    private func activateNextAvailableOrStartScratchSession(
        excludingSessionID: UUID? = nil,
        activeHookTileIDs: [String]
    ) async {
        let allManifests = (try? await catalogService.loadAllSessionManifests()) ?? []
        if let nextActive = allManifests.first(where: { !$0.isArchived && $0.sessionID != excludingSessionID }) {
            _ = try? await switchToSession(
                sessionID: nextActive.sessionID,
                activeHookTileIDs: activeHookTileIDs
            )
        } else {
            _ = try? await startNewSession(activeHookTileIDs: activeHookTileIDs)
        }
    }

    private func replaySessionStateAndRefreshCatalog(for sessionID: UUID) async {
        let manifest = try? await catalogService.sessionStore.loadManifest(sessionID: sessionID)
        let sessionWorkspaceSnapshot = manifest?.workspaceSnapshot ?? pendingWorkspaceSnapshotBySession[sessionID]
        let sessionInspectorSnapshot = manifest?.inspectorSnapshot ?? pendingInspectorSnapshotBySession[sessionID]
        if let sessionWorkspaceSnapshot {
            pendingWorkspaceSnapshotBySession[sessionID] = sessionWorkspaceSnapshot
        }
        if let sessionInspectorSnapshot {
            pendingInspectorSnapshotBySession[sessionID] = sessionInspectorSnapshot
        }

        let restoredChains = sessionWorkspaceSnapshot?.moduleChainsByAgent ?? [:]
        if modelCatalogConfiguration.moduleChainsByAgent != restoredChains {
            mutateModelCatalog { $0.moduleChainsByAgent = restoredChains }
        } else {
            onModelCatalogDidChange?(modelCatalogConfiguration)
        }

        defaultSceneStateConfiguration = PersistedSceneStateConfiguration(
            workspaceSnapshot: sessionWorkspaceSnapshot,
            inspectorSnapshot: sessionInspectorSnapshot
        )
        Self.saveDefaultSceneState(defaultSceneStateConfiguration, to: defaultSceneStateFileURL)
        onSessionSceneStateLoaded?(sessionWorkspaceSnapshot, sessionInspectorSnapshot)
        refreshActiveSessionHarness()

        let history = (try? await catalogService.loadConversationHistory(sessionID: sessionID)) ?? [:]
        onConversationHistoryLoaded?(history)

        let logRecords = (try? await catalogService.loadSessionLogRecords(sessionID: sessionID)) ?? []
        emittedLogRecords = logRecords
        onSessionLogsReplaced?(logRecords)

        await refreshActiveSessionChanges()
        await refreshActiveSessionArtifacts()
        await refreshSidebarCatalog()
    }

    // MARK: - Обработка событий из AgentEventBus

    /// Идемпотентно обрабатывает событие из `AgentEventBus` на `@MainActor`.
    public func handleSessionEvent(_ event: AgentSessionEvent) {
        guard processedEventIDs.insert(event.id).inserted else {
            return
        }

        switch event.payload {
        case let .sessionStarted(authority):
            activeAuthority = authority
            profileStore.lastActiveSessionID = authority.sessionID
            onActiveAuthorityDidChange?(activeAuthority, projects)

        case let .hookExecuted(decision, _):
            lastHookDecisions.append(decision)

        case let .logEmitted(record):
            emittedLogRecords.append(record)
            onLogRecordEmitted?(record)

        case let .fileChanged(directoryPath, fileName, kind, addedLines, deletedLines):
            let updatedItem = AgentChangedFileItem(
                id: event.id,
                directoryPath: directoryPath,
                fileName: fileName,
                kind: kind,
                addedLines: addedLines,
                deletedLines: deletedLines,
                timestamp: event.timestamp,
                actorTag: event.actorTag,
                workspaceRootPath: activeAuthority?.rootDirectoryPath
            )
            revertedPathsBySession[event.sessionID]?.remove(updatedItem.relativePath)
            var currentMap = Dictionary(
                uniqueKeysWithValues: activeSessionChangedFiles.map { ($0.relativePath, $0) }
            )
            currentMap[updatedItem.relativePath] = updatedItem
            activeSessionChangedFiles = AgentChangedFileItem.sortDeterministically(Array(currentMap.values))
            onSessionChangesReplaced?(activeSessionChangedFiles)

        case let .artifactProduced(fileName, kind, artifactFilePath, byteCount, sha256Hex):
            let updatedItem = AgentArtifactItem(
                id: event.id,
                fileName: fileName,
                kind: kind,
                timestamp: event.timestamp,
                actorTag: event.actorTag,
                artifactFilePath: artifactFilePath,
                byteCount: byteCount,
                sha256Hex: sha256Hex
            )
            var currentMap = Dictionary(
                uniqueKeysWithValues: activeSessionArtifacts.map { ($0.runtimeIdentityKey, $0) }
            )
            if let existing = currentMap[updatedItem.runtimeIdentityKey] {
                currentMap[updatedItem.runtimeIdentityKey] = existing.mergingRuntimeState(from: updatedItem)
            } else {
                currentMap[updatedItem.runtimeIdentityKey] = updatedItem
            }
            activeSessionArtifacts = AgentArtifactItem.sortDeterministically(Array(currentMap.values))
            onSessionArtifactsReplaced?(activeSessionArtifacts)

        case let .artifactRemoved(fileName, kind):
            let key = AgentArtifactItem.runtimeIdentityKey(kind: kind, fileName: fileName)
            activeSessionArtifacts.removeAll { $0.runtimeIdentityKey == key }
            onSessionArtifactsReplaced?(activeSessionArtifacts)

        case .userPromptSubmitted, .agentResponseEmitted, .subagentSpawned:
            break
        }
    }
}
