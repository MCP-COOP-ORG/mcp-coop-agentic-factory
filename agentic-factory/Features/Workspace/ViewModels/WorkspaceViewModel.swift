//
//  WorkspaceViewModel.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/ViewModels
//  Оркестрация графа состояния рабочей области (Workspace): список плиток агентов с Drag-and-Drop и Pin, изолированные сессии агентов с сохранением вкладок/плиток колонок/вывода/черновиков промпта, переменные количества и дескрипторы колонок (0...5) и геометрия сплитов (Clean Architecture / SOLID / DRY / KISS)
//  Навигация для ИИ (Related Files):
//  - Сессия агента: Features/Workspace/Models/WorkspaceAgentSession.swift
//  - Поток вывода сообщений: Features/AgentOutput/ViewModels/AgentOutputViewModel.swift
//  - Пул терминалов: Features/WorkspaceTerminal/Controller/WorkspaceTerminalSessionPool.swift
//  - Координатор рантайма: Core/Runtime/Kernel/WorkspaceRuntimeCoordinator.swift
//

import CoreGraphics
import Foundation
import Observation

/// ViewModel центральной рабочей области (`WorkspaceView`), координирующая граф зависимостей от выбранного агента:
/// 1. Постоянный локализованный заголовок `Workspace` (`AppStrings.workspaceTitle`) и заголовок панели `Agents` (`AppStrings.workspaceAgentsTitle`).
/// 2. Список универсальных информационных плиток агентов (`agentTileListState`) в левой панели `250pt` (`[MA]` жёстко закреплён `.pinnedLocked`, `[SA-1]`, `[SA-2]`, `[SA-3]` поддерживают `.configurable` пин и Drag-and-Drop) и текущий активный агент (`selectedAgent`).
/// 3. Изолированные в оперативной памяти сессии агентов (`WorkspaceAgentSession`):
///    - у каждого агента запоминается своя последняя открытая вкладка (`Pipeline / Harness / Context`), причём при запуске приложения у всех открыта `.pipeline`;
///    - у каждого агента сохраняются собственные списки плиток (`InfoTileListState<InfoTileEntity>`) во всех колонках (`Hooks`, `MCP`, `Models`, `Rules / Skills`, `Context`);
///    - у каждого агента сохраняется собственный поток сообщений (`AgentOutputViewModel`) и черновик ввода (`PromptComposerViewModel`).
/// 4. Переменные количества (`0...5`) и типизированные дескрипторы колонок (`WorkspaceTopColumnDescriptor`) в правой части верхней секции:
///    - `Pipeline`: `Hooks`, `MCP`, `Models`;
///    - `Harness`: `Rules / Skills`, `MCP`, `Hooks`;
///    - `Context`: `Context`.
/// 5. Геометрия разбиений: `70% Workspace / 30% Inspector`, `30% Top / 70% Bottom` и `250pt Agents / Remaining Right Columns`.
@Observable
@MainActor
public final class WorkspaceViewModel: WorkspaceCommandHandling {
    // MARK: - Константы и переменные количества колонок (0...5) для каждой секции верхней области Workspace

    /// Минимально допустимое количество колонок в правой верхней секции `Workspace` (`0`).
    nonisolated public static let minColumnCount: Int = ThemeDimensions.Workspace.minTopColumnCount
    /// Максимально допустимое количество колонок в правой верхней секции `Workspace` (`5`).
    nonisolated public static let maxColumnCount: Int = ThemeDimensions.Workspace.maxTopColumnCount
    /// Допустимый диапазон количества колонок (`0...5`) в правой части верхней секции `Workspace`.
    nonisolated public static let columnCountRange: ClosedRange<Int> = ThemeDimensions.Workspace.topColumnCountRange

    /// Количество колонок по умолчанию для секции `Pipeline` (`3`: `Hooks`, `MCP`, `Models`).
    nonisolated public static let defaultPipelineColumnCount: Int = WorkspaceTopTab.pipeline.defaultColumnKinds.count
    /// Количество колонок по умолчанию для секции `Harness` (`3`: `Rules / Skills`, `MCP`, `Hooks`).
    nonisolated public static let defaultHarnessColumnCount: Int = WorkspaceTopTab.harness.defaultColumnKinds.count
    /// Количество колонок по умолчанию для секции `Context` (`1`: `Context`).
    nonisolated public static let defaultContextColumnCount: Int = WorkspaceTopTab.context.defaultColumnKinds.count
    /// Количество колонок по умолчанию для секции `Telemetry` (`1`: `Telemetry`).
    nonisolated public static let defaultTelemetryColumnCount: Int = WorkspaceTopTab.telemetry.defaultColumnKinds.count

    /// Ограничивает произвольное число колонок допустимым диапазоном `0...5`.
    nonisolated public static func clampColumnCount(_ count: Int) -> Int {
        min(max(count, columnCountRange.lowerBound), columnCountRange.upperBound)
    }

    private var columnCountsByTab: [WorkspaceTopTab: Int]

    /// Количество колонок (`0...5`) для секции `Pipeline`.
    public var pipelineColumnCount: Int {
        get { columnCount(for: .pipeline) }
        set { configureColumnCount(newValue, for: .pipeline) }
    }

    /// Количество колонок (`0...5`) для секции `Harness`.
    public var harnessColumnCount: Int {
        get { columnCount(for: .harness) }
        set { configureColumnCount(newValue, for: .harness) }
    }

    /// Количество колонок (`0...5`) для секции `Context`.
    public var contextColumnCount: Int {
        get { columnCount(for: .context) }
        set { configureColumnCount(newValue, for: .context) }
    }

    /// Количество колонок (`0...5`) для секции `Telemetry`.
    public var telemetryColumnCount: Int {
        get { columnCount(for: .telemetry) }
        set { configureColumnCount(newValue, for: .telemetry) }
    }

    // MARK: - Состояние агентов, их плиток и сессий

    public let systemHarnessProvider: any SystemHarnessProviding
    public private(set) var availableAgents: [AgentActorTag]
    public private(set) var selectedAgent: AgentActorTag
    internal var isRestoringSnapshot: Bool = false
    public var agentTileListState: InfoTileListState<InfoTileEntity> {
        didSet {
            guard !isRestoringSnapshot, !agentTileListState.isDragging, agentTileListState != oldValue else {
                return
            }
            notifyWorkspaceStateChangedIfNeeded()
        }
    }
    private var agentsByTileID: [String: AgentActorTag]
    internal var sessionsByAgent: [AgentActorTag: WorkspaceAgentSession]

    // MARK: - Состояние жизненного цикла, рабочего контекста и управления субагентами (AC-2, AC-3, AC-5, AC-10)

    public internal(set) var subagentStates: [AgentActorTag: SubagentLifecycleState] = [:]
    public internal(set) var subagentWorkingContexts: [AgentActorTag: SubagentWorkingContextSnapshot] = [:]
    public internal(set) var isMainAgentStreaming: Bool = false
    public internal(set) var mainAgentFailureStatus: InfoTileStatus? = nil
    @ObservationIgnored public var onStopAgentRequested: ((AgentActorTag) -> Void)?
    @ObservationIgnored public var onPutSubagentToSleepRequested: ((AgentActorTag) -> Void)?

    @ObservationIgnored public var onTabSelected: ((WorkspaceTopTab) -> Void)?
    @ObservationIgnored public var onAgentSelected: ((AgentActorTag) -> Void)?
    /// Вызывается при отправке промпта любым агентом (`actorTag`, `prompt`, `activeHookTileIDs`, `attachments` — `AC-6`).
    @ObservationIgnored public var onPromptSubmitted: ((AgentActorTag, String, [String], [AgentArtifactItem]) -> Void)?
    /// Вызывается при отправке промпта с меншенами (`actorTag`, `prompt`, `activeHookTileIDs`, `attachments`, `mentions` — `AC-3, AC-8`).
    @ObservationIgnored public var onPromptSubmittedWithMentions: ((AgentActorTag, String, [String], [AgentArtifactItem], [AtMentionAttachment]) -> Void)?
    /// Вызывается при запросе прикрепления файлов или изображений (`+ Add Context` — `AC-5`).
    @ObservationIgnored public var onRequestAttachContext: ((AgentActorTag, PromptContextAttachmentMode) -> Void)?
    /// Вызывается при удалении пользователем чипа вложения (`×`) до отправки промпта (`AC-6`).
    @ObservationIgnored public var onRemovePendingAttachment: ((AgentActorTag, AgentArtifactItem) -> Void)?
    /// Вызывается при подтверждении отката хода к чекпоинту (`Confirm Undo` — `AC-3`).
    @ObservationIgnored public var onUndoTurnRequested: ((AgentActorTag, ConversationUndoConfirmationState) -> Void)?
    /// Вызывается при запросе копирования текста или блока кода из потока вывода в буфер обмена (`AC-2`, `AC-7`).
    @ObservationIgnored public var onCopyTextRequested: ((String) -> Void)?
    /// Вызывается при запросе открытия файла в Finder из чипа вложения или строки аккордеона (`AC-1`, `AC-6`).
    @ObservationIgnored public var onRevealInFinderRequested: ((String) -> Void)?
    /// Вызывается при любом пользовательском изменении состояния `Workspace` (вкладка, агент, пины/порядок плиток, цепочка моделей, черновик промпта) для сохранения в `manifest.json` чата (`AC-3`).
    @ObservationIgnored public var onWorkspaceStateDidChange: ((SessionWorkspaceSnapshot) -> Void)?

    // MARK: - Конфигурация каталогов агентов, моделей и харнеса и активный поповер модуля (AC-1..AC-8)

    public internal(set) var agentCatalogConfiguration = AgentCatalogConfiguration.defaultSquadConfiguration()
    public internal(set) var modelCatalogConfiguration = LLMModelCatalogConfiguration()
    public internal(set) var harnessCatalog: HarnessCatalogSnapshot = .empty
    public internal(set) var contextGraphSnapshot: ContextGraphSnapshot = .empty
    public internal(set) var atMentionCatalogSnapshot: AtMentionCatalogSnapshot = .empty
    let atMentionCatalogProvider: any AtMentionCatalogProviding
    public internal(set) var disabledHarnessIDsByAgent: [String: Set<String>] = [:]
    public var activeModelPopoverModule: AgentModelModuleKind? = nil

    @ObservationIgnored public var onToggleModelInModule: ((AgentActorTag, AgentModelModuleKind, UUID, Bool) -> Void)?
    @ObservationIgnored public var onHarnessBindingDidChange: ((AgentActorTag, Set<String>) -> Void)?
    @ObservationIgnored public var onOpenModelsSettingsRequested: (() -> Void)?
    @ObservationIgnored public var onOpenContextNodeRequested: ((String) -> Void)?

    // MARK: - Живой рантайм MCP, поповер и баннер эскалации (AC-9, AC-11, AC-12)

    public internal(set) var mcpServerSnapshots: [String: MCPServerSessionSnapshot] = [:]
    public var activeMCPPopoverServerID: String? = nil
    public internal(set) var activeMCPEscalationRequest: MCPUserEscalationRequest? = nil
    public var isMCPResourcePickerPresented: Bool = false

    public var onOpenConnectorsSettingsRequested: (() -> Void)?
    public var onQuickAuthSaveAndReconnect: ((HarnessEntityDescriptor, [String: String]) -> Void)?
    public var onTestMCPServerRequested: ((HarnessEntityDescriptor) -> Void)?
    public var onResolveMCPEscalation: ((Bool) -> Void)?
    public var onResolveEscalationResolution: ((AgentEscalationResolution) -> Void)?
    public var onAttachMCPResourceRequested: ((String, String) -> Void)?

    // MARK: - Локальный режим разрешений терминала для чата (con-runtime-local-permissions AC-1, AC-8)

    public internal(set) var localPermissionMode: AgentLocalPermissionMode = .defaultValue
    @ObservationIgnored public var onSelectLocalPermissionMode: ((AgentLocalPermissionMode) -> Void)?

    // MARK: - Теневой прогон APFS CoW и баннер ревью файловой дельты (con-runtime-microvm-shadow AC-8)

    public internal(set) var pendingShadowExecutionDelta: ShadowExecutionDelta? = nil
    @ObservationIgnored public var onInspectShadowDiffRequested: (() -> Void)?
    @ObservationIgnored public var onDiscardShadowRunRequested: (() -> Void)?
    @ObservationIgnored public var onConfirmApplyShadowRunRequested: (() -> Void)?

    // MARK: - Защищённый браузер [SA-4] и Human-in-the-Loop Handoff (con-runtime-hardened-browser AC-7, AC-8)

    public internal(set) var pendingBrowserHandoff: BrowserHumanHandoffState? = nil
    @ObservationIgnored public var onOpenBrowserViewerRequested: ((Bool) -> Void)?
    @ObservationIgnored public var onResumeBrowserHandoffRequested: (([String]) -> Void)?

    // MARK: - Подсистема Slash-команд, Sticky Read-Only и предложений /learn (AC-1..AC-11)

    public internal(set) var activeStickyModeByAgent: [String: SessionStickySlashMode] = [:]
    public internal(set) var pendingLearnProposal: HarnessLearnProposal? = nil
    let slashCommandCatalogProvider: any SlashCommandCatalogProviding = SlashCommandCatalogService()

    public var onDismissStickySlashMode: ((AgentActorTag) -> Void)?
    public var onSelectGrillOption: ((AgentActorTag, UUID, InteractiveGrillOption, [String]) -> Void)?
    public var onProceedWithPlan: ((AgentActorTag, UUID, [String]) -> Void)?
    public var onConfirmLearnProposal: ((HarnessScope, AgentActorTag) -> Void)?
    public var onDismissLearnProposal: (() -> Void)?

    // MARK: - Состояние селектора ветки / Worktree, доверия репозиторию и полномочий сессии (AC-2, AC-3, AC-13)

    public private(set) var activeWorkspaceAuthority: WorkspaceAuthority?
    public private(set) var availableProjects: [ProjectResourceConfig] = []
    public private(set) var dismissedTrustBannerSessionIDs: Set<UUID> = []
    public var isCheckoutPopoverPresented: Bool = false
    public var onSelectIsolationMode: ((WorkspaceIsolationMode) -> Void)?
    public var onPromoteActiveScratchToProject: ((ProjectResourceConfig) -> Void)?
    public var onSetActiveWorkspaceTrust: ((Bool) -> Void)?

    /// Показывает, должен ли в `Workspace` отображаться баннер подтверждения доверия для недоверенной папки проекта (`AC-13`).
    public var shouldShowWorkspaceTrustBanner: Bool {
        guard let authority = activeWorkspaceAuthority,
              !authority.mode.isScratch,
              !authority.isWorkspaceTrusted,
              !dismissedTrustBannerSessionIDs.contains(authority.sessionID) else {
            return false
        }
        return true
    }

    // MARK: - Состояние встроенного терминала и режима нижнего слота (AC-2, AC-4, AC-5, AC-7)

    private var bottomInputModeState = SegmentedTabState<WorkspaceBottomInputMode>(initialTab: .prompt)
    public let terminalSessionPool: WorkspaceTerminalSessionPool
    public var onTerminalActivityDidOccur: (() -> Void)?

    public var availableBottomInputModes: [WorkspaceBottomInputMode] {
        bottomInputModeState.availableTabs
    }

    public var selectedBottomInputMode: WorkspaceBottomInputMode {
        bottomInputModeState.selectedTab
    }

    private let fallbackScratchTerminalSessionID = UUID()

    public var activeTerminalController: WorkspaceTerminalSessionController {
        let sessionID = activeWorkspaceAuthority?.sessionID ?? fallbackScratchTerminalSessionID
        let rootPath = activeWorkspaceAuthority?.rootDirectoryPath ?? FileManager.default.homeDirectoryForCurrentUser.path
        return terminalSessionPool.controller(for: sessionID, rootDirectoryPath: rootPath)
    }

    public var title: String { AppStrings.workspaceTitle }
    public var agentsHeaderTitle: String { AppStrings.workspaceAgentsTitle }

    /// Активная сессия выбранного агента (`O(1)` доступ без пересоздания дочерних ViewModel).
    public var activeSession: WorkspaceAgentSession {
        if let session = sessionsByAgent[selectedAgent] {
            return session
        }
        let fallbackSession = WorkspaceAgentSession(actorTag: selectedAgent)
        sessionsByAgent[selectedAgent] = fallbackSession
        return fallbackSession
    }

    /// Доступные вкладки верхней секции для текущего активного агента.
    public var availableTabs: [WorkspaceTopTab] {
        activeSession.availableTabs
    }

    /// Текущая выбранная вкладка верхней секции для активного агента.
    public var selectedTab: WorkspaceTopTab {
        activeSession.selectedTab
    }

    /// Бейдж активного агента в квадратных скобках (`[MA]`, `[SA-1]`, `[SA-2]`, `[SA-3]`) для центра горизонтального разделителя секций.
    public var activeAgentBadge: String {
        selectedAgent.bracketedBadge
    }

    /// ViewModel потока вывода сообщений для текущего выбранного агента.
    public var activeOutputViewModel: AgentOutputViewModel {
        activeSession.outputViewModel
    }

    /// ViewModel композера ввода промпта (с сохранением черновика) для текущего выбранного агента.
    public var activePromptComposerViewModel: PromptComposerViewModel {
        activeSession.promptComposerViewModel
    }

    /// Количество колонок (`0...5`) в правой части верхней секции для текущей активной вкладки.
    public var activeTopColumnCount: Int {
        columnCount(for: selectedTab)
    }

    /// Типизированные дескрипторы колонок для текущей активной вкладки (`Pipeline`, `Harness`, `Context`).
    public var activeTopColumns: [WorkspaceTopColumnDescriptor] {
        columns(for: selectedTab)
    }

    public init(
        availableAgents: [AgentActorTag] = DefaultSystemHarnessProvider.shared.declaredSquadAgents,
        initialAgent: AgentActorTag = .mainAgent,
        agentCatalogConfiguration: AgentCatalogConfiguration = .defaultSquadConfiguration(),
        systemHarnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared,
        availableTabs: [WorkspaceTopTab] = Array(WorkspaceTopTab.allCases),
        initialTab: WorkspaceTopTab = .pipeline,
        pipelineColumnCount: Int = WorkspaceViewModel.defaultPipelineColumnCount,
        harnessColumnCount: Int = WorkspaceViewModel.defaultHarnessColumnCount,
        contextColumnCount: Int = WorkspaceViewModel.defaultContextColumnCount,
        telemetryColumnCount: Int = WorkspaceViewModel.defaultTelemetryColumnCount,
        terminalSessionPool: WorkspaceTerminalSessionPool? = nil,
        atMentionCatalogProvider: (any AtMentionCatalogProviding)? = nil,
        sessionFactory: ((AgentActorTag, [WorkspaceTopTab], WorkspaceTopTab) -> WorkspaceAgentSession)? = nil,
        onTabSelected: ((WorkspaceTopTab) -> Void)? = nil,
        onAgentSelected: ((AgentActorTag) -> Void)? = nil
    ) {
        let resolvedTerminalSessionPool = terminalSessionPool ?? WorkspaceTerminalSessionPool()
        let resolvedAgents = availableAgents.isEmpty ? systemHarnessProvider.declaredSquadAgents : availableAgents
        let resolvedInitialAgent = resolvedAgents.contains(initialAgent) ? initialAgent : resolvedAgents[0]

        var initialSessions: [AgentActorTag: WorkspaceAgentSession] = [:]
        var tileMapping: [String: AgentActorTag] = [:]
        var initialSubagentStates: [AgentActorTag: SubagentLifecycleState] = [:]
        for agent in resolvedAgents {
            if agent.isSubAgent {
                initialSubagentStates[agent] = .sleeping
            }
            let mcpPolicy = systemHarnessProvider.roleSpec(for: agent).mcpAccessPolicy
            let defaultColumns = WorkspaceAgentSession.makeDefaultColumnTiles(
                for: agent,
                mcpAccessPolicy: mcpPolicy,
                subagentState: .sleeping
            )
            let session = sessionFactory?(agent, availableTabs, initialTab) ?? WorkspaceAgentSession(
                actorTag: agent,
                availableTabs: availableTabs,
                initialTab: initialTab,
                columnTilesByTabAndKind: defaultColumns
            )
            initialSessions[agent] = session
            tileMapping[agent.id] = agent
        }

        let initialAgentTiles = Self.makeDefaultAgentTiles(
            for: resolvedAgents,
            catalog: agentCatalogConfiguration,
            harnessProvider: systemHarnessProvider,
            subagentStates: initialSubagentStates
        )

        self.systemHarnessProvider = systemHarnessProvider
        self.availableAgents = resolvedAgents
        self.selectedAgent = resolvedInitialAgent
        self.subagentStates = initialSubagentStates
        self.agentCatalogConfiguration = agentCatalogConfiguration
        self.agentTileListState = InfoTileListState(
            items: initialAgentTiles,
            selectedID: resolvedInitialAgent.id
        )
        self.agentsByTileID = tileMapping
        self.sessionsByAgent = initialSessions
        self.atMentionCatalogProvider = atMentionCatalogProvider ?? AtMentionCatalogService()
        self.atMentionCatalogSnapshot = .empty
        self.onTabSelected = onTabSelected
        self.onAgentSelected = onAgentSelected
        self.terminalSessionPool = resolvedTerminalSessionPool
        self.columnCountsByTab = [
            .pipeline: Self.clampColumnCount(pipelineColumnCount),
            .harness: Self.clampColumnCount(harnessColumnCount),
            .context: Self.clampColumnCount(contextColumnCount),
            .telemetry: Self.clampColumnCount(telemetryColumnCount)
        ]
        self.terminalSessionPool.onTerminalCommandSubmitted = { [weak self] in
            self?.onTerminalActivityDidOccur?()
        }

        for session in initialSessions.values {
            let existingHandler = session.onPromptSubmitted
            let existingMentionsHandler = session.onPromptSubmittedWithMentions
            session.onPromptSubmitted = { [weak self, weak session] actorTag, submittedPrompt, attachments in
                existingHandler?(actorTag, submittedPrompt, attachments)
                let hookTileIDs = session?.activeHookTileIDs ?? []
                self?.onPromptSubmitted?(actorTag, submittedPrompt, hookTileIDs, attachments)
            }
            session.onPromptSubmittedWithMentions = { [weak self, weak session] actorTag, submittedPrompt, attachments, mentions in
                existingMentionsHandler?(actorTag, submittedPrompt, attachments, mentions)
                let hookTileIDs = session?.activeHookTileIDs ?? []
                self?.onPromptSubmittedWithMentions?(actorTag, submittedPrompt, hookTileIDs, attachments, mentions)
                self?.onPromptSubmitted?(actorTag, submittedPrompt, hookTileIDs, attachments)
            }
            session.onRequestAttachContext = { [weak self] actorTag, mode in
                self?.onRequestAttachContext?(actorTag, mode)
            }
            session.onRemovePendingAttachment = { [weak self] actorTag, item in
                self?.onRemovePendingAttachment?(actorTag, item)
            }
            session.onUndoTurnRequested = { [weak self] actorTag, undoState in
                self?.onUndoTurnRequested?(actorTag, undoState)
                self?.notifyWorkspaceStateChangedIfNeeded()
            }
            session.onCopyTextRequested = { [weak self] text in
                self?.onCopyTextRequested?(text)
            }
            session.onRevealInFinderRequested = { [weak self] path in
                self?.onRevealInFinderRequested?(path)
            }
            session.promptComposerViewModel.onPromptTextChanged = { [weak self] _ in
                self?.notifyWorkspaceStateChangedIfNeeded()
            }
            session.onDismissStickySlashMode = { [weak self] actorTag in
                guard let self else { return }
                self.activeStickyModeByAgent.removeValue(forKey: actorTag.code)
                self.sessionsByAgent[actorTag]?.promptComposerViewModel.activeStickySlashMode = nil
                self.onDismissStickySlashMode?(actorTag)
                self.notifyWorkspaceStateChangedIfNeeded()
            }
            session.onSelectGrillOption = { [weak self, weak session] actorTag, messageID, option in
                guard let self else { return }
                let hookTileIDs = session?.activeHookTileIDs ?? []
                session?.outputViewModel.appendUserPrompt(option.title)
                self.onSelectGrillOption?(actorTag, messageID, option, hookTileIDs)
            }
            session.onProceedWithPlan = { [weak self, weak session] actorTag, messageID in
                guard let self else { return }
                self.activeStickyModeByAgent.removeValue(forKey: actorTag.code)
                self.sessionsByAgent[actorTag]?.promptComposerViewModel.activeStickySlashMode = nil
                let hookTileIDs = session?.activeHookTileIDs ?? []
                session?.outputViewModel.appendUserPrompt(AppStrings.slashPlanProceedPromptText)
                self.onProceedWithPlan?(actorTag, messageID, hookTileIDs)
                self.notifyWorkspaceStateChangedIfNeeded()
            }
            session.onStopRequested = { [weak self] actorTag in
                self?.requestStopAgent(actorTag)
            }
            session.onSelectLocalPermissionMode = { [weak self] mode in
                self?.selectLocalPermissionMode(mode)
            }
            session.onOpenLiveBrowserRequested = { [weak self] in
                self?.requestOpenBrowserViewer(enableInteractiveTakeover: false)
            }
        }

        if sessionFactory == nil {
            applyModelCatalogConfiguration(modelCatalogConfiguration)
        }
        refreshAvailableSlashCommandsForAllAgents()
    }

    /// Возвращает сессию для указанного агента, если он зарегистрирован в рабочей области.
    public func session(for agent: AgentActorTag) -> WorkspaceAgentSession? {
        sessionsByAgent[agent]
    }

    /// Добавляет провалидированные артефакты контекста в очередь черновика промпта указанного агента (`AC-5`, `AC-6`).
    public func appendPendingAttachments(_ items: [AgentArtifactItem], for actorTag: AgentActorTag) {
        sessionsByAgent[actorTag]?.promptComposerViewModel.appendPendingAttachments(items)
    }

    /// Полностью заменяет историю вывода сообщений (`AgentOutputViewModel`) во всех сессиях агентов
    /// при переключении, восстановлении или откате разговора (`AC-5`, `AC-8`).
    public func replaceConversationMessages(_ messagesByAgent: [AgentActorTag: [ConversationMessage]]) {
        for agent in availableAgents {
            guard let session = sessionsByAgent[agent] else { continue }
            let restoredMessages = messagesByAgent[agent] ?? []
            session.outputViewModel.replaceMessages(restoredMessages)
        }
    }

    /// Возвращает состояние списка плиток для указанной колонки текущей активной вкладки выбранного агента.
    public func columnTileListState(for column: WorkspaceTopColumnDescriptor) -> InfoTileListState<InfoTileEntity> {
        guard let kind = column.kind else {
            return InfoTileListState(items: [])
        }
        return activeSession.tileListState(for: column.tab, kind: kind)
    }

    /// Обновляет состояние списка плиток для указанной колонки текущей активной вкладки выбранного агента.
    public func updateColumnTileListState(
        _ newState: InfoTileListState<InfoTileEntity>,
        for column: WorkspaceTopColumnDescriptor
    ) {
        guard let kind = column.kind else {
            return
        }
        let previousState = activeSession.tileListState(for: column.tab, kind: kind)
        activeSession.updateTileListState(newState, for: column.tab, kind: kind)
        if !newState.isDragging && newState != previousState {
            notifyWorkspaceStateChangedIfNeeded()
        }
    }

    // MARK: - Слепок и восстановление состояния Workspace для сессии чата (AC-2, AC-3, AC-5, AC-6, AC-8)

    /// Возвращает множество явно отключённых пользователем идентификаторов харнеса для указанного агента (`AC-6`, `AC-8`).
    public func disabledHarnessIDs(for actorTag: AgentActorTag = .mainAgent) -> Set<String> {
        disabledHarnessIDsByAgent[actorTag.code]
            ?? disabledHarnessIDsByAgent[AgentActorTag.mainAgent.code]
            ?? []
    }

    /// Создаёт полный сериализуемый слепок текущего состояния `Workspace` для сохранения в `manifest.json` активного чата (`AC-3`, `AC-8`).
    public func makeWorkspaceSnapshot() -> SessionWorkspaceSnapshot {
        var agentSnapshots: [String: SessionAgentWorkspaceSnapshot] = [:]
        for (agent, session) in sessionsByAgent {
            agentSnapshots[agent.code] = session.makeSessionSnapshot()
        }
        return SessionWorkspaceSnapshot(
            selectedAgentCode: selectedAgent.code,
            agentListSnapshot: agentTileListState.makeSnapshot(),
            agentsByCode: agentSnapshots,
            moduleChainsByAgent: modelCatalogConfiguration.moduleChainsByAgent,
            disabledHarnessIDsByAgent: disabledHarnessIDsByAgent.mapValues { $0.sorted() },
            activeStickyModeByAgent: activeStickyModeByAgent.isEmpty ? nil : activeStickyModeByAgent,
            localPermissionMode: localPermissionMode
        )
    }

    /// Применяет сохранённый слепок состояния `Workspace` при переключении чата или перезапуске приложения
    /// (либо сбрасывает к чистому дефолтному состоянию при `snapshot == nil` для нового чата — `AC-3`, `AC-5`, `AC-6`, `AC-8`).
    public func applyWorkspaceSnapshot(_ snapshot: SessionWorkspaceSnapshot?) {
        isRestoringSnapshot = true
        defer { isRestoringSnapshot = false }

        activeModelPopoverModule = nil
        isCheckoutPopoverPresented = false

        if let snapshot {
            var updatedModelCatalog = modelCatalogConfiguration
            updatedModelCatalog.moduleChainsByAgent = snapshot.moduleChainsByAgent ?? [:]
            updatedModelCatalog.normalizeStaleForeignDefaultChains()
            modelCatalogConfiguration = updatedModelCatalog
            disabledHarnessIDsByAgent = (snapshot.disabledHarnessIDsByAgent ?? [:])
                .mapValues { Set($0) }
                .filter { key, value in
                    key != AgentActorTag.mainAgent.code || !value.isEmpty
                }
        } else {
            var resetModelCatalog = modelCatalogConfiguration
            resetModelCatalog.moduleChainsByAgent = [:]
            modelCatalogConfiguration = resetModelCatalog
            disabledHarnessIDsByAgent = [:]
        }

        if !harnessCatalog.items.isEmpty {
            agentCatalogConfiguration = synchronizeAllAgentHarnessBindings(
                in: agentCatalogConfiguration,
                harnessCatalog: harnessCatalog
            )
        }

        let resolvedAgent = availableAgents.first(where: { $0.code == snapshot?.selectedAgentCode })
            ?? availableAgents[0]
        selectedAgent = resolvedAgent

        let defaultAgentTiles = Self.makeDefaultAgentTiles(
            for: availableAgents,
            catalog: agentCatalogConfiguration,
            harnessProvider: systemHarnessProvider,
            subagentStates: subagentStates
        )
        agentTileListState = InfoTileListState.restoring(
            from: snapshot?.agentListSnapshot,
            defaultTiles: defaultAgentTiles,
            fallbackSelectedID: resolvedAgent.id
        )

        for agent in availableAgents {
            guard let session = sessionsByAgent[agent] else { continue }
            let agentSnapshot = snapshot?.agentsByCode[agent.code]
            session.applySessionSnapshot(
                agentSnapshot,
                modelCatalog: modelCatalogConfiguration,
                harnessCatalog: harnessCatalog,
                disabledHarnessIDs: disabledHarnessIDs(for: agent),
                contextGraph: contextGraphSnapshot,
                mcpAccessPolicy: mcpAccessPolicy(for: agent),
                subagentState: subagentLifecycleState(for: agent),
                subagentWorkingContext: subagentWorkingContext(for: agent)
            )
        }

        applyHarnessCatalog(harnessCatalog)
        applyContextGraph(contextGraphSnapshot)
        applyActiveStickyModes(snapshot?.activeStickyModeByAgent ?? [:])
        applyLocalPermissionMode(snapshot?.localPermissionMode ?? .defaultValue)
        refreshAvailableSlashCommandsForAllAgents()
    }

    /// Синхронизирует локальный режим разрешений терминала из координатора во все сессии агентов чата без ложного сохранения (`AC-1`).
    public func applyLocalPermissionMode(_ mode: AgentLocalPermissionMode) {
        localPermissionMode = mode
        for session in sessionsByAgent.values {
            session.promptComposerViewModel.localPermissionMode = mode
        }
    }

    /// Обрабатывает выбор пользователем локального режима разрешений в пилюле композера (`AC-1`, `AC-8`).
    public func selectLocalPermissionMode(_ mode: AgentLocalPermissionMode) {
        let didChange = (localPermissionMode != mode)
        applyLocalPermissionMode(mode)
        onSelectLocalPermissionMode?(mode)
        if didChange {
            notifyWorkspaceStateChangedIfNeeded()
        }
    }

    internal func notifyWorkspaceStateChangedIfNeeded() {
        guard !isRestoringSnapshot else {
            return
        }
        onWorkspaceStateDidChange?(makeWorkspaceSnapshot())
    }

    // MARK: - Управление каталогами агентов, харнеса, моделями и поповером модулей (AC-1..AC-10)

    /// Применяет обновлённую конфигурацию каталога агентов (`agents.json`) к списку плиток колонки `Agents` с сохранением пинов и статуса активности (`AC-1`, `AC-4`, `AC-7`).
    public func applyAgentCatalogConfiguration(_ configuration: AgentCatalogConfiguration) {
        isRestoringSnapshot = true
        defer { isRestoringSnapshot = false }
        let effectiveConfig = harnessCatalog.items.isEmpty
            ? configuration
            : synchronizeAllAgentHarnessBindings(
                in: configuration,
                harnessCatalog: harnessCatalog
            )
        agentCatalogConfiguration = effectiveConfig
        synchronizeAgentTilesWithLifecycleAndCatalog()
    }

    /// Применяет обнаруженный слепок каталога харнеса (`Global` + `Local`), перестраивая колонки `Harness` и `Pipeline`
    /// и синхронизируя 4 бейджа (`Skills`, `Rules`, `Hooks`, `MCP`) на плитках всех агентов отряда с учётом `mcpAccessPolicy` (`AC-1`, `AC-5`, `AC-6`, `AC-7`, `AC-8`, `AC-9`).
    public func applyHarnessCatalog(_ catalog: HarnessCatalogSnapshot) {
        isRestoringSnapshot = true
        defer { isRestoringSnapshot = false }
        harnessCatalog = catalog

        for agent in availableAgents {
            guard let session = sessionsByAgent[agent] else { continue }
            session.applyHarnessCatalog(
                catalog,
                disabledHarnessIDs: disabledHarnessIDs(for: agent),
                mcpSnapshots: mcpServerSnapshots,
                mcpAccessPolicy: mcpAccessPolicy(for: agent)
            )
        }

        agentCatalogConfiguration = synchronizeAllAgentHarnessBindings(
            in: agentCatalogConfiguration,
            harnessCatalog: catalog
        )
        synchronizeAgentTilesWithLifecycleAndCatalog()
        refreshAvailableSlashCommandsForAllAgents()
    }

    /// Переключает привязку (`checkmark` <-> `+`) обнаруженной сущности харнеса для указанного агента (по умолчанию `[MA]`),
    /// наследуя стартовый набор от `[MA]` при первом переопределении у субагента и сохраняя состояние в слепке сессии (`AC-6`, `AC-7`, `AC-8`, `AC-9`).
    public func toggleHarnessEntityBinding(
        id: String,
        for actorTag: AgentActorTag = .mainAgent
    ) {
        var currentDisabled = disabledHarnessIDs(for: actorTag)
        if currentDisabled.contains(id) {
            currentDisabled.remove(id)
        } else {
            currentDisabled.insert(id)
        }
        if !actorTag.isSubAgent && currentDisabled.isEmpty {
            disabledHarnessIDsByAgent.removeValue(forKey: actorTag.code)
        } else {
            disabledHarnessIDsByAgent[actorTag.code] = currentDisabled
        }

        applyHarnessCatalog(harnessCatalog)
        onHarnessBindingDidChange?(actorTag, currentDisabled)
        notifyWorkspaceStateChangedIfNeeded()
    }

    /// Применяет обновлённую конфигурацию каталога моделей LLM ко всем сессиям агентов рабочей области (`AC-1`, `AC-4`, `AC-7`).
    public func applyModelCatalogConfiguration(_ configuration: LLMModelCatalogConfiguration) {
        isRestoringSnapshot = true
        defer { isRestoringSnapshot = false }
        modelCatalogConfiguration = configuration

        for agent in availableAgents {
            guard let session = sessionsByAgent[agent] else { continue }
            let currentTileState = session.tileListState(for: .pipeline, kind: .models)
            let freshTiles = WorkspaceSampleTileCatalog.makeLocalizedModelModuleTiles(
                for: agent,
                catalog: configuration
            )
            let updatedTileState = Self.mergeRuntimeTileState(
                freshTiles: freshTiles,
                preservingFrom: currentTileState
            )
            session.updateTileListState(updatedTileState, for: .pipeline, kind: .models)
        }
    }

    /// Единый хелпер слияния свежесгенерированных плиток с текущим рантайм-состоянием списка (сохраняет пользовательский порядок, булавки `.configurable` и статус активности без дублирования циклов — `100% DRY`).
    nonisolated internal static func mergeRuntimeTileState(
        freshTiles: [InfoTileEntity],
        preservingFrom currentState: InfoTileListState<InfoTileEntity>,
        fallbackSelectedID: String? = nil,
        preserveExistingActivityAndAccessory: Bool = true
    ) -> InfoTileListState<InfoTileEntity> {
        let currentTileMap = Dictionary(uniqueKeysWithValues: currentState.items.map { ($0.id, $0) })
        let mergedTiles = freshTiles.map { tile -> InfoTileEntity in
            guard let existing = currentTileMap[tile.id] else { return tile }
            var merged = tile
            if case .configurable = tile.pinMode, case .configurable = existing.pinMode {
                merged = merged.withPinMode(existing.pinMode)
            }
            if preserveExistingActivityAndAccessory {
                merged = merged.withActivity(isActive: existing.isActive, topAccessory: existing.topAccessory)
            }
            return merged
        }
        return InfoTileListState.restoring(
            from: currentState.makeSnapshot(),
            defaultTiles: mergedTiles,
            fallbackSelectedID: currentState.selectedID ?? fallbackSelectedID
        )
    }

    /// Обрабатывает нажатие на верхний слот плитки (`+` / `checkmark`) в колонке:
    /// - для колонки `Models` открывает всплывающий поповер привязки моделей к модулю `[THK]`/`[DEC]`/`[EXC]` или `[LOOP]` (`AC-4`, `AC-7`);
    /// - для колонок вкладки `Harness` (`Rules / Skills`, `MCP`, `Hooks`) переключает привязку сущности к текущему выбранному агенту (`AC-6`, `AC-9`).
    public func handleColumnTileTopAccessoryTap(_ tile: InfoTileEntity, in column: WorkspaceTopColumnDescriptor) {
        if column.kind == .models {
            if let moduleKind = AgentModelModuleKind.moduleKind(fromTileID: tile.id) {
                activeModelPopoverModule = moduleKind
            }
            return
        }
        if column.tab == .harness {
            toggleHarnessEntityBinding(id: tile.id, for: selectedAgent)
        }
    }

    /// Применяет актуальный слепок графа контекста `ContextGraphSnapshot` к колонке `Workspace -> Context` главного агента и обновляет узлы `.context/` в изолированных деревьях контекста субагентов (`AC-1`, `AC-4`, `AC-5`, `AC-9`, `AC-10`).
    public func applyContextGraph(_ snapshot: ContextGraphSnapshot) {
        isRestoringSnapshot = true
        defer { isRestoringSnapshot = false }
        contextGraphSnapshot = snapshot
        for agent in availableAgents {
            if !agent.isSubAgent {
                sessionsByAgent[agent]?.applyContextGraph(snapshot)
            } else {
                sessionsByAgent[agent]?.applySubagentContext(
                    lifecycleState: subagentLifecycleState(for: agent),
                    snapshot: subagentWorkingContext(for: agent),
                    contextGraph: snapshot
                )
            }
        }
    }

    /// Применяет актуальные снимки телеметрии расхода токенов `AgentSessionTelemetrySnapshot` ко всем сессиям агентов (`AC-2..AC-6`, `AC-10`).
    public func applySessionTelemetry(
        _ snapshotsByAgent: [AgentActorTag: AgentSessionTelemetrySnapshot],
        defaultSessionID: UUID = UUID()
    ) {
        for agent in availableAgents {
            let snapshot = snapshotsByAgent[agent] ?? .empty(sessionID: defaultSessionID, agentActor: agent)
            sessionsByAgent[agent]?.applyTelemetrySnapshot(
                snapshot,
                subagentState: subagentLifecycleState(for: agent)
            )
        }
    }

    /// Применяет снимок телеметрии к сессии конкретного агента (`AC-3`, `AC-6`, `AC-10`).
    public func applyAgentTelemetry(_ snapshot: AgentSessionTelemetrySnapshot) {
        sessionsByAgent[snapshot.agentActor]?.applyTelemetrySnapshot(
            snapshot,
            subagentState: subagentLifecycleState(for: snapshot.agentActor)
        )
    }

    /// Обрабатывает нажатие на нижний правый слот плитки (`i`) в колонке: для вкладки `Context` открывает узел `.context/` в `Obsidian` или затронутый файл в `Finder` (`AC-8`, `AC-10`), для `MCP` открывает поповер (`AC-11`).
    public func handleColumnTileBottomAccessoryTap(_ tile: InfoTileEntity, in column: WorkspaceTopColumnDescriptor) {
        if column.tab == .context {
            switch WorkspaceSubagentContextTileBuilder.decodeTarget(from: tile.id) {
            case .brief:
                return
            case .contextNode(let nodeID):
                onOpenContextNodeRequested?(nodeID)
            case .workspaceFile(let relativePath):
                if let rootURL = activeWorkspaceAuthority?.rootDirectoryURL {
                    let fileURL = rootURL.appendingPathComponent(relativePath).standardizedFileURL
                    onRevealInFinderRequested?(fileURL.path)
                }
            case nil:
                onOpenContextNodeRequested?(tile.id)
            }
        } else if column.kind == .mcp {
            activeMCPPopoverServerID = tile.id
        }
    }

    /// Проверяет, включена ли конкретная модель в цепочку указанного модуля для выбранного агента (`AC-4`, `AC-7`).
    public func isModelEnabledInModule(_ modelID: UUID, module: AgentModelModuleKind) -> Bool {
        modelCatalogConfiguration.isModelExplicitlyEnabled(modelID, for: selectedAgent, module: module)
    }

    /// Переключает активность модели в указанном модуле текущего агента (`AC-1`, `AC-2`, `AC-4`, `AC-7`).
    public func toggleModelInModule(modelID: UUID, isEnabled: Bool, module: AgentModelModuleKind) {
        var updatedConfig = modelCatalogConfiguration
        updatedConfig.setModelEnabled(isEnabled, modelID: modelID, for: selectedAgent, module: module)
        applyModelCatalogConfiguration(updatedConfig)
        onToggleModelInModule?(selectedAgent, module, modelID, isEnabled)
        notifyWorkspaceStateChangedIfNeeded()
    }

    /// Закрывает поповер модуля и запрашивает переход в раздел «Settings -> Models» (AC-4).
    public func requestOpenModelsSettingsFromPopover() {
        activeModelPopoverModule = nil
        onOpenModelsSettingsRequested?()
    }

    // MARK: - Управление баннером ревью теневого прогона APFS CoW (con-runtime-microvm-shadow AC-8)

    /// Синхронизирует ожидающую подтверждения файловую дельту теневого прогона с `WorkspaceRuntimeCoordinator` (`AC-8`).
    public func applyPendingShadowDelta(_ delta: ShadowExecutionDelta?) {
        pendingShadowExecutionDelta = delta
    }

    /// Запрашивает открытие модального мультифайлового просмотрщика диффа `AgentDiffViewerModalView` для ожидающей теневой дельты (`AC-8`).
    public func inspectPendingShadowDiff() {
        guard pendingShadowExecutionDelta != nil else { return }
        onInspectShadowDiffRequested?()
    }

    /// Отклоняет ожидающую теневую дельту и удаляет клон без изменения живых файлов (`AC-8`).
    public func discardShadowRun() {
        guard pendingShadowExecutionDelta != nil else { return }
        pendingShadowExecutionDelta = nil
        onDiscardShadowRunRequested?()
    }

    /// Подтверждает атомарное применение ожидающей теневой дельты в живой воркспейс (`AC-8`).
    public func confirmApplyShadowRun() {
        guard pendingShadowExecutionDelta != nil else { return }
        pendingShadowExecutionDelta = nil
        onConfirmApplyShadowRunRequested?()
    }

    // MARK: - Управление селектором ветки, режимом изоляции Worktree и промоушеном Scratch (AC-2, AC-3)

    /// Активен ли сейчас изолированный режим (`Work in a New Worktree` / `APFS Snapshot`) для текущей сессии (`AC-2`, `AC-3`).
    public var isIsolatedWorktreeActive: Bool {
        activeWorkspaceAuthority?.isIsolatedWorktreeActive == true
    }

    /// Отображаемая подпись кнопки-пилюли селектора ветки / Worktree / Scratch над `PromptComposerView` (`AC-2`).
    public var checkoutBadgeTitle: String {
        Self.checkoutBadgeTitle(for: activeWorkspaceAuthority)
    }

    /// Системная иконка SF Symbol кнопки-пилюли селектора ветки / Worktree / Scratch над `PromptComposerView` (`AC-2`).
    public var checkoutBadgeSystemImage: String {
        Self.checkoutBadgeSystemImage(for: activeWorkspaceAuthority)
    }

    /// Вычисляет отображаемое имя активной Git-ветки (с фолбэком на `main`) для переданного паспорта `WorkspaceAuthority` (`100% DRY`).
    public static func resolvedBranchName(for authority: WorkspaceAuthority?) -> String {
        if let branch = authority?.checkoutContext?.baseBranchName, !branch.isEmpty {
            return branch
        }
        return SandboxTokens.gitFallbackDefaultBranchName
    }

    /// Вычисляет отображаемую подпись селектора для переданного паспорта `WorkspaceAuthority` (`100% DRY`).
    public static func checkoutBadgeTitle(for authority: WorkspaceAuthority?) -> String {
        guard let authority, !authority.mode.isScratch else {
            return AppStrings.workspaceCheckoutScratchBadge
        }
        let baseTitle = authority.checkoutContext?.isGitRepository == true
            ? resolvedBranchName(for: authority)
            : authority.projectFolderDisplayName
        return authority.isIsolatedWorktreeActive
            ? "\(AppStrings.workspaceCheckoutWorktreeBadgePrefix)\(baseTitle)"
            : baseTitle
    }

    /// Вычисляет иконку SF Symbol селектора для переданного паспорта `WorkspaceAuthority` (`100% DRY`).
    public static func checkoutBadgeSystemImage(for authority: WorkspaceAuthority?) -> String {
        guard let authority, !authority.mode.isScratch else {
            return AppSymbols.scratchSandbox
        }
        if authority.isIsolatedWorktreeActive {
            return AppSymbols.worktreeSplit
        }
        if authority.checkoutContext?.isGitRepository == true {
            return AppSymbols.gitBranch
        }
        return AppSymbols.folder
    }

    /// Применяет актуальный паспорт полномочий рабочей области (`WorkspaceAuthority`) и список доступных проектов для селектора над `PromptComposerView` (`AC-2`, `AC-4`).
    public func applyCheckoutAuthority(
        _ authority: WorkspaceAuthority?,
        projects: [ProjectResourceConfig] = []
    ) {
        let previousSessionID = activeWorkspaceAuthority?.sessionID ?? fallbackScratchTerminalSessionID
        activeWorkspaceAuthority = authority
        availableProjects = projects
        if let authority {
            if authority.isWorkspaceTrusted {
                dismissedTrustBannerSessionIDs.remove(authority.sessionID)
            }
            terminalSessionPool.synchronizeWorkingDirectory(authority.rootDirectoryPath, for: authority.sessionID)
            if selectedBottomInputMode == .terminal, previousSessionID != authority.sessionID {
                terminalSessionPool.existingController(for: previousSessionID)?.unfocus()
                activeTerminalController.focus()
            }
        }
    }

    /// Подтверждает доверие к текущей проектной рабочей области из `WorkspaceTrustBannerView` и уведомляет координатор рантайма (`AC-13`).
    public func trustActiveWorkspace() {
        guard let authority = activeWorkspaceAuthority, !authority.mode.isScratch else {
            return
        }
        dismissedTrustBannerSessionIDs.remove(authority.sessionID)
        activeWorkspaceAuthority = authority.updatingWorkspaceTrust(true)
        onSetActiveWorkspaceTrust?(true)
    }

    /// Скрывает баннер доверия в рамках текущей проектной сессии, сохраняя безопасный ограниченный режим без загрузки локального харнеса (`AC-13`).
    public func stayRestrictedInActiveWorkspace() {
        guard let authority = activeWorkspaceAuthority, !authority.mode.isScratch else {
            return
        }
        dismissedTrustBannerSessionIDs.insert(authority.sessionID)
    }

    /// Переключает режим изоляции проектной сессии (`.directCheckout` или `.isolatedSnapshot`) из поповера селектора (`AC-2`, `AC-3`).
    public func selectIsolationMode(_ mode: WorkspaceIsolationMode) {
        isCheckoutPopoverPresented = false
        onSelectIsolationMode?(mode)
    }

    /// Инициирует перенос текущей `Scratch`-сессии в выбранный проект из поповера селектора (`AC-2`).
    public func promoteActiveScratch(to project: ProjectResourceConfig) {
        isCheckoutPopoverPresented = false
        onPromoteActiveScratchToProject?(project)
    }

    // MARK: - Встроенный PTY-терминал и переключение режимов нижнего слота (AC-2, AC-4, AC-5, AC-7)

    /// Переключает режим нижнего слота ввода: `.prompt` (композер промпта) или `.terminal` (встроенный PTY-терминал).
    public func selectBottomInputMode(_ mode: WorkspaceBottomInputMode) {
        guard mode != selectedBottomInputMode else { return }
        bottomInputModeState.select(mode)
        switch mode {
        case .terminal:
            activePromptComposerViewModel.unfocus()
            activeTerminalController.focus()
        case .prompt:
            activeTerminalController.unfocus()
            activePromptComposerViewModel.focus()
            onTerminalActivityDidOccur?()
        }
    }

    /// Быстрое циклическое переключение `Промпт ↔ Терминал` по горячей клавише `⌘J` (`AC-2`).
    public func toggleBottomInputMode() {
        selectBottomInputMode(selectedBottomInputMode == .prompt ? .terminal : .prompt)
    }

    /// Единое снятие фокуса с нижнего слота ввода (композера промпта и существующего контроллера терминала без лишней ленивой инициализации — `100% DRY`).
    public func unfocusBottomInput() {
        activePromptComposerViewModel.unfocus()
        let sessionID = activeWorkspaceAuthority?.sessionID ?? fallbackScratchTerminalSessionID
        terminalSessionPool.existingController(for: sessionID)?.unfocus()
    }

    /// Удаляет и завершает PTY-сессию терминала при закрытии или удалении разговора (`AC-5`).
    public func removeTerminalSession(for sessionID: UUID) {
        terminalSessionPool.removeSession(for: sessionID)
    }

    // MARK: - Потоковый вывод ответа LLM и живая индикация статуса на плитках (AC-3, AC-5, AC-6, AC-7, AC-8)

    /// Обновляет индикаторы активности на плитке агента и активной когнитивной плитке (`[THK]`/`[DEC]`/`[EXC]` для `[MA]` или `[LOOP]` для субагента), а также блокировку композера (`AC-3`, `AC-7`, `AC-8`).
    public func applyStreamingState(
        for actorTag: AgentActorTag,
        isStreaming: Bool,
        activeModule: AgentModelModuleKind = .thinking,
        failureStatus: InfoTileStatus? = nil
    ) {
        applyAgentStreamingState(
            for: actorTag,
            isStreaming: isStreaming,
            activeModule: activeModule,
            failureStatus: failureStatus
        )
    }

    /// Дописывает потоковый фрагмент (`chunk`) в ленту сообщений указанного агента (`AC-5`).
    public func appendStreamingChunk(_ chunk: String, for actorTag: AgentActorTag) {
        sessionsByAgent[actorTag]?.outputViewModel.appendStreamingChunk(chunk)
    }

    /// Синхронизирует идентификатор последнего пользовательского промпта с персистентным `eventID` из `JSONL` (`AC-3`).
    public func synchronizeLastUserMessageID(_ eventID: UUID, for actorTag: AgentActorTag) {
        sessionsByAgent[actorTag]?.outputViewModel.synchronizeLastUserMessageID(eventID)
    }

    /// Прикрепляет шаг внешнего скриптового хука к активному ходу агента (`AC-4`).
    public func appendExternalHookStep(_ step: ConversationAgentStepItem, for actorTag: AgentActorTag) {
        sessionsByAgent[actorTag]?.outputViewModel.appendExternalHookStep(step)
    }

    /// Добавляет или обновляет шаг выполнения процесса (инструмента, размышления) внутри активного хода агента (`AC-4`, `AC-6`).
    public func upsertAgentExecutionStep(_ step: ConversationAgentStepItem, for actorTag: AgentActorTag) {
        sessionsByAgent[actorTag]?.outputViewModel.upsertExecutionStep(step)
    }

    /// Сбрасывает незавершённое потоковое сообщение агента перед переключением на фолбэк-модель (`AC-6`).
    public func resetPartialStreamingMessage(for actorTag: AgentActorTag) {
        sessionsByAgent[actorTag]?.outputViewModel.discardActiveStreamingMessageIfNeeded()
    }

    /// Завершает потоковый вывод ответа агента или отображает сообщение об ошибке при отказе всех моделей (`AC-5`, `AC-8`).
    public func finishStreaming(for actorTag: AgentActorTag, errorMessage: String? = nil) {
        guard let outputVM = sessionsByAgent[actorTag]?.outputViewModel else {
            return
        }
        if let errorMessage = errorMessage?.trimmedNonEmpty {
            outputVM.finishStreamingWithError(errorMessage)
        } else {
            outputVM.finishStreaming()
        }
    }

    /// Переключает активного агента рабочей области с сохранением черновика промпта, истории вывода и выбранной вкладки предыдущего агента.
    public func selectAgent(_ agent: AgentActorTag) {
        guard availableAgents.contains(agent) else {
            return
        }
        isRestoringSnapshot = true
        agentTileListState.select(agent.id)
        isRestoringSnapshot = false
        guard selectedAgent != agent else {
            return
        }
        if activeSession.promptComposerViewModel.voiceRecordingState.isActive {
            activeSession.promptComposerViewModel.stopVoiceRecording()
        }
        selectedAgent = agent
        onAgentSelected?(selectedAgent)
        notifyWorkspaceStateChangedIfNeeded()
    }

    /// Выбирает агента по идентификатору его плитки из списка `Agents`.
    public func selectAgentTile(id: String) {
        guard let agent = agentsByTileID[id] else {
            return
        }
        selectAgent(agent)
    }

    /// Переключает вкладку верхней секции для текущего активного агента (сохраняется в памяти сессии этого агента и в слепке чата).
    public func selectTab(_ tab: WorkspaceTopTab) {
        let previousTab = activeSession.selectedTab
        activeSession.selectTab(tab)
        let currentTab = activeSession.selectedTab
        if currentTab != previousTab {
            onTabSelected?(currentTab)
            notifyWorkspaceStateChangedIfNeeded()
        }
    }

    /// Обновляет список доступных вкладок верхней секции во всех сессиях агентов.
    public func configureTabs(_ tabs: [WorkspaceTopTab]) {
        guard !tabs.isEmpty else {
            return
        }
        let previousActiveTab = activeSession.selectedTab
        for agent in availableAgents {
            sessionsByAgent[agent]?.configureTabs(tabs)
        }
        let currentActiveTab = activeSession.selectedTab
        if currentActiveTab != previousActiveTab {
            onTabSelected?(currentActiveTab)
        }
    }

    /// Возвращает количество колонок (`0...5`) для указанной вкладки верхней секции.
    public func columnCount(for tab: WorkspaceTopTab) -> Int {
        columnCountsByTab[tab] ?? Self.clampColumnCount(tab.defaultColumnKinds.count)
    }

    /// Программно изменяет количество колонок (`0...5`) для указанной вкладки верхней секции.
    public func configureColumnCount(_ count: Int, for tab: WorkspaceTopTab) {
        columnCountsByTab[tab] = Self.clampColumnCount(count)
    }

    /// Возвращает упорядоченные дескрипторы колонок (`0..<columnCount(for: tab)`) для указанной вкладки верхней секции.
    public func columns(for tab: WorkspaceTopTab) -> [WorkspaceTopColumnDescriptor] {
        let count = columnCount(for: tab)
        guard count > 0 else {
            return []
        }
        let defaultKinds = tab.defaultColumnKinds
        return (0..<count).map { index in
            let kind = index < defaultKinds.count ? defaultKinds[index] : nil
            return WorkspaceTopColumnDescriptor(
                index: index,
                tab: tab,
                kind: kind
            )
        }
    }

    /// Вычисляет ширину центральной колонки `Workspace` (70%) и колонки `Inspector` (30%, но не менее `inspectorColumnMinWidth = 200pt`).
    public func columnWidths(
        forTotalWidth totalWidth: CGFloat,
        dimensions: ThemeDimensions
    ) -> (workspaceWidth: CGFloat, auxiliaryWidth: CGFloat) {
        let workspaceMetrics = dimensions.workspace
        let inspectorMetrics = dimensions.inspector
        let usableWidth = max(0, totalWidth - workspaceMetrics.columnSpacing)
        let rawAuxiliaryWidth = (usableWidth * inspectorMetrics.columnRatio).rounded(.down)
        let auxiliaryWidth = min(
            usableWidth,
            max(inspectorMetrics.columnMinWidth, rawAuxiliaryWidth)
        )
        let workspaceWidth = max(0, usableWidth - auxiliaryWidth)
        return (workspaceWidth, auxiliaryWidth)
    }

    /// Вычисляет высоты верхней (впритык под `topVisibleTileCount` плиток без скролла, `topMinHeight`) и нижней (всё остальное, минимум `300pt`) областей внутри `WorkspaceView`.
    public func sectionHeights(
        forAvailableHeight availableHeight: CGFloat,
        dimensions: ThemeDimensions
    ) -> (topHeight: CGFloat, bottomHeight: CGFloat) {
        let workspaceMetrics = dimensions.workspace
        let usableHeight = max(0, availableHeight - dimensions.common.dividerThickness)
        let topHeight = workspaceMetrics.topMinHeight
        let bottomHeight = max(
            workspaceMetrics.bottomMinHeight,
            usableHeight - topHeight
        )
        return (topHeight, bottomHeight)
    }

    /// Вычисляет ширину левого контейнера `Agents` (`250pt`) и правой многоколоночной области внутри верхней секции `WorkspaceView`.
    public func topAreaWidths(
        forAvailableWidth availableWidth: CGFloat,
        dimensions: ThemeDimensions
    ) -> (agentsWidth: CGFloat, contentWidth: CGFloat) {
        let usableWidth = max(0, availableWidth)
        let agentsWidth = min(dimensions.workspace.agentsPanelWidth, usableWidth)
        let contentWidth = max(0, usableWidth - agentsWidth)
        return (agentsWidth, contentWidth)
    }

    // MARK: - Канонические плитки агентов по умолчанию (Agents Column Default Tiles)

    nonisolated public static func makeDefaultAgentTiles(
        for agents: [AgentActorTag] = DefaultSystemHarnessProvider.shared.declaredSquadAgents,
        catalog: AgentCatalogConfiguration = .defaultSquadConfiguration(),
        harnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared,
        subagentStates: [AgentActorTag: SubagentLifecycleState] = [:]
    ) -> [InfoTileEntity] {
        WorkspaceSampleTileCatalog.makeDefaultAgentTiles(
            for: agents,
            catalog: catalog,
            harnessProvider: harnessProvider,
            subagentStates: subagentStates
        )
    }
}
