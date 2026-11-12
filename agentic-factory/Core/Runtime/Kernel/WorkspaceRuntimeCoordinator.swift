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
    let profileStore: any AppProfileStoring
    let modelCatalogStore: any LLMModelCatalogStoring
    let agentCatalogStore: any AgentCatalogStoring
    let keychainStore: any LLMKeychainStoring
    public let mcpKeychainStore: any MCPKeychainStoring
    public let mcpSessionPool: any MCPSessionPooling
    public let mcpConfigWriter: any MCPConnectorConfigWriting
    public let mcpResourceAttachmentService: any MCPResourceAttaching
    public let mcpDisclosureCompiler: MCPProgressiveDisclosureCompiler
    let llmClient: any LLMStreamingClientProtocol
    let decisionsClient: any LLMDecisionsClientProtocol
    let toolDispatcher: any AgentToolDispatching
    let promptBuilder: HarnessSystemPromptBuilder
    private let changesScanner: any WorkspaceChangesScanning
    private let diffProvider: any WorkspaceFileDiffProviding
    private let revertService: any WorkspaceChangesReverting
    let harnessScanner: any WorkspaceHarnessScanning
    private let contextGraphScanner: any WorkspaceContextGraphScanning
    let homeDirectoryURL: URL
    let defaultSceneStateFileURL: URL
    public let systemHarnessProvider: any SystemHarnessProviding
    public let slashCommandCatalogService: any SlashCommandCatalogProviding
    public let harnessLearningWriter: any HarnessLearningWriting
    public let compactionService: any SessionContextCompacting
    public let cancellationRegistry: AgentTurnCancellationRegistry
    public let subagentWorkingContextTracker: SubagentWorkingContextTracker
    public let atMentionCatalogService: any AtMentionCatalogProviding
    public let atMentionContextResolver: any AtMentionContextResolving
    public let egressProxyService: any SandboxEgressProxying
    public let commandPermissionGate: any CommandPermissionGating
    public let microVMImageStore: any MicroVMImageStoring
    public let microVMStandbyPool: any MicroVMStandbyPooling
    public let sandboxTierRouter: any SandboxTierRouting
    public let shadowDryRunService: any ShadowWorkspaceDryRunning
    public let browserSessionRegistry: BrowserSessionRegistry
    private let telemetrySinkID: String

    /// Текущий активный паспорт полномочий рабочей области (`Scratch 0o700` или `Project Folder`).
    public private(set) var activeAuthority: WorkspaceAuthority?

    /// Идентификатор текущей активной сессии разговора.
    public var activeSessionID: UUID? {
        activeAuthority?.sessionID
    }

    /// Зарегистрированные проекты из `~/.mcp-coop/config/projects/`.
    public private(set) var projects: [ProjectResourceConfig] = []

    /// Актуальная конфигурация текущего открытого проекта из `projects` по каноническому `projectRootDirectoryPath` (`nil` для `Scratch`-сессии или отсутствующей сессии — `AC-13`, `100% DRY`).
    public var activeProjectConfig: ProjectResourceConfig? {
        guard let authority = activeAuthority, !authority.mode.isScratch else {
            return nil
        }
        let targetCanonicalPath = Self.canonicalDirectoryPath(authority.projectRootDirectoryPath)
        return projects.first { config in
            Self.canonicalDirectoryPath(config.rootDirectoryPath) == targetCanonicalPath
        }
    }

    /// Манифесты всех сессий из `~/.mcp-coop/sessions/`.
    public private(set) var sessionManifests: [AgentSessionManifest] = []

    /// Текущая конфигурация каталога моделей LLM и цепочек фолбэка (`~/.mcp-coop/config/models.json` — `AC-2`).
    public private(set) var modelCatalogConfiguration = LLMModelCatalogConfiguration()

    /// Текущая конфигурация каталога манифестов агентов (`~/.mcp-coop/config/agents.json` — `AC-2`, `AC-3`).
    public private(set) var agentCatalogConfiguration = AgentCatalogConfiguration.defaultSquadConfiguration()

    /// Актуальный слепок обнаруженного каталога харнеса (`Global` + `Local` — `AC-1..AC-8`).
    public private(set) var activeHarnessCatalog: HarnessCatalogSnapshot = .empty

    /// Актуальный слепок графа контекста в оперативной памяти (`In-Memory Context Graph + AST` — `AC-1..AC-9`).
    public private(set) var activeContextGraph: ContextGraphSnapshot = .empty

    /// Дефолтное состояние сцены (`Workspace` + `Inspector`), сохранённое на диске для восстановления кликов даже без активного чата (`AC-6`).
    public internal(set) var defaultSceneStateConfiguration = PersistedSceneStateConfiguration()

    /// Накопленные за время жизни координатора записи логов рантайма.
    public internal(set) var emittedLogRecords: [AgentRuntimeLogRecord] = []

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

    /// Актуальные снимки телеметрии расхода токенов по каждому агенту активной сессии (`AC-2..AC-6`).
    public private(set) var activeSessionTelemetryByAgent: [AgentActorTag: AgentSessionTelemetrySnapshot] = [:]

    /// Колбэк синхронизации снимков телеметрии расхода токенов с `WorkspaceViewModel` (`AC-2..AC-6`).
    public var onSessionTelemetryDidChange: (([AgentActorTag: AgentSessionTelemetrySnapshot], UUID) -> Void)?

    /// Колбэк изменения статуса потоковой генерации ответа для агента (`actorTag`, `isStreaming`, `failureStatus` — `AC-8`).
    public var onStreamingStateChanged: ((AgentActorTag, Bool, InfoTileStatus?) -> Void)?

    /// Колбэк переключения активного когнитивного модуля (`[THK]`, `[DEC]`, `[EXC]`) для вращения соответствующей плитки в `Workspace -> Pipeline` (`SDD AC-8`).
    public var onActiveCognitiveModuleChanged: ((AgentActorTag, AgentModelModuleKind) -> Void)?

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

    /// Живые слепки подключений и интроспекции MCP-серверов (`serverID -> MCPServerSessionSnapshot` — `AC-1`, `AC-10`, `AC-11`).
    public internal(set) var mcpServerSnapshots: [String: MCPServerSessionSnapshot] = [:]

    /// Активный липкий режим Slash-команды (`Sticky Read-Only` для `/plan` или `/grill-me`) по коду агента (`AC-5`).
    public internal(set) var activeStickyModeByAgent: [String: SessionStickySlashMode] = [:]

    /// Ожидающий подтверждения пользователем черновик сохранения навыка или правила `/learn` (`AC-9`).
    public internal(set) var pendingLearnProposal: HarnessLearnProposal? = nil

    /// Активный запрос эскалации от MCP-сервера (`Elicitation` / `Sampling`) для отображения баннера подтверждения в `Workspace` (`AC-9`).
    public internal(set) var activeMCPEscalationRequest: MCPUserEscalationRequest?

    /// Колбэк синхронизации живых статусов MCP-серверов с `WorkspaceViewModel` и `Settings` (`AC-10`, `AC-11`).
    public var onMCPServerSnapshotsDidChange: (([String: MCPServerSessionSnapshot]) -> Void)?

    /// Колбэк уведомления об изменении активного баннера эскалации MCP (`AC-9`).
    public var onMCPEscalationRequestDidChange: ((MCPUserEscalationRequest?) -> Void)?

    /// Колбэк синхронизации доступных команд `/` с палитрой в `PromptComposerViewModel` (`AC-1..AC-3`).
    public var onAvailableSlashCommandsDidChange: (([AgentActorTag: [SlashCommandDescriptor]]) -> Void)?

    /// Колбэк изменения активных режимов `Sticky Read-Only` для чипа в `PromptComposer` (`AC-5`).
    public var onActiveStickyModesDidChange: (([String: SessionStickySlashMode]) -> Void)?

    /// Колбэк уведомления об изменении ожидающего предложения `/learn` для баннера хоста (`AC-9`).
    public var onPendingLearnProposalDidChange: ((HarnessLearnProposal?) -> Void)?

    /// Колбэк обновления метаданных завершённого хода (очищенный Markdown, вопрос /grill-me, признак Proceed) (`AC-6, AC-7`).
    public var onAgentTurnMetadataResolved: ((AgentActorTag, UUID, String, InteractiveGrillQuestionPayload?, Bool) -> Void)?

    /// Колбэк уведомления о записи семантического чекпоинта `/compact` для отображения разделителя в `AgentOutput` (`AC-10`).
    public var onCompactionCheckpointRecorded: ((AgentActorTag, ConversationMessage) -> Void)?

    /// Колбэк синхронизации состояний жизненного цикла резидентных саб-агентов (`Sleep`, `Working`, `Standby`, `Stopped`) с `WorkspaceViewModel` (`Contract §3.4`, `AC-2`, `AC-3`).
    public var onSubagentStatesDidChange: (([AgentActorTag: SubagentLifecycleState]) -> Void)?

    /// Колбэк синхронизации активных рабочих контекстов резидентных саб-агентов с `WorkspaceViewModel` (`Contract §3.4`, `AC-10`).
    public var onSubagentWorkingContextsDidChange: (([AgentActorTag: SubagentWorkingContextSnapshot]) -> Void)?

    /// Актуальный снимок каталога @-меншенов по 7 контурам фабрики (AC-1, AC-2).
    public internal(set) var atMentionCatalogSnapshot: AtMentionCatalogSnapshot = .empty

    /// Колбэк синхронизации каталога @-меншенов с палитрой PromptComposer (AC-1..AC-3).
    public var onAtMentionCatalogDidChange: ((AtMentionCatalogSnapshot) -> Void)?

    /// Активный локальный режим разрешений терминала для текущей сессии (`con-runtime-local-permissions AC-1`, `AC-8`).
    public internal(set) var activeLocalPermissionMode: AgentLocalPermissionMode = .defaultValue

    /// Колбэк уведомления об изменении локального режима разрешений для селектора в `PromptAccessoryBarView` (`AC-1`, `AC-8`).
    public var onLocalPermissionModeDidChange: ((AgentLocalPermissionMode) -> Void)?

    /// Персистентная политика гибридной маршрутизации песочницы (`Seatbelt` vs `Micro-VM` — `con-runtime-microvm-shadow AC-5`, `AC-7`).
    public internal(set) var sandboxRoutingPolicy: SandboxRoutingPolicy = .defaultValue

    /// Текущий статус локального гостевого рантайма `Micro-VM` (`Not Installed` / `Downloading` / `Ready` / `Failed` — `AC-1`, `AC-7`).
    public internal(set) var microVMRuntimeStatus: MicroVMRuntimeStatus = .notInstalled

    /// Ожидающая подтверждения пользователем файловая дельта теневого прогона APFS CoW (`Apply` / `Discard` / `View Diff` — `AC-6`, `AC-8`).
    public internal(set) var pendingShadowExecutionDelta: ShadowExecutionDelta?

    /// Колбэк синхронизации выбранной политики маршрутизации песочницы с `Settings -> Execution & Security` (`AC-7`).
    public var onSandboxRoutingPolicyDidChange: ((SandboxRoutingPolicy) -> Void)?

    /// Колбэк реактивного обновления статуса и прогресса загрузки образа `Micro-VM` в `Settings` (`AC-1`, `AC-7`).
    public var onMicroVMStatusDidChange: ((MicroVMRuntimeStatus) -> Void)?

    /// Колбэк отображения или скрытия баннера ревью теневой файловой дельты в `Workspace` (`AC-8`).
    public var onPendingShadowDeltaDidChange: ((ShadowExecutionDelta?) -> Void)?

    /// Ожидающие подтверждения пользователем состояния `Human Handoff` браузера `[SA-4]` по `sessionID` (`con-runtime-hardened-browser AC-7`).
    public internal(set) var pendingBrowserHandoffBySession: [UUID: BrowserHumanHandoffState] = [:]

    /// Активное состояние `Human Handoff` браузера для текущей открытой сессии чата (`nil`, если передача управления не требуется — `AC-7`).
    public var activePendingBrowserHandoff: BrowserHumanHandoffState? {
        guard let sessionID = activeSessionID else { return nil }
        return pendingBrowserHandoffBySession[sessionID]
    }

    /// Колбэк отображения или скрытия баннера `Human Handoff` браузера в `Workspace` (`AC-7`).
    public var onPendingBrowserHandoffDidChange: ((BrowserHumanHandoffState?) -> Void)?

    /// Колбэк реактивного обновления верифицированных фактов `<browser_host_facts>` активной сессии браузера для `AgentBrowserModalView` (`AC-6`, `AC-8`).
    public var onBrowserHostFactsDidChange: ((BrowserHostFactsSnapshot?) -> Void)?

    var microVMStatusObservationTask: Task<Void, Never>?

    var activeEscalationContinuation: (id: UUID, continuation: CheckedContinuation<AgentEscalationResolution, Never>)?
    var queuedEscalationRequests: [(request: MCPUserEscalationRequest, continuation: CheckedContinuation<AgentEscalationResolution, Never>)] = []
    private var processedEventIDs: Set<UUID> = []
    private var emittedSecurityWarningsBySession: [UUID: Set<WorkspaceChangeSecurityWarning>] = [:]
    private var emittedArtifactWarningsBySession: [UUID: Set<AgentArtifactSecurityWarning>] = [:]
    private var revertedPathsBySession: [UUID: Set<String>] = [:]
    internal var pendingWorkspaceSnapshotBySession: [UUID: SessionWorkspaceSnapshot] = [:]
    internal var pendingInspectorSnapshotBySession: [UUID: SessionInspectorSnapshot] = [:]
    private var manifestPersistenceTask: Task<Void, Never>?

    public init(
        kernel: AgentKernel = AgentKernel(),
        profileStore: (any AppProfileStoring)? = nil,
        modelCatalogStore: any LLMModelCatalogStoring = ModelCatalogStore(),
        agentCatalogStore: any AgentCatalogStoring = AgentCatalogStore(),
        keychainStore: (any LLMKeychainStoring)? = nil,
        mcpKeychainStore: (any MCPKeychainStoring)? = nil,
        mcpSessionPool: (any MCPSessionPooling)? = nil,
        mcpConfigWriter: any MCPConnectorConfigWriting = HarnessMCPConfigWriter(),
        mcpResourceAttachmentService: (any MCPResourceAttaching)? = nil,
        mcpDisclosureCompiler: MCPProgressiveDisclosureCompiler = MCPProgressiveDisclosureCompiler(),
        systemHarnessProvider: (any SystemHarnessProviding)? = nil,
        slashCommandCatalogService: (any SlashCommandCatalogProviding)? = nil,
        atMentionCatalogService: (any AtMentionCatalogProviding)? = nil,
        atMentionContextResolver: (any AtMentionContextResolving)? = nil,
        harnessLearningWriter: (any HarnessLearningWriting)? = nil,
        compactionService: (any SessionContextCompacting)? = nil,
        llmClient: (any LLMStreamingClientProtocol)? = nil,
        decisionsClient: (any LLMDecisionsClientProtocol)? = nil,
        toolDispatcher: (any AgentToolDispatching)? = nil,
        egressProxyService: (any SandboxEgressProxying)? = nil,
        commandPermissionGate: (any CommandPermissionGating)? = nil,
        microVMImageStore: (any MicroVMImageStoring)? = nil,
        microVMStandbyPool: (any MicroVMStandbyPooling)? = nil,
        sandboxTierRouter: (any SandboxTierRouting)? = nil,
        shadowDryRunService: (any ShadowWorkspaceDryRunning)? = nil,
        browserSessionRegistry: BrowserSessionRegistry? = nil,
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
        let isSlashUITestMock = SandboxTokens.isTestSlashMockModeEnabled
        let resolvedKeychainStore: any LLMKeychainStoring = keychainStore
            ?? (isSlashUITestMock ? UITestSlashMockBootstrap.makePreseededKeychainStore() : MacOSKeychainService())
        let resolvedLLMClient: any LLMStreamingClientProtocol = llmClient
            ?? (isSlashUITestMock ? UITestSlashMockLLMStreamingClient() : URLSessionLLMStreamingClient())
        let resolvedDecisionsClient: any LLMDecisionsClientProtocol = decisionsClient ?? URLSessionLLMDecisionsClient()
        let resolvedMCPKeychain: any MCPKeychainStoring = mcpKeychainStore
            ?? (resolvedKeychainStore as? any MCPKeychainStoring)
            ?? MacOSKeychainService()
        let resolvedSessionPool: any MCPSessionPooling = mcpSessionPool ?? MCPSessionPool(keychain: resolvedMCPKeychain)
        let resolvedAttachmentService: any MCPResourceAttaching = mcpResourceAttachmentService
            ?? MCPResourceAttachmentService(sessionPool: resolvedSessionPool, artifactStore: kernel.artifactStore)
        let resolvedSystemHarnessProvider = systemHarnessProvider ?? DefaultSystemHarnessProvider.shared
        let resolvedCancellationRegistry = AgentTurnCancellationRegistry()
        let resolvedWorkingContextTracker = SubagentWorkingContextTracker()
        let coordinatorBox = WeakWorkspaceCoordinatorBox()
        let resolvedProfileStore: any AppProfileStoring = profileStore ?? AppProfileStore.shared
        let resolvedEgressProxyService: any SandboxEgressProxying = egressProxyService ?? SandboxEgressProxyService()
        let resolvedMicroVMImageStore: any MicroVMImageStoring = microVMImageStore ?? MicroVMImageStore.shared
        let resolvedMicroVMStandbyPool: any MicroVMStandbyPooling = microVMStandbyPool ?? MicroVMStandbyPool.shared
        let resolvedTierRouter: any SandboxTierRouting = sandboxTierRouter ?? SandboxTierRouter()
        let resolvedShadowDryRunService: any ShadowWorkspaceDryRunning = shadowDryRunService ?? ShadowWorkspaceDryRunService.shared
        let resolvedSandboxExecutor = SandboxProcessRunner(
            microVMBackend: MicroVMSandboxBackend(
                imageStore: resolvedMicroVMImageStore,
                standbyPool: resolvedMicroVMStandbyPool
            )
        )
        let resolvedPermissionGate: any CommandPermissionGating = commandPermissionGate ?? Self.makeDefaultCommandPermissionGate(
            box: coordinatorBox,
            keychainStore: resolvedKeychainStore,
            decisionsClient: resolvedDecisionsClient,
            rateLimitCoordinator: kernel.rateLimitCoordinator,
            homeDirectoryURL: homeDirectoryURL
        )
        let proxyEndpointProvider: @Sendable () async -> SandboxEgressProxyEndpoint? = {
            guard let coordinator = await MainActor.run(body: { coordinatorBox.coordinator }) else {
                return nil
            }
            return await coordinator.ensureEgressProxyEndpoint()
        }
        let routingContextProvider: RunCommandToolExecutor.RoutingContextProvider = { [resolvedMicroVMImageStore] in
            let policy = await MainActor.run {
                coordinatorBox.coordinator?.sandboxRoutingPolicy ?? .defaultValue
            }
            let isReady = await resolvedMicroVMImageStore.currentStatus().isReady
            return (policy, isReady)
        }
        let shadowStagedHandler: RunCommandToolExecutor.ShadowDeltaHandler = { delta in
            guard let coordinator = await MainActor.run(body: { coordinatorBox.coordinator }) else { return }
            await coordinator.stagePendingShadowDelta(delta)
        }
        let shadowAutoCommittedHandler: RunCommandToolExecutor.ShadowDeltaHandler = { delta in
            guard let coordinator = await MainActor.run(body: { coordinatorBox.coordinator }) else { return }
            await coordinator.handleAutoCommittedShadowDelta(delta)
        }

        let resolvedBrowserSessionRegistry = browserSessionRegistry ?? BrowserSessionRegistry(
            egressProxyService: resolvedEgressProxyService,
            egressProxyEndpointProvider: proxyEndpointProvider,
            artifactStore: kernel.artifactStore
        )

        let resolvedToolDispatcher: any AgentToolDispatching
        if let toolDispatcher {
            resolvedToolDispatcher = toolDispatcher
        } else {
            let uiBridge = Self.makeSubagentUIBridge(
                box: coordinatorBox,
                fallbackHarnessProvider: resolvedSystemHarnessProvider
            )
            let subagentOrchestrator = SubagentOrchestrationService(
                kernel: kernel,
                keychainStore: resolvedKeychainStore,
                llmClient: resolvedLLMClient,
                decisionsClient: resolvedDecisionsClient,
                systemHarnessProvider: resolvedSystemHarnessProvider,
                promptBuilder: promptBuilder,
                mcpSessionPool: resolvedSessionPool,
                mcpDisclosureCompiler: mcpDisclosureCompiler,
                cancellationRegistry: resolvedCancellationRegistry,
                workingContextTracker: resolvedWorkingContextTracker,
                uiBridge: uiBridge,
                permissionGate: resolvedPermissionGate,
                egressProxyEndpointProvider: proxyEndpointProvider,
                browserSessionRegistry: resolvedBrowserSessionRegistry
            )
            resolvedToolDispatcher = AgentToolDispatcher(
                mcpToolExecutor: MCPToolCallExecutor(
                    sessionPool: resolvedSessionPool,
                    disclosureCompiler: mcpDisclosureCompiler
                ),
                subagentOrchestrator: subagentOrchestrator,
                systemHarnessProvider: resolvedSystemHarnessProvider,
                permissionGate: resolvedPermissionGate,
                egressProxyEndpointProvider: proxyEndpointProvider,
                sandboxExecutor: resolvedSandboxExecutor,
                tierRouter: resolvedTierRouter,
                routingContextProvider: routingContextProvider,
                shadowDryRunService: resolvedShadowDryRunService,
                onShadowDeltaStaged: shadowStagedHandler,
                onShadowDeltaAutoCommitted: shadowAutoCommittedHandler,
                browserSessionRegistry: resolvedBrowserSessionRegistry
            )
        }
        let resolvedSlashCatalogService = slashCommandCatalogService ?? SlashCommandCatalogService(harnessProvider: resolvedSystemHarnessProvider)
        let resolvedLearningWriter = harnessLearningWriter ?? HarnessLearningWriter()
        let resolvedCompactionService = compactionService ?? SessionContextCompactionService(
            llmClient: resolvedLLMClient,
            rateLimitCoordinator: kernel.rateLimitCoordinator
        )

        self.kernel = kernel
        self.profileStore = resolvedProfileStore
        self.modelCatalogStore = modelCatalogStore
        self.agentCatalogStore = agentCatalogStore
        self.keychainStore = resolvedKeychainStore
        self.mcpKeychainStore = resolvedMCPKeychain
        self.mcpSessionPool = resolvedSessionPool
        self.mcpConfigWriter = mcpConfigWriter
        self.mcpResourceAttachmentService = resolvedAttachmentService
        self.mcpDisclosureCompiler = mcpDisclosureCompiler
        self.systemHarnessProvider = resolvedSystemHarnessProvider
        self.slashCommandCatalogService = resolvedSlashCatalogService
        let resolvedAtMentionCatalogService = atMentionCatalogService ?? AtMentionCatalogService()
        self.atMentionCatalogService = resolvedAtMentionCatalogService
        self.atMentionContextResolver = atMentionContextResolver ?? AtMentionContextResolver(
            mcpResourceReader: { [resolvedSessionPool] serverID, uri, workspaceAuthority in
                let payload = try await resolvedSessionPool.readResource(
                    serverID: serverID,
                    uri: uri,
                    workspaceAuthority: workspaceAuthority
                )
                return String(data: payload.data, encoding: .utf8)
                    ?? "[Binary MCP Resource: \(payload.suggestedFileName), \(payload.data.count) bytes]"
            }
        )
        self.harnessLearningWriter = resolvedLearningWriter
        self.compactionService = resolvedCompactionService
        self.cancellationRegistry = resolvedCancellationRegistry
        self.subagentWorkingContextTracker = resolvedWorkingContextTracker
        self.egressProxyService = resolvedEgressProxyService
        self.commandPermissionGate = resolvedPermissionGate
        self.microVMImageStore = resolvedMicroVMImageStore
        self.microVMStandbyPool = resolvedMicroVMStandbyPool
        self.sandboxTierRouter = resolvedTierRouter
        self.shadowDryRunService = resolvedShadowDryRunService
        self.browserSessionRegistry = resolvedBrowserSessionRegistry
        self.sandboxRoutingPolicy = resolvedProfileStore.sandboxRoutingPolicy
        self.llmClient = resolvedLLMClient
        self.decisionsClient = resolvedDecisionsClient
        self.toolDispatcher = resolvedToolDispatcher
        self.promptBuilder = promptBuilder
        self.changesScanner = changesScanner
        self.diffProvider = diffProvider
        self.revertService = revertService
        self.harnessScanner = harnessScanner
        self.contextGraphScanner = contextGraphScanner
        self.homeDirectoryURL = homeDirectoryURL
        self.defaultSceneStateFileURL = defaultSceneStateFileURL
        var initialModelCatalog = Self.readModelCatalog(from: modelCatalogStore)
        if isSlashUITestMock, initialModelCatalog.models.isEmpty {
            let mockCatalog = UITestSlashMockBootstrap.makeMockModelCatalogConfiguration()
            try? modelCatalogStore.saveCatalogConfiguration(mockCatalog)
            try? resolvedKeychainStore.saveAPIKey(
                UITestSlashMockTokens.mockAPIKey,
                forModelID: UITestSlashMockBootstrap.mockModelID
            )
            initialModelCatalog = mockCatalog
        }
        self.modelCatalogConfiguration = initialModelCatalog
        self.agentCatalogConfiguration = Self.readAgentCatalog(
            from: agentCatalogStore,
            systemHarnessProvider: resolvedSystemHarnessProvider
        )
        let initialSceneState = Self.readDefaultSceneState(from: defaultSceneStateFileURL)
        self.defaultSceneStateConfiguration = initialSceneState
        self.activeLocalPermissionMode = initialSceneState.workspaceSnapshot?.localPermissionMode ?? .defaultValue
        self.onLogRecordEmitted = onLogRecordEmitted
        self.telemetrySinkID = "\(Self.telemetrySinkIDPrefix)\(UUID().uuidString)"
        coordinatorBox.coordinator = self

        let mainActorHandler: @MainActor @Sendable (AgentSessionEvent) -> Void = { [weak self] event in
            self?.handleSessionEvent(event)
        }
        let sink = KnowledgeBaseIndexingSink(id: telemetrySinkID) { event in
            await mainActorHandler(event)
        }
        kernel.eventBus.registerKnowledgeBaseSink(sink)
        configureMCPEscalationHandlerIfNeeded()
        configureLocalPermissionsAndProxyHandlers(using: coordinatorBox)
        configureMicroVMAndShadowHandlers()
        configureBrowserSandboxHandlers()
        recomputeAtMentionCatalogSnapshot()
    }

    // MARK: - Управление каталогом агентов, манифестов и обнаружением харнеса (AC-1..AC-8)

    /// Загружает конфигурацию каталога агентов из `agents.json` и синхронизирует UI (`AC-3`).
    public func loadAgentCatalog() {
        agentCatalogConfiguration = Self.readAgentCatalog(
            from: agentCatalogStore,
            systemHarnessProvider: systemHarnessProvider
        )
        onAgentCatalogDidChange?(agentCatalogConfiguration)
    }

    /// Сохраняет или обновляет манифест агента в `agents.json` и уведомляет UI (`AC-2`, `AC-3`).
    public func upsertAgentManifest(_ manifest: AgentManifestDescriptor) {
        mutateAgentCatalog { $0.upsertAgent(manifest) }
    }

    /// Сканирует глобальный (`~/.mcp-coop/`) и локальный (папка активного проекта/сессии) харнес (`Rules`, `Skills`, `Hooks`, `MCP`),
    /// синхронизирует привязки всего отряда (`[MA]` + `[SA-1..N]`) в `agents.json` и уведомляет `WorkspaceViewModel` (`AC-1`, `AC-6`, `AC-7`, `AC-8`, `AC-9`).
    public func refreshActiveSessionHarness() {
        let scannedCatalog = harnessScanner.scanHarness(
            workspaceAuthority: activeAuthority,
            homeDirectoryURL: homeDirectoryURL
        )
        activeHarnessCatalog = scannedCatalog

        syncSquadHarnessBindings(from: scannedCatalog)
        onHarnessCatalogDidChange?(scannedCatalog)
        refreshActiveSessionContextGraph()
        scheduleMCPRuntimeSync()
        notifyAvailableSlashCommandsChanged()
    }

    /// Возвращает упорядоченный список доступных команд `/` для указанного агента (`AC-1, AC-2`).
    public func availableSlashCommands(for actorTag: AgentActorTag = .mainAgent) -> [SlashCommandDescriptor] {
        let manifest = agentCatalogConfiguration.manifest(for: actorTag)
        let disabledIDs = Set(manifest.disabledHarnessIDs)
        return slashCommandCatalogService.availableCommands(
            harnessCatalog: activeHarnessCatalog,
            disabledHarnessIDs: disabledIDs
        )
    }

    /// Уведомляет подписчиков об обновлении перечня доступных команд `/` (`AC-1, AC-2`).
    public func notifyAvailableSlashCommandsChanged() {
        var commandsByAgent: [AgentActorTag: [SlashCommandDescriptor]] = [:]
        for agent in systemHarnessProvider.declaredSquadAgents {
            commandsByAgent[agent] = availableSlashCommands(for: agent)
        }
        onAvailableSlashCommandsDidChange?(commandsByAgent)
    }

    /// Сканирует `.context/` активной рабочей области в оперативную память, выполняет `Swift AST`-анализ и валидацию и уведомляет UI (`AC-1`, `AC-3`, `AC-9`).
    public func refreshActiveSessionContextGraph() {
        let scannedGraph = contextGraphScanner.scanContextGraph(workspaceAuthority: activeAuthority)
        activeContextGraph = scannedGraph
        onContextGraphDidChange?(scannedGraph)
        recomputeAtMentionCatalogSnapshot()
    }

    /// Перезагружает снимки телеметрии расхода токенов активной сессии из `JSONLTelemetryStore` и синхронизирует `WorkspaceViewModel` (`AC-2..AC-6`).
    public func refreshActiveSessionTelemetry(activeRunningTurn: AgentTelemetryTurnSummary? = nil) async {
        guard let sessionID = activeSessionID else {
            activeSessionTelemetryByAgent = [:]
            onSessionTelemetryDidChange?([:], UUID())
            return
        }
        var snapshots = await kernel.loadSessionTelemetrySnapshots(
            sessionID: sessionID,
            agents: systemHarnessProvider.declaredSquadAgents
        )
        if let activeRunningTurn {
            let activeRecords = snapshots[activeRunningTurn.agentActor]?.turns.flatMap(\.steps) ?? []
            snapshots[activeRunningTurn.agentActor] = AgentSessionTelemetrySnapshot.rebuilding(
                sessionID: sessionID,
                agentActor: activeRunningTurn.agentActor,
                from: activeRecords,
                activeRunningTurn: activeRunningTurn
            )
        }
        activeSessionTelemetryByAgent = snapshots
        onSessionTelemetryDidChange?(snapshots, sessionID)
    }

    /// Возвращает канонический путь к Markdown-файлу узла графа контекста по его `nodeID` (`AC-8`).
    public func canonicalContextNodeFilePath(for nodeID: String) -> String? {
        activeContextGraph.resolveNode(matching: nodeID)?.canonicalFilePath
    }

    /// Обновляет множество явно отключённых идентификаторов харнеса для указанного агента и сохраняет актуальные привязки в `agents.json` (`AC-6`, `AC-7`, `AC-8`, `AC-9`).
    public func setHarnessDisabledIDs(
        _ disabledIDs: Set<String>,
        for actorTag: AgentActorTag = .mainAgent
    ) {
        let roleSpec = systemHarnessProvider.roleSpec(for: actorTag)
        let explicitSnapshotMap = (actorTag == .mainAgent)
            ? (activeSessionID.flatMap { pendingWorkspaceSnapshotBySession[$0]?.disabledHarnessIDsByAgent }
                ?? defaultSceneStateConfiguration.workspaceSnapshot?.disabledHarnessIDsByAgent)
            : nil

        mutateAgentCatalog { catalog in
            applyRoleFilteredHarnessBindings(
                from: activeHarnessCatalog,
                disabledHarnessIDs: disabledIDs,
                spec: roleSpec,
                in: &catalog
            )
            if actorTag == .mainAgent {
                for spec in systemHarnessProvider.declaredSquadSpecs where spec.actorTag.isSubAgent {
                    guard explicitSnapshotMap?[spec.actorTag.code] == nil else { continue }
                    applyRoleFilteredHarnessBindings(
                        from: activeHarnessCatalog,
                        disabledHarnessIDs: disabledIDs,
                        spec: spec,
                        in: &catalog
                    )
                }
            }
        }
        notifyAvailableSlashCommandsChanged()
    }

    func mutateAgentCatalog(_ mutate: (inout AgentCatalogConfiguration) -> Void) {
        mutate(&agentCatalogConfiguration)
        try? agentCatalogStore.saveCatalogConfiguration(agentCatalogConfiguration)
        onAgentCatalogDidChange?(agentCatalogConfiguration)
    }

    private static func readAgentCatalog(
        from store: any AgentCatalogStoring,
        systemHarnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared
    ) -> AgentCatalogConfiguration {
        var config = (try? store.loadCatalogConfiguration())
            ?? .defaultSquadConfiguration(using: systemHarnessProvider)
        config.synchronizeSystemHarnessDefaults(using: systemHarnessProvider)
        return config
    }

    // MARK: - Управление каталогом моделей LLM и цепочками модулей [THK]/[DEC]/[EXC] (AC-2, AC-3, AC-4)

    /// Загружает конфигурацию каталога моделей из `models.json` и синхронизирует `WorkspaceViewModel`.
    public func loadModelCatalog() {
        modelCatalogConfiguration = Self.readModelCatalog(from: modelCatalogStore)
        onModelCatalogDidChange?(modelCatalogConfiguration)
    }

    private static func readModelCatalog(from store: any LLMModelCatalogStoring) -> LLMModelCatalogConfiguration {
        var config = (try? store.loadCatalogConfiguration()) ?? LLMModelCatalogConfiguration()
        config.normalizeStaleForeignDefaultChains()
        return config
    }

    /// Сохраняет или обновляет модель в `models.json`, при наличии непустого `apiKey` обновляет секрет в `Keychain` и уведомляет UI (`AC-2`, `AC-3`, `AC-12`).
    public func saveModel(_ descriptor: LLMModelDescriptor, apiKey: String) {
        if let nonEmptyKey = apiKey.trimmedNonEmpty {
            try? keychainStore.saveAPIKey(nonEmptyKey, forModelID: descriptor.id)
        }
        mutateModelCatalog { $0.upsertModel(descriptor) }
        syncActiveSessionModelChainsSnapshot()
    }

    /// Назначает указанную модель глобальной моделью по умолчанию (`Default` — `AC-3`, `AC-10`).
    public func setDefaultModel(id: UUID) {
        mutateModelCatalog { $0.setDefaultModel(id: id) }
        syncActiveSessionModelChainsSnapshot()
    }

    /// Удаляет модель из `models.json`, очищает её ключ из `Keychain` и удаляет ссылки из всех цепочек модулей (`AC-2`, `AC-3`).
    public func deleteModel(id: UUID) {
        try? keychainStore.deleteAPIKey(forModelID: id)
        mutateModelCatalog { $0.removeModel(id: id) }
        syncActiveSessionModelChainsSnapshot()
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
        syncActiveSessionModelChainsSnapshot()
    }

    private func syncActiveSessionModelChainsSnapshot() {
        let updatedChains = modelCatalogConfiguration.moduleChainsByAgent
        if defaultSceneStateConfiguration.workspaceSnapshot != nil {
            defaultSceneStateConfiguration.workspaceSnapshot?.moduleChainsByAgent = updatedChains
        }
        if let sessionID = activeSessionID {
            var snapshot = pendingWorkspaceSnapshotBySession[sessionID]
                ?? defaultSceneStateConfiguration.workspaceSnapshot
                ?? SessionWorkspaceSnapshot(selectedAgentCode: AgentActorTag.mainAgent.code)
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
        if let incomingSticky = snapshot.activeStickyModeByAgent {
            activeStickyModeByAgent = incomingSticky
            onActiveStickyModesDidChange?(activeStickyModeByAgent)
        }
        if let incomingMode = snapshot.localPermissionMode, incomingMode != activeLocalPermissionMode {
            activeLocalPermissionMode = incomingMode
            onLocalPermissionModeDidChange?(activeLocalPermissionMode)
        }
        enrichedSnapshot.activeStickyModeByAgent = activeStickyModeByAgent.isEmpty ? nil : activeStickyModeByAgent
        enrichedSnapshot.localPermissionMode = activeLocalPermissionMode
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

    internal func persistActiveStickyModesSnapshot() {
        guard let sessionID = activeSessionID else { return }
        var current = pendingWorkspaceSnapshotBySession[sessionID] ?? SessionWorkspaceSnapshot()
        current.activeStickyModeByAgent = activeStickyModeByAgent.isEmpty ? nil : activeStickyModeByAgent
        pendingWorkspaceSnapshotBySession[sessionID] = current
        scheduleManifestSnapshotPersistence()
    }

    internal func scheduleManifestSnapshotPersistence() {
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

    internal func flushPendingManifestUpdates() async {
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
            activeStickyModeByAgent = [:]
            activeLocalPermissionMode = defaultSceneStateConfiguration.workspaceSnapshot?.localPermissionMode ?? .defaultValue
            pendingLearnProposal = nil
            onActiveStickyModesDidChange?([:])
            onLocalPermissionModeDidChange?(activeLocalPermissionMode)
            onPendingLearnProposalDidChange?(nil)
            notifyActiveBrowserStateChanged()
            refreshActiveSessionHarness()
            notifyAvailableSlashCommandsChanged()
            await refreshActiveSessionTelemetry()
            notifySubagentStatesAndContextsChanged()
            onActiveAuthorityDidChange?(activeAuthority, projects)
            onSessionChangesReplaced?([])
            onSessionArtifactsReplaced?([])
            onSidebarCatalogDidChange?(projects, sessionManifests, activeSessionID)
            recomputeAtMentionCatalogSnapshot()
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
        await cancelAndResetSessionExecutionsIfNeeded(for: activeSessionID)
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
        await cancelAndResetSessionExecutionsIfNeeded(for: activeSessionID)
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
        mentions: [AtMentionAttachment] = [],
        actorTag: AgentActorTag = .mainAgent,
        activeHookTileIDs: [String] = [],
        customHooks: [AgentHookDescriptor] = []
    ) async throws -> [AgentHookDecision] {
        let wasUninitialized = (activeAuthority == nil)
        let contextSupplement = kernel.artifactStore.buildPromptContextSupplement(for: attachments)

        let parsedInvocation = SlashCommandInputParser.parse(
            prompt: prompt,
            catalog: availableSlashCommands(for: actorTag),
            harnessProvider: systemHarnessProvider,
            activeStickyMode: activeStickyModeByAgent[actorTag.code]
        )

        // Резолвинг контекста @-меншенов (AC-4..AC-7)
        let resolutionRequest = AtMentionResolutionRequest(
            promptText: prompt,
            explicitAttachments: mentions,
            catalogSnapshot: atMentionCatalogSnapshot,
            workspaceAuthority: activeAuthority,
            sessionID: activeSessionID,
            actorTag: actorTag,
            contextGraphMode: activeAuthority == nil ? .disabled : profileStore.contextGraphMode,
            contextGraphSnapshot: activeContextGraph,
            blocksMutatingToolsInTurn: parsedInvocation.blocksMutatingToolsInTurn
        )
        let atMentionResolution = await atMentionContextResolver.resolve(resolutionRequest)

        // Логирование предупреждений резолвера меншенов в Inspector -> Logs
        for warning in atMentionResolution.warnings {
            let logMessage: String = switch warning {
            case let .symlinkEscapeRejected(path):
                AppStrings.runtimeAtMentionSymlinkBlockedWarning(path: path)
            case let .protectedPathBlocked(path):
                AppStrings.runtimeAtMentionProtectedBlockedWarning(path: path)
            case let .nonexistentTarget(token):
                AppStrings.runtimeAtMentionNotFoundWarning(token: token)
            case let .readFailed(path, reason):
                AppStrings.runtimeAtMentionReadFailedWarning(path: path, reason: reason)
            case let .tokenBudgetExceeded(token, tokens):
                AppStrings.runtimeAtMentionBudgetExceededWarning(token: token, tokens: tokens)
            }
            let logRecord = AgentRuntimeLogRecord(level: .warning, actorTag: actorTag, message: logMessage)
            emittedLogRecords.append(logRecord)
            onLogRecordEmitted?(logRecord)
        }

        let mentionedContextSection = atMentionResolution.renderedMentionedContextXML.map { "\n\n" + $0 } ?? ""
        let effectivePromptForLLM = parsedInvocation.outboundUserMessageBody + contextSupplement + mentionedContextSection

        let (submittedEventID, decisions) = try await kernel.submitUserPrompt(
            parsedInvocation.visibleUserPrompt,
            attachments: attachments,
            mentions: atMentionResolution.resolvedAttachments,
            slashCommandSlug: parsedInvocation.explicitDescriptor?.slug,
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
            // Прогрев Контура #4 Read Cache для мгновенных кэш-стабов последующих read_file / query_context
            for entry in atMentionResolution.preloadedReadCacheEntries {
                kernel.readCacheStore.seedPreloadedRead(
                    sessionID: currentSessionID,
                    actorTag: actorTag,
                    toolName: entry.toolName,
                    targetKey: entry.targetKey,
                    content: entry.outputContent,
                    fileModificationGuardSHA256: entry.sha256Hex
                )
            }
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

        guard decisions.allSatisfy({ $0.isAllowed }) else {
            return decisions
        }

        // Ветка прямого действия ядра (/compact — AC-10)
        if parsedInvocation.explicitDescriptor?.executionStyle == .kernelAction {
            await executeSlashCompactionTurn(actorTag: actorTag, parsedInvocation: parsedInvocation)
            return decisions
        }

        // Вычисление следующего состояния липкого режима (Sticky Read-Only — AC-5)
        let nextSticky = SlashCommandInputParser.nextStickyModeAfterTurn(
            currentStickyMode: activeStickyModeByAgent[actorTag.code],
            parsedInvocation: parsedInvocation,
            turnMessageID: submittedEventID
        )
        if let nextSticky {
            activeStickyModeByAgent[actorTag.code] = nextSticky
        } else {
            activeStickyModeByAgent.removeValue(forKey: actorTag.code)
        }
        persistActiveStickyModesSnapshot()
        onActiveStickyModesDidChange?(activeStickyModeByAgent)

        let activeChain = modelCatalogConfiguration.resolvedActiveChain(for: actorTag, module: .thinking)
        if !activeChain.isEmpty {
            await executeThinkingStreamWithFallback(
                actorTag: actorTag,
                activeChain: activeChain,
                fallbackPromptText: effectivePromptForLLM,
                contextSupplement: contextSupplement + mentionedContextSection,
                currentTurnAttachments: attachments,
                activeHookTileIDs: activeHookTileIDs,
                customHooks: customHooks,
                parsedInvocation: parsedInvocation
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

    /// Откатывает историю диалога и (опционально) изменения файлов до выбранного хода пользователя (AC-3, AC-8).
    public func rollbackConversationToUserPrompt(
        messageID: UUID,
        actorTag: AgentActorTag = .mainAgent,
        revertFileChanges: Bool
    ) async {
        do {
            let squadAgents = systemHarnessProvider.declaredSquadAgents
            try await kernel.rollbackToUserPrompt(
                eventID: messageID,
                actorTag: actorTag,
                revertFileChanges: revertFileChanges
            )
            if let sessionID = activeSessionID {
                let updatedHistory = try await catalogService.loadConversationHistory(
                    sessionID: sessionID,
                    agents: squadAgents
                )
                onConversationHistoryLoaded?(updatedHistory)
                recomputeStickyModeFromHistory(updatedHistory[actorTag] ?? [], for: actorTag)

                let updatedLogs = try await catalogService.loadSessionLogRecords(
                    sessionID: sessionID,
                    agents: squadAgents
                )
                onSessionLogsReplaced?(updatedLogs)
            }
            await refreshActiveSessionTelemetry()
            if revertFileChanges {
                refreshActiveSessionContextGraph()
            }
            if let sessionID = activeSessionID {
                await rebuildAndNotifySubagentSessionState(for: sessionID)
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

    /// Обновляет статус доверия репозиторию (`isTrusted` — `AC-13`) для проекта `projectID`, синхронизирует массив `projects`,
    /// флаг `activeAuthority.isWorkspaceTrusted` и манифест активной сессии в `kernel`, немедленно пересканирует харнес и обновляет каталог `Sidebar`.
    public func setProjectTrust(_ isTrusted: Bool, for projectID: UUID) async {
        guard let updatedProject = try? catalogService.setProjectTrust(
            projectID: projectID,
            isTrusted: isTrusted
        ) else {
            return
        }
        projects = (try? catalogService.loadAllProjects()) ?? projects
        if !projects.contains(where: { $0.id == updatedProject.id }) {
            projects.insert(updatedProject, at: 0)
        }

        if let currentAuthority = activeAuthority,
           !currentAuthority.mode.isScratch,
           Self.canonicalDirectoryPath(currentAuthority.projectRootDirectoryPath)
               == Self.canonicalDirectoryPath(updatedProject.rootDirectoryPath) {
            let syncedAuthority = currentAuthority.updatingWorkspaceTrust(isTrusted)
            activeAuthority = syncedAuthority
            _ = try? await kernel.setActiveWorkspaceTrust(isTrusted)
        }

        onActiveAuthorityDidChange?(activeAuthority, projects)
        refreshActiveSessionHarness()
        await refreshSidebarCatalog()
    }

    /// Обновляет статус доверия репозиторию (`isTrusted` — `AC-13`) для активного проекта текущей сессии (`Workspace Trust Banner` / `Settings`).
    public func setActiveProjectTrust(_ isTrusted: Bool) async {
        guard let currentAuthority = activeAuthority, !currentAuthority.mode.isScratch else {
            return
        }
        if let existingProject = activeProjectConfig {
            await setProjectTrust(isTrusted, for: existingProject.id)
            return
        }
        guard let ensuredProject = try? catalogService.registerOrUpdateProject(
            at: currentAuthority.projectRootDirectoryURL,
            capabilities: currentAuthority.capabilities
        ) else {
            return
        }
        await setProjectTrust(isTrusted, for: ensuredProject.id)
    }

    /// Создаёт новую сессию, привязанную к указанному проекту, синхронизируя `isWorkspaceTrusted` с `ProjectResourceConfig.isTrusted` (`AC-4`, `AC-13`).
    @discardableResult
    public func startNewProjectSession(
        for project: ProjectResourceConfig,
        activeHookTileIDs: [String] = [],
        customHooks: [AgentHookDescriptor] = []
    ) async throws -> WorkspaceAuthority {
        let newSessionID = UUID()
        let syncedProject = resolveOrPersistProjectConfig(project)
        let rootURL = URL(fileURLWithPath: syncedProject.rootDirectoryPath, isDirectory: true)
        let projectAuthority = WorkspaceAuthority(
            sessionID: newSessionID,
            mode: .projectFolder(bookmarkData: nil, displayPath: syncedProject.rootDirectoryPath),
            rootDirectoryURL: rootURL,
            capabilities: syncedProject.capabilities,
            isWorkspaceTrusted: syncedProject.isTrusted
        )
        return try await startNewSession(
            sessionID: newSessionID,
            authority: projectAuthority,
            projectID: syncedProject.id,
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
        if activeSessionID != sessionID {
            await cancelAndResetSessionExecutionsIfNeeded(for: activeSessionID)
        }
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
        cancellationRegistry.cancelSession(id)
        subagentWorkingContextTracker.invalidateSession(id)
        await cleanupBrowserSessionState(for: id)
        if wasActiveSession {
            await kernel.cancelAllActiveTurnExecutions()
        }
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

    /// Перемещает `Scratch`-сессию в выбранный проект (`Move to Project` — `AC-7`, `AC-13`), синхронизируя статус доверия `isWorkspaceTrusted`.
    public func promoteScratchSession(
        id: UUID,
        to project: ProjectResourceConfig,
        activeHookTileIDs: [String] = []
    ) async {
        let syncedProject = resolveOrPersistProjectConfig(project)
        if let updatedManifest = try? await kernel.promoteSessionToProject(
            sessionID: id,
            targetProject: syncedProject
        ) {
            projects = (try? catalogService.loadAllProjects()) ?? projects
            if activeSessionID == id {
                activeAuthority = updatedManifest.authority.updatingWorkspaceTrust(syncedProject.isTrusted)
                _ = try? await kernel.setActiveWorkspaceTrust(syncedProject.isTrusted)
                onActiveAuthorityDidChange?(activeAuthority, projects)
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
        recomputeAtMentionCatalogSnapshot()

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
        kernel.readCacheStore.invalidateFile(sessionID: authority.sessionID, relativePath: fileItem.relativePath)
        let logMsg = AppStrings.runtimeChangesFileReverted(relativePath: fileItem.relativePath)
        try? await kernel.emitRuntimeLog(level: .info, actorTag: actorTag, message: logMsg)
        refreshActiveSessionContextGraph()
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
        kernel.readCacheStore.invalidateSession(authority.sessionID)
        let logMsg = AppStrings.runtimeChangesAllFilesReverted(count: revertedCount)
        try? await kernel.emitRuntimeLog(level: .info, actorTag: actorTag, message: logMsg)
        refreshActiveSessionContextGraph()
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
        recomputeAtMentionCatalogSnapshot()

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

    private func resolveOrPersistProjectConfig(_ project: ProjectResourceConfig) -> ProjectResourceConfig {
        if let loadedByID = try? catalogService.projectConfigStore.loadProjectConfig(id: project.id) {
            return loadedByID
        }
        if let loadedByPath = try? catalogService.projectConfigStore.findProjectConfig(matchingRootPath: project.rootDirectoryPath) {
            return loadedByPath
        }
        let rootURL = URL(fileURLWithPath: project.rootDirectoryPath, isDirectory: true)
        if let registered = try? catalogService.registerOrUpdateProject(
            at: rootURL,
            preferredID: project.id,
            capabilities: project.capabilities
        ) {
            if project.isTrusted,
               let trustedConfig = try? catalogService.setProjectTrust(projectID: registered.id, isTrusted: true) {
                return trustedConfig
            }
            return registered
        }
        return project
    }

    private func synchronizeActiveAuthorityTrustWithProjects() async {
        projects = (try? catalogService.loadAllProjects()) ?? projects
        guard let currentAuthority = activeAuthority,
              !currentAuthority.mode.isScratch,
              let matchingProject = activeProjectConfig else {
            return
        }
        if currentAuthority.isWorkspaceTrusted != matchingProject.isTrusted {
            activeAuthority = currentAuthority.updatingWorkspaceTrust(matchingProject.isTrusted)
            _ = try? await kernel.setActiveWorkspaceTrust(matchingProject.isTrusted)
        }
    }

    private func syncAuthorityTrustWithLoadedProjects(_ authority: WorkspaceAuthority) -> WorkspaceAuthority {
        guard !authority.mode.isScratch else {
            return authority
        }
        let targetCanonicalPath = Self.canonicalDirectoryPath(authority.projectRootDirectoryPath)
        guard let matchingProject = projects.first(where: {
            Self.canonicalDirectoryPath($0.rootDirectoryPath) == targetCanonicalPath
        }) else {
            return authority
        }
        return authority.updatingWorkspaceTrust(matchingProject.isTrusted)
    }

    nonisolated private static func canonicalDirectoryPath(_ rawPath: String) -> String {
        URL(fileURLWithPath: rawPath, isDirectory: true)
            .resolvingSymlinksInPath()
            .standardizedFileURL
            .path
    }

    private func replaySessionStateAndRefreshCatalog(for sessionID: UUID) async {
        await synchronizeActiveAuthorityTrustWithProjects()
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
        var normalizedConfig = modelCatalogConfiguration
        normalizedConfig.moduleChainsByAgent = restoredChains
        normalizedConfig.normalizeStaleForeignDefaultChains()
        if modelCatalogConfiguration.moduleChainsByAgent != normalizedConfig.moduleChainsByAgent {
            mutateModelCatalog {
                $0.moduleChainsByAgent = normalizedConfig.moduleChainsByAgent
            }
        } else {
            onModelCatalogDidChange?(modelCatalogConfiguration)
        }

        defaultSceneStateConfiguration = PersistedSceneStateConfiguration(
            workspaceSnapshot: sessionWorkspaceSnapshot,
            inspectorSnapshot: sessionInspectorSnapshot
        )
        Self.saveDefaultSceneState(defaultSceneStateConfiguration, to: defaultSceneStateFileURL)
        onSessionSceneStateLoaded?(sessionWorkspaceSnapshot, sessionInspectorSnapshot)
        activeStickyModeByAgent = sessionWorkspaceSnapshot?.activeStickyModeByAgent ?? [:]
        activeLocalPermissionMode = sessionWorkspaceSnapshot?.localPermissionMode ?? .defaultValue
        pendingLearnProposal = nil
        onActiveStickyModesDidChange?(activeStickyModeByAgent)
        onLocalPermissionModeDidChange?(activeLocalPermissionMode)
        onPendingLearnProposalDidChange?(nil)
        await clearStalePendingShadowDeltaIfNeeded(for: sessionID)
        notifyActiveBrowserStateChanged()
        refreshActiveSessionHarness()
        notifyAvailableSlashCommandsChanged()

        let squadAgents = systemHarnessProvider.declaredSquadAgents
        let history = (try? await catalogService.loadConversationHistory(
            sessionID: sessionID,
            agents: squadAgents
        )) ?? [:]
        onConversationHistoryLoaded?(history)

        let logRecords = (try? await catalogService.loadSessionLogRecords(
            sessionID: sessionID,
            agents: squadAgents
        )) ?? []
        emittedLogRecords = logRecords
        onSessionLogsReplaced?(logRecords)

        await refreshActiveSessionTelemetry()
        await rebuildAndNotifySubagentSessionState(for: sessionID)
        await refreshActiveSessionChanges()
        await refreshActiveSessionArtifacts()
        await refreshSidebarCatalog()
        recomputeAtMentionCatalogSnapshot()
    }

    // MARK: - Обработка событий из AgentEventBus

    /// Идемпотентно обрабатывает событие из `AgentEventBus` на `@MainActor`.
    public func handleSessionEvent(_ event: AgentSessionEvent) {
        guard processedEventIDs.insert(event.id).inserted else {
            return
        }

        switch event.payload {
        case let .sessionStarted(authority):
            activeAuthority = syncAuthorityTrustWithLoadedProjects(authority)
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

        case .subagentStateChanged:
            notifySubagentStatesAndContextsChanged()

        case .userPromptSubmitted, .agentResponseEmitted, .subagentSpawned, .cognitiveBranchTurnRecorded, .contextCompacted:
            break
        }
    }
}
