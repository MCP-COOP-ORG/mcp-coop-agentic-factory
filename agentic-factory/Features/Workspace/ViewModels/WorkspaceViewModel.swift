//
//  WorkspaceViewModel.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/ViewModels
//  Оркестрация графа состояния рабочей области (Workspace): список агентов, изолированные сессии агентов с сохранением вкладок/вывода/черновиков промпта, переменные количества колонок (0...5) и геометрия сплитов (Clean Architecture / SOLID / DRY / KISS)
//

import CoreGraphics
import Foundation
import Observation

/// ViewModel центральной рабочей области (`WorkspaceView`), координирующая граф зависимостей от выбранного агента:
/// 1. Постоянный локализованный заголовок `Workspace` (`AppStrings.workspaceTitle`) и заголовок панели `Agents` (`AppStrings.workspaceAgentsTitle`).
/// 2. Список агентов в левой панели `250pt` (`[MA]`, `[SA-1]`, `[SA-2]`) и текущий активный агент (`selectedAgent`).
/// 3. Изолированные в оперативной памяти сессии агентов (`WorkspaceAgentSession`):
///    - у каждого агента запоминается своя последняя открытая вкладка (`Pipeline / Harness / Context`), причём при запуске приложения у всех открыта `.pipeline`;
///    - у каждого агента сохраняется собственный поток сообщений (`AgentOutputViewModel`) и черновик ввода (`PromptComposerViewModel`).
/// 4. Переменные количества колонок (`0...5`) в правой части верхней секции: `pipelineColumnCount`, `harnessColumnCount`, `contextColumnCount`.
/// 5. Геометрия разбиений: `70% Workspace / 30% Inspector`, `30% Top / 70% Bottom` и `250pt Agents / Remaining Right Columns`.
@Observable
@MainActor
public final class WorkspaceViewModel {
    // MARK: - Константы и переменные количества колонок (0...5) для каждой секции верхней области Workspace

    /// Минимально допустимое количество колонок в правой верхней секции `Workspace` (`0`).
    nonisolated public static let minColumnCount: Int = 0
    /// Максимально допустимое количество колонок в правой верхней секции `Workspace` (`5`).
    nonisolated public static let maxColumnCount: Int = 5
    /// Допустимый диапазон количества колонок (`0...5`) в правой части верхней секции `Workspace`.
    nonisolated public static let columnCountRange: ClosedRange<Int> = minColumnCount...maxColumnCount

    /// Количество колонок по умолчанию для секции `Pipeline` (`3`).
    nonisolated public static let defaultPipelineColumnCount: Int = 3
    /// Количество колонок по умолчанию для секции `Harness` (`3`).
    nonisolated public static let defaultHarnessColumnCount: Int = 3
    /// Количество колонок по умолчанию для секции `Context` (`1`).
    nonisolated public static let defaultContextColumnCount: Int = 1

    /// Ограничивает произвольное число колонок допустимым диапазоном `0...5`.
    nonisolated public static func clampColumnCount(_ count: Int) -> Int {
        min(max(count, columnCountRange.lowerBound), columnCountRange.upperBound)
    }

    private var rawPipelineColumnCount: Int
    private var rawHarnessColumnCount: Int
    private var rawContextColumnCount: Int

    /// Количество колонок (`0...5`) для секции `Pipeline`.
    public var pipelineColumnCount: Int {
        get { rawPipelineColumnCount }
        set { rawPipelineColumnCount = Self.clampColumnCount(newValue) }
    }

    /// Количество колонок (`0...5`) для секции `Harness`.
    public var harnessColumnCount: Int {
        get { rawHarnessColumnCount }
        set { rawHarnessColumnCount = Self.clampColumnCount(newValue) }
    }

    /// Количество колонок (`0...5`) для секции `Context`.
    public var contextColumnCount: Int {
        get { rawContextColumnCount }
        set { rawContextColumnCount = Self.clampColumnCount(newValue) }
    }

    // MARK: - Состояние агентов и их сессий

    public private(set) var availableAgents: [AgentActorTag]
    public private(set) var selectedAgent: AgentActorTag
    private var sessionsByAgent: [AgentActorTag: WorkspaceAgentSession]

    public var onTabSelected: ((WorkspaceTopTab) -> Void)?
    public var onAgentSelected: ((AgentActorTag) -> Void)?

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

    /// Бейдж активного агента в квадратных скобках (`[MA]`, `[SA-1]`, `[SA-2]`) для центра горизонтального разделителя секций.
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

    public init(
        availableAgents: [AgentActorTag] = AgentActorTag.defaultWorkspaceAgents,
        initialAgent: AgentActorTag = .mainAgent,
        availableTabs: [WorkspaceTopTab] = Array(WorkspaceTopTab.allCases),
        initialTab: WorkspaceTopTab = .pipeline,
        pipelineColumnCount: Int = WorkspaceViewModel.defaultPipelineColumnCount,
        harnessColumnCount: Int = WorkspaceViewModel.defaultHarnessColumnCount,
        contextColumnCount: Int = WorkspaceViewModel.defaultContextColumnCount,
        sessionFactory: ((AgentActorTag, [WorkspaceTopTab], WorkspaceTopTab) -> WorkspaceAgentSession)? = nil,
        onTabSelected: ((WorkspaceTopTab) -> Void)? = nil,
        onAgentSelected: ((AgentActorTag) -> Void)? = nil
    ) {
        let resolvedAgents = availableAgents.isEmpty ? AgentActorTag.defaultWorkspaceAgents : availableAgents
        let resolvedInitialAgent = resolvedAgents.contains(initialAgent) ? initialAgent : resolvedAgents[0]

        var initialSessions: [AgentActorTag: WorkspaceAgentSession] = [:]
        for agent in resolvedAgents {
            let session = sessionFactory?(agent, availableTabs, initialTab) ?? WorkspaceAgentSession(
                actorTag: agent,
                availableTabs: availableTabs,
                initialTab: initialTab
            )
            initialSessions[agent] = session
        }

        self.availableAgents = resolvedAgents
        self.selectedAgent = resolvedInitialAgent
        self.sessionsByAgent = initialSessions
        self.onTabSelected = onTabSelected
        self.onAgentSelected = onAgentSelected
        self.rawPipelineColumnCount = Self.clampColumnCount(pipelineColumnCount)
        self.rawHarnessColumnCount = Self.clampColumnCount(harnessColumnCount)
        self.rawContextColumnCount = Self.clampColumnCount(contextColumnCount)
    }

    /// Возвращает сессию для указанного агента, если он зарегистрирован в рабочей области.
    public func session(for agent: AgentActorTag) -> WorkspaceAgentSession? {
        sessionsByAgent[agent]
    }

    /// Переключает активного агента рабочей области с сохранением черновика промпта, истории вывода и выбранной вкладки предыдущего агента.
    public func selectAgent(_ agent: AgentActorTag) {
        guard availableAgents.contains(agent), selectedAgent != agent else {
            return
        }
        if activeSession.promptComposerViewModel.voiceRecordingState.isActive {
            activeSession.promptComposerViewModel.stopVoiceRecording()
        }
        selectedAgent = agent
        onAgentSelected?(selectedAgent)
    }

    /// Переключает вкладку верхней секции для текущего активного агента (сохраняется в памяти сессии этого агента).
    public func selectTab(_ tab: WorkspaceTopTab) {
        let previousTab = activeSession.selectedTab
        activeSession.selectTab(tab)
        let currentTab = activeSession.selectedTab
        if currentTab != previousTab {
            onTabSelected?(currentTab)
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

    /// Возвращает количество колонок (`0...5`) из переменной соответствующей вкладки.
    public func columnCount(for tab: WorkspaceTopTab) -> Int {
        switch tab {
        case .pipeline:
            return pipelineColumnCount
        case .harness:
            return harnessColumnCount
        case .context:
            return contextColumnCount
        }
    }

    /// Программно изменяет переменную количества колонок (`0...5`) для указанной вкладки верхней секции.
    public func configureColumnCount(_ count: Int, for tab: WorkspaceTopTab) {
        switch tab {
        case .pipeline:
            pipelineColumnCount = count
        case .harness:
            harnessColumnCount = count
        case .context:
            contextColumnCount = count
        }
    }

    /// Вычисляет ширину центральной колонки `Workspace` (70%) и колонки `Inspector` (30%, но не менее `inspectorColumnMinWidth = 200pt`).
    public func columnWidths(
        forTotalWidth totalWidth: CGFloat,
        dimensions: ThemeDimensions
    ) -> (workspaceWidth: CGFloat, auxiliaryWidth: CGFloat) {
        let usableWidth = max(0, totalWidth - dimensions.workspaceColumnSpacing)
        let rawAuxiliaryWidth = (usableWidth * dimensions.inspectorColumnRatio).rounded(.down)
        let auxiliaryWidth = min(
            usableWidth,
            max(dimensions.inspectorColumnMinWidth, rawAuxiliaryWidth)
        )
        let workspaceWidth = max(0, usableWidth - auxiliaryWidth)
        return (workspaceWidth, auxiliaryWidth)
    }

    /// Вычисляет высоты верхней (максимум 30%, минимум `220pt`) и нижней (70%, минимум `300pt`) областей внутри `WorkspaceView`.
    public func sectionHeights(
        forAvailableHeight availableHeight: CGFloat,
        dimensions: ThemeDimensions
    ) -> (topHeight: CGFloat, bottomHeight: CGFloat) {
        let usableHeight = max(0, availableHeight - dimensions.dividerThickness)
        let unclampedTop = (usableHeight * dimensions.workspaceTopHeightRatio).rounded(.down)
        let maxTopAllowingBottomMin = max(
            dimensions.workspaceTopMinHeight,
            usableHeight - dimensions.workspaceBottomMinHeight
        )
        let topHeight = max(
            dimensions.workspaceTopMinHeight,
            min(unclampedTop, maxTopAllowingBottomMin)
        )
        let bottomHeight = max(
            dimensions.workspaceBottomMinHeight,
            usableHeight - topHeight
        )
        return (topHeight, bottomHeight)
    }

    /// Вычисляет ширину левого контейнера `Agents` (`250pt`) и правой многоколоночной области внутри верхней секции `WorkspaceView`.
    public func topAreaWidths(
        forAvailableWidth availableWidth: CGFloat,
        dimensions: ThemeDimensions
    ) -> (agentsWidth: CGFloat, contentWidth: CGFloat) {
        let usableWidth = max(0, availableWidth - dimensions.dividerThickness)
        let agentsWidth = min(dimensions.workspaceAgentsPanelWidth, usableWidth)
        let contentWidth = max(0, usableWidth - agentsWidth)
        return (agentsWidth, contentWidth)
    }
}
