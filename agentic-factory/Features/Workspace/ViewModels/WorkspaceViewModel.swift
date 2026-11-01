//
//  WorkspaceViewModel.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/ViewModels
//  Оркестрация графа состояния рабочей области (Workspace): список плиток агентов с Drag-and-Drop и Pin, изолированные сессии агентов с сохранением вкладок/плиток колонок/вывода/черновиков промпта, переменные количества и дескрипторы колонок (0...5) и геометрия сплитов (Clean Architecture / SOLID / DRY / KISS)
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
public final class WorkspaceViewModel {
    // MARK: - Константы и переменные количества колонок (0...5) для каждой секции верхней области Workspace

    /// Минимально допустимое количество колонок в правой верхней секции `Workspace` (`0`).
    nonisolated public static let minColumnCount: Int = 0
    /// Максимально допустимое количество колонок в правой верхней секции `Workspace` (`5`).
    nonisolated public static let maxColumnCount: Int = 5
    /// Допустимый диапазон количества колонок (`0...5`) в правой части верхней секции `Workspace`.
    nonisolated public static let columnCountRange: ClosedRange<Int> = minColumnCount...maxColumnCount

    /// Количество колонок по умолчанию для секции `Pipeline` (`3`: `Hooks`, `MCP`, `Models`).
    nonisolated public static let defaultPipelineColumnCount: Int = WorkspaceTopTab.pipeline.defaultColumnKinds.count
    /// Количество колонок по умолчанию для секции `Harness` (`3`: `Rules / Skills`, `MCP`, `Hooks`).
    nonisolated public static let defaultHarnessColumnCount: Int = WorkspaceTopTab.harness.defaultColumnKinds.count
    /// Количество колонок по умолчанию для секции `Context` (`1`: `Context`).
    nonisolated public static let defaultContextColumnCount: Int = WorkspaceTopTab.context.defaultColumnKinds.count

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

    // MARK: - Состояние агентов, их плиток и сессий

    public private(set) var availableAgents: [AgentActorTag]
    public private(set) var selectedAgent: AgentActorTag
    public var agentTileListState: InfoTileListState<InfoTileEntity>
    private var agentsByTileID: [String: AgentActorTag]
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
        var tileMapping: [String: AgentActorTag] = [:]
        for agent in resolvedAgents {
            let session = sessionFactory?(agent, availableTabs, initialTab) ?? WorkspaceAgentSession(
                actorTag: agent,
                availableTabs: availableTabs,
                initialTab: initialTab
            )
            initialSessions[agent] = session
            tileMapping[agent.id] = agent
        }

        let initialAgentTiles = Self.makeDefaultAgentTiles(for: resolvedAgents)

        self.availableAgents = resolvedAgents
        self.selectedAgent = resolvedInitialAgent
        self.agentTileListState = InfoTileListState(
            items: initialAgentTiles,
            selectedID: resolvedInitialAgent.id
        )
        self.agentsByTileID = tileMapping
        self.sessionsByAgent = initialSessions
        self.onTabSelected = onTabSelected
        self.onAgentSelected = onAgentSelected
        self.columnCountsByTab = [
            .pipeline: Self.clampColumnCount(pipelineColumnCount),
            .harness: Self.clampColumnCount(harnessColumnCount),
            .context: Self.clampColumnCount(contextColumnCount)
        ]
    }

    /// Возвращает сессию для указанного агента, если он зарегистрирован в рабочей области.
    public func session(for agent: AgentActorTag) -> WorkspaceAgentSession? {
        sessionsByAgent[agent]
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
        activeSession.updateTileListState(newState, for: column.tab, kind: kind)
    }

    /// Переключает активного агента рабочей области с сохранением черновика промпта, истории вывода и выбранной вкладки предыдущего агента.
    public func selectAgent(_ agent: AgentActorTag) {
        guard availableAgents.contains(agent) else {
            return
        }
        agentTileListState.select(agent.id)
        guard selectedAgent != agent else {
            return
        }
        if activeSession.promptComposerViewModel.voiceRecordingState.isActive {
            activeSession.promptComposerViewModel.stopVoiceRecording()
        }
        selectedAgent = agent
        onAgentSelected?(selectedAgent)
    }

    /// Выбирает агента по идентификатору его плитки из списка `Agents`.
    public func selectAgentTile(id: String) {
        guard let agent = agentsByTileID[id] else {
            return
        }
        selectAgent(agent)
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

    /// Вычисляет высоты верхней (максимум 30%, минимум `220pt`) и нижней (70%, минимум `300pt`) областей внутри `WorkspaceView`.
    public func sectionHeights(
        forAvailableHeight availableHeight: CGFloat,
        dimensions: ThemeDimensions
    ) -> (topHeight: CGFloat, bottomHeight: CGFloat) {
        let workspaceMetrics = dimensions.workspace
        let usableHeight = max(0, availableHeight - dimensions.common.dividerThickness)
        let unclampedTop = (usableHeight * workspaceMetrics.topHeightRatio).rounded(.down)
        let maxTopAllowingBottomMin = max(
            workspaceMetrics.topMinHeight,
            usableHeight - workspaceMetrics.bottomMinHeight
        )
        let topHeight = max(
            workspaceMetrics.topMinHeight,
            min(unclampedTop, maxTopAllowingBottomMin)
        )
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
        for agents: [AgentActorTag]
    ) -> [InfoTileEntity] {
        let subAgentCount = agents.filter {
            if case .subAgent = $0 { return true }
            return false
        }.count

        return agents.map { agent in
            switch agent {
            case .mainAgent:
                return InfoTileEntity(
                    id: agent.id,
                    codeBadge: agent.bracketedBadge,
                    title: agent.defaultRoleTitle,
                    pinMode: agent.defaultPinMode,
                    isActive: true,
                    topAccessory: .activityRing(
                        activeCount: subAgentCount > 0 ? subAgentCount : nil,
                        isSpinning: true
                    ),
                    bottomAccessory: .info,
                    tags: [
                        InfoTileTagItem(
                            id: "skills",
                            label: "Skills",
                            count: 4,
                            detailItems: [
                                "Clean Architecture",
                                "macOS 26 Liquid Glass",
                                "Swift 6 Concurrency",
                                "Context Memory Sync"
                            ]
                        ),
                        InfoTileTagItem(
                            id: "mcp",
                            label: "MCP",
                            count: 3,
                            detailItems: ["xcode-tools", "git-workspace", "fs-indexer"]
                        )
                    ]
                )

            case let .subAgent(index):
                let isFirstSubAgent = index == 1
                return InfoTileEntity(
                    id: agent.id,
                    codeBadge: agent.bracketedBadge,
                    title: agent.defaultRoleTitle,
                    pinMode: agent.defaultPinMode,
                    isActive: isFirstSubAgent,
                    topAccessory: .activityRing(
                        activeCount: nil,
                        isSpinning: isFirstSubAgent
                    ),
                    bottomAccessory: .info,
                    tags: [
                        InfoTileTagItem(
                            id: "skills",
                            label: "Skills",
                            count: isFirstSubAgent ? 3 : 2,
                            detailItems: isFirstSubAgent
                                ? ["Domain Modeling", "SOLID Audit", "Dependency Graph"]
                                : ["SwiftUI Layout", "XCUITest Verification"]
                        ),
                        InfoTileTagItem(
                            id: "mcp",
                            label: "MCP",
                            count: 2,
                            detailItems: ["xcode-tools", "git-workspace"]
                        )
                    ]
                )
            }
        }
    }
}
