//
//  WorkspaceAgentSession.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/Models
//  Изолированная сессия агента в рабочей области: хранит в памяти выбранный сегмент, списки информационных плиток для каждой колонки (Hooks, MCP, Models, Rules / Skills, Context), поток вывода и черновик промпта с мгновенным восстановлением состояния (SRP / DRY / KISS)
//

import Foundation
import Observation

/// Изолированный контейнер состояния конкретного агента (`[MA]`, `[SA-1]`, `[SA-2]`, `[SA-3]`) внутри `Workspace`.
/// Хранит в оперативной памяти:
/// - последнюю открытую вкладку верхней секции (`selectedTab`, при запуске приложения всегда стартует с `.pipeline`);
/// - собственные списки информационных плиток (`InfoTileListState<InfoTileEntity>`) для каждой колонки вкладок `Pipeline`, `Harness` и `Context` с сохранением порядка Drag-and-Drop и закреплённых булавок (`AC-2 .. AC-8`);
/// - собственный поток сообщений вывода (`outputViewModel`);
/// - собственный композер ввода промпта с черновиком текста (`promptComposerViewModel`).
/// При переключении между агентами в `WorkspaceViewModel` экземпляры не пересоздаются, что обеспечивает мгновенный рестор состояния (`O(1)`).
@Observable
@MainActor
public final class WorkspaceAgentSession: Identifiable {
    public let actorTag: AgentActorTag
    private var tabState: SegmentedTabState<WorkspaceTopTab>
    private var columnTilesByTabAndKind: [WorkspaceTopTab: [WorkspaceTopColumnKind: InfoTileListState<InfoTileEntity>]]
    private var lastRestoredColumnSnapshots: [String: [String: SessionTileListSnapshot]] = [:]
    public private(set) var telemetrySnapshot: AgentSessionTelemetrySnapshot
    public let outputViewModel: AgentOutputViewModel
    public let promptComposerViewModel: PromptComposerViewModel
    public var onPromptSubmitted: ((AgentActorTag, String, [AgentArtifactItem]) -> Void)?
    public var onStopRequested: ((AgentActorTag) -> Void)?
    public var onRequestAttachContext: ((AgentActorTag, PromptContextAttachmentMode) -> Void)?
    public var onRemovePendingAttachment: ((AgentActorTag, AgentArtifactItem) -> Void)?
    public var onUndoTurnRequested: ((AgentActorTag, ConversationUndoConfirmationState) -> Void)?
    public var onCopyTextRequested: ((String) -> Void)?
    public var onRevealInFinderRequested: ((String) -> Void)?
    public var onDismissStickySlashMode: ((AgentActorTag) -> Void)?
    public var onSelectGrillOption: ((AgentActorTag, UUID, InteractiveGrillOption) -> Void)?
    public var onProceedWithPlan: ((AgentActorTag, UUID) -> Void)?

    public var id: String { actorTag.id }

    public var availableTabs: [WorkspaceTopTab] {
        tabState.availableTabs
    }

    public var selectedTab: WorkspaceTopTab {
        tabState.selectedTab
    }

    /// Возвращает упорядоченный список уникальных идентификаторов активных плиток хуков (`Pipeline -> Hooks`) для передачи в `AgentHookPayload`.
    public var activeHookTileIDs: [String] {
        let pipelineHooks = tileListState(for: .pipeline, kind: .hooks).items.map(\.id)
        var seen: Set<String> = []
        return pipelineHooks.filter { seen.insert($0).inserted }
    }

    public init(
        actorTag: AgentActorTag,
        availableTabs: [WorkspaceTopTab] = WorkspaceTopTab.allCases,
        initialTab: WorkspaceTopTab = .pipeline,
        columnTilesByTabAndKind: [WorkspaceTopTab: [WorkspaceTopColumnKind: InfoTileListState<InfoTileEntity>]]? = nil,
        outputViewModel: AgentOutputViewModel? = nil,
        promptComposerViewModel: PromptComposerViewModel? = nil,
        telemetrySnapshot: AgentSessionTelemetrySnapshot? = nil,
        onTabSelected: ((WorkspaceTopTab) -> Void)? = nil,
        onPromptSubmitted: ((AgentActorTag, String, [AgentArtifactItem]) -> Void)? = nil
    ) {
        self.actorTag = actorTag
        self.tabState = SegmentedTabState(
            availableTabs: availableTabs,
            initialTab: initialTab,
            onTabSelected: onTabSelected
        )
        let resolvedTelemetry = telemetrySnapshot ?? .empty(sessionID: UUID(), agentActor: actorTag)
        self.telemetrySnapshot = resolvedTelemetry
        self.columnTilesByTabAndKind = columnTilesByTabAndKind
            ?? Self.makeDefaultColumnTiles(for: actorTag, telemetrySnapshot: resolvedTelemetry)

        let resolvedOutputViewModel = outputViewModel ?? AgentOutputViewModel()
        let resolvedPromptComposerViewModel = promptComposerViewModel ?? PromptComposerViewModel()
        self.outputViewModel = resolvedOutputViewModel
        self.promptComposerViewModel = resolvedPromptComposerViewModel
        self.onPromptSubmitted = onPromptSubmitted

        let existingSubmitHandler = resolvedPromptComposerViewModel.onSubmitPrompt
        resolvedPromptComposerViewModel.onSubmitPrompt = { [weak self, weak resolvedOutputViewModel, weak resolvedPromptComposerViewModel] submittedPrompt in
            let submittedAttachments = resolvedPromptComposerViewModel?.pendingAttachments ?? []
            resolvedPromptComposerViewModel?.clearPendingAttachments()

            let availableCommands = resolvedPromptComposerViewModel?.availableSlashCommands ?? []
            let matchedSlug = SlashCommandInputParser.extractExplicitCommand(
                from: submittedPrompt,
                catalog: availableCommands
            )?.descriptor.slug

            resolvedOutputViewModel?.appendUserPrompt(
                submittedPrompt,
                attachments: submittedAttachments,
                invokedSlashCommandSlug: matchedSlug
            )
            existingSubmitHandler?(submittedPrompt)
            if let self {
                self.onPromptSubmitted?(self.actorTag, submittedPrompt, submittedAttachments)
            }
        }
        resolvedPromptComposerViewModel.onRequestAddContext = { [weak self] mode in
            guard let self else { return }
            self.onRequestAttachContext?(self.actorTag, mode)
        }
        resolvedPromptComposerViewModel.onRemoveAttachment = { [weak self] item in
            guard let self else { return }
            self.onRemovePendingAttachment?(self.actorTag, item)
        }
        resolvedPromptComposerViewModel.onDismissStickySlashMode = { [weak self] in
            guard let self else { return }
            self.onDismissStickySlashMode?(self.actorTag)
        }
        resolvedPromptComposerViewModel.onStopRequested = { [weak self] in
            guard let self else { return }
            self.onStopRequested?(self.actorTag)
        }

        let existingUndoHandler = resolvedOutputViewModel.onUndoConfirmed
        resolvedOutputViewModel.onUndoConfirmed = { [weak self, weak resolvedPromptComposerViewModel] undoState in
            resolvedPromptComposerViewModel?.promptText = undoState.promptText
            resolvedPromptComposerViewModel?.clearPendingAttachments()
            if !undoState.attachments.isEmpty {
                resolvedPromptComposerViewModel?.appendPendingAttachments(undoState.attachments)
            }
            existingUndoHandler?(undoState)
            if let self {
                self.onUndoTurnRequested?(self.actorTag, undoState)
            }
        }
        let existingCopyHandler = resolvedOutputViewModel.onCopyTextRequested
        resolvedOutputViewModel.onCopyTextRequested = { [weak self] text in
            existingCopyHandler?(text)
            self?.onCopyTextRequested?(text)
        }
        let existingRevealHandler = resolvedOutputViewModel.onRevealInFinderRequested
        resolvedOutputViewModel.onRevealInFinderRequested = { [weak self] path in
            existingRevealHandler?(path)
            self?.onRevealInFinderRequested?(path)
        }
        resolvedOutputViewModel.onSelectGrillOption = { [weak self] messageID, option in
            guard let self else { return }
            self.onSelectGrillOption?(self.actorTag, messageID, option)
        }
        resolvedOutputViewModel.onProceedWithPlan = { [weak self] messageID in
            guard let self else { return }
            self.onProceedWithPlan?(self.actorTag, messageID)
        }
    }

    /// Переключает активную вкладку верхней секции для данного агента в рамках текущей сессии.
    public func selectTab(_ tab: WorkspaceTopTab) {
        tabState.select(tab)
    }

    /// Обновляет набор доступных вкладок верхней секции с сохранением валидного выбора.
    public func configureTabs(_ tabs: [WorkspaceTopTab]) {
        tabState.configure(tabs)
    }

    /// Возвращает состояние списка плиток для указанной вкладки и семантического типа колонки (`Hooks`, `MCP`, `Models`, `Rules / Skills`, `Context`).
    public func tileListState(
        for tab: WorkspaceTopTab,
        kind: WorkspaceTopColumnKind
    ) -> InfoTileListState<InfoTileEntity> {
        columnTilesByTabAndKind[tab]?[kind] ?? InfoTileListState(items: [])
    }

    /// Обновляет состояние списка плиток для указанной вкладки и типа колонки (например, после Drag-and-Drop, переключения булавки или изменения активности).
    public func updateTileListState(
        _ newState: InfoTileListState<InfoTileEntity>,
        for tab: WorkspaceTopTab,
        kind: WorkspaceTopColumnKind
    ) {
        var tabMap = columnTilesByTabAndKind[tab] ?? [:]
        tabMap[kind] = newState
        columnTilesByTabAndKind[tab] = tabMap
        lastRestoredColumnSnapshots[tab.rawValue, default: [:]][kind.rawValue] = newState.makeSnapshot()
    }

    /// Синхронизирует колонки `Harness` (`Rules / Skills`, `MCP`, `Hooks`) и `Pipeline` (`Hooks`, `MCP`)
    /// с актуальным каталогом харнеса, живыми снимками MCP, ролевой политикой `mcpAccessPolicy` и множеством отключённых идентификаторов `disabledHarnessIDs`,
    /// сохраняя пользовательские булавки (`Pin`), выбранный элемент и порядок `Drag-and-Drop` (`AC-6`, `AC-8`, `AC-9`, `AC-11`).
    public func applyHarnessCatalog(
        _ harnessCatalog: HarnessCatalogSnapshot,
        disabledHarnessIDs: Set<String>,
        mcpSnapshots: [String: MCPServerSessionSnapshot] = [:],
        mcpAccessPolicy: SubagentMCPAccessPolicy = .inherited
    ) {
        let rawColumns = WorkspaceSampleTileCatalog.makeHarnessAndPipelineColumnTiles(
            for: actorTag,
            harnessCatalog: harnessCatalog,
            disabledHarnessIDs: disabledHarnessIDs,
            mcpSnapshots: mcpSnapshots,
            mcpAccessPolicy: mcpAccessPolicy
        )
        let targetColumns: [(WorkspaceTopTab, WorkspaceTopColumnKind)] = [
            (.harness, .rulesAndSkills),
            (.harness, .mcp),
            (.harness, .hooks),
            (.pipeline, .hooks),
            (.pipeline, .mcp)
        ]

        for (tab, kind) in targetColumns {
            let freshTiles = rawColumns[tab]?[kind] ?? []
            let currentState = tileListState(for: tab, kind: kind)
            let snapshotToRestore = !currentState.items.isEmpty
                ? currentState.makeSnapshot()
                : lastRestoredColumnSnapshots[tab.rawValue]?[kind.rawValue]
            let restoredState = InfoTileListState.restoring(
                from: snapshotToRestore,
                defaultTiles: freshTiles
            )
            var tabMap = columnTilesByTabAndKind[tab] ?? [:]
            tabMap[kind] = restoredState
            columnTilesByTabAndKind[tab] = tabMap
        }
    }

    /// Синхронизирует колонку `Context` главного агента `[MA]` с актуальным снимком графа контекста `ContextGraphSnapshot`,
    /// сохраняя пользовательские булавки (`Pin`) и выбранный элемент (`AC-1`, `AC-4`, `AC-5`, `AC-9`).
    public func applyContextGraph(_ contextGraph: ContextGraphSnapshot) {
        guard !actorTag.isSubAgent else {
            return
        }
        let freshTiles = WorkspaceContextTileTreeBuilder.makeContextTiles(from: contextGraph)
        let currentState = tileListState(for: .context, kind: .context)
        let snapshotToRestore = !currentState.items.isEmpty
            ? currentState.makeSnapshot()
            : lastRestoredColumnSnapshots[WorkspaceTopTab.context.rawValue]?[WorkspaceTopColumnKind.context.rawValue]
        let restoredState = InfoTileListState.restoring(
            from: snapshotToRestore,
            defaultTiles: freshTiles
        )
        var tabMap = columnTilesByTabAndKind[.context] ?? [:]
        tabMap[.context] = restoredState
        columnTilesByTabAndKind[.context] = tabMap
    }

    /// Синхронизирует колонку `Context` субагента с его изолированным рабочим контекстом (`[BRIEF]`, узлы `.context/`, файлы `[FILE]` — `AC-10`).
    /// В состоянии `.sleeping` или при пустом снимке честно очищает колонку до `Context (0)`.
    public func applySubagentContext(
        lifecycleState: SubagentLifecycleState,
        snapshot: SubagentWorkingContextSnapshot,
        contextGraph: ContextGraphSnapshot = .empty
    ) {
        guard actorTag.isSubAgent else {
            return
        }
        let currentState = tileListState(for: .context, kind: .context)
        let pinnedIDs = Set(currentState.items.filter { $0.pinMode.isPinned }.map(\.id))
        let freshTiles = WorkspaceSubagentContextTileBuilder.buildTiles(
            actorTag: actorTag,
            lifecycleState: lifecycleState,
            snapshot: snapshot,
            contextGraphSnapshot: contextGraph,
            pinnedContextIDs: pinnedIDs
        )
        let restoredState: InfoTileListState<InfoTileEntity>
        if freshTiles.isEmpty {
            restoredState = InfoTileListState(items: [])
        } else {
            let snapshotToRestore = !currentState.items.isEmpty
                ? currentState.makeSnapshot()
                : lastRestoredColumnSnapshots[WorkspaceTopTab.context.rawValue]?[WorkspaceTopColumnKind.context.rawValue]
            restoredState = InfoTileListState.restoring(
                from: snapshotToRestore,
                defaultTiles: freshTiles
            )
        }
        var tabMap = columnTilesByTabAndKind[.context] ?? [:]
        tabMap[.context] = restoredState
        columnTilesByTabAndKind[.context] = tabMap
    }

    /// Синхронизирует колонку `Telemetry` с актуальным снимком телеметрии сессии `AgentSessionTelemetrySnapshot`,
    /// перестраивая 3-уровневое дерево плашек `[SUM] -> [TURN] -> [THK]/[DEC]/[EXC]` (а для спящего субагента без ходов — честно возвращая `[]` (`0`) — `AC-2`, `AC-10`).
    public func applyTelemetrySnapshot(
        _ snapshot: AgentSessionTelemetrySnapshot,
        subagentState: SubagentLifecycleState = .sleeping
    ) {
        self.telemetrySnapshot = snapshot
        let isSleepingSubagentWithoutTelemetry = actorTag.isSubAgent
            && subagentState == .sleeping
            && snapshot.turns.isEmpty
            && !snapshot.isAnyTurnRunning

        if isSleepingSubagentWithoutTelemetry {
            var tabMap = columnTilesByTabAndKind[.telemetry] ?? [:]
            tabMap[.telemetry] = InfoTileListState(items: [])
            columnTilesByTabAndKind[.telemetry] = tabMap
            return
        }

        let freshTiles = WorkspaceTelemetryTileTreeBuilder.buildTiles(from: snapshot)
        let currentState = tileListState(for: .telemetry, kind: .telemetry)
        let snapshotToRestore = !currentState.items.isEmpty
            ? currentState.makeSnapshot()
            : lastRestoredColumnSnapshots[WorkspaceTopTab.telemetry.rawValue]?[WorkspaceTopColumnKind.telemetry.rawValue]
        let restoredState = InfoTileListState.restoring(
            from: snapshotToRestore,
            defaultTiles: freshTiles,
            fallbackSelectedID: freshTiles.first?.id
        )
        var tabMap = columnTilesByTabAndKind[.telemetry] ?? [:]
        tabMap[.telemetry] = restoredState
        columnTilesByTabAndKind[.telemetry] = tabMap
    }

    // MARK: - Сериализуемый слепок и восстановление состояния агента для сессии чата (AC-3, AC-5, AC-6, AC-8)

    /// Создаёт сериализуемый слепок состояния агента (активная вкладка, порядок и булавки всех колонок, черновик промпта).
    public func makeSessionSnapshot() -> SessionAgentWorkspaceSnapshot {
        var serializedColumns: [String: [String: SessionTileListSnapshot]] = [:]
        for tab in WorkspaceTopTab.allCases {
            guard let kindsMap = columnTilesByTabAndKind[tab] else { continue }
            var kindSnapshots: [String: SessionTileListSnapshot] = [:]
            for (kind, state) in kindsMap {
                if state.items.isEmpty, let preserved = lastRestoredColumnSnapshots[tab.rawValue]?[kind.rawValue] {
                    kindSnapshots[kind.rawValue] = preserved
                } else {
                    kindSnapshots[kind.rawValue] = state.makeSnapshot()
                }
            }
            serializedColumns[tab.rawValue] = kindSnapshots
        }
        return SessionAgentWorkspaceSnapshot(
            selectedTabRawValue: selectedTab.rawValue,
            columnTilesByTabAndKind: serializedColumns,
            promptDraftText: promptComposerViewModel.promptText
        )
    }

    /// Восстанавливает состояние агента из сохранённого слепка сессии (либо сбрасывает к чистым дефолтным значениям при `snapshot == nil` для нового чата).
    public func applySessionSnapshot(
        _ snapshot: SessionAgentWorkspaceSnapshot?,
        modelCatalog: LLMModelCatalogConfiguration,
        harnessCatalog: HarnessCatalogSnapshot = .empty,
        disabledHarnessIDs: Set<String> = [],
        contextGraph: ContextGraphSnapshot = .empty,
        telemetrySnapshot: AgentSessionTelemetrySnapshot? = nil,
        mcpAccessPolicy: SubagentMCPAccessPolicy = .inherited,
        subagentState: SubagentLifecycleState = .sleeping,
        subagentWorkingContext: SubagentWorkingContextSnapshot = .empty
    ) {
        if let telemetrySnapshot {
            self.telemetrySnapshot = telemetrySnapshot
        }
        let defaultColumns = Self.makeDefaultColumnTiles(
            for: actorTag,
            harnessCatalog: harnessCatalog,
            disabledHarnessIDs: disabledHarnessIDs,
            modelCatalog: modelCatalog,
            contextGraph: contextGraph,
            telemetrySnapshot: self.telemetrySnapshot,
            mcpAccessPolicy: mcpAccessPolicy,
            subagentState: subagentState
        )
        let freshModelTiles = WorkspaceSampleTileCatalog.makeLocalizedModelModuleTiles(
            for: actorTag,
            catalog: modelCatalog
        )

        guard let snapshot else {
            lastRestoredColumnSnapshots = [:]
            tabState.select(.pipeline)
            var resetColumns = defaultColumns
            var pipelineMap = resetColumns[.pipeline] ?? [:]
            pipelineMap[.models] = InfoTileListState(items: freshModelTiles)
            resetColumns[.pipeline] = pipelineMap
            columnTilesByTabAndKind = resetColumns
            if actorTag.isSubAgent {
                applySubagentContext(
                    lifecycleState: subagentState,
                    snapshot: subagentWorkingContext,
                    contextGraph: contextGraph
                )
            }
            promptComposerViewModel.promptText = ""
            promptComposerViewModel.clearPendingAttachments()
            return
        }

        lastRestoredColumnSnapshots = snapshot.columnTilesByTabAndKind

        if let restoredTab = WorkspaceTopTab(rawValue: snapshot.selectedTabRawValue) {
            tabState.select(restoredTab)
        } else {
            tabState.select(.pipeline)
        }

        var restoredColumns: [WorkspaceTopTab: [WorkspaceTopColumnKind: InfoTileListState<InfoTileEntity>]] = [:]
        for (tab, kindsMap) in defaultColumns {
            var updatedKindMap: [WorkspaceTopColumnKind: InfoTileListState<InfoTileEntity>] = [:]
            let savedKindMap = snapshot.columnTilesByTabAndKind[tab.rawValue] ?? [:]
            for (kind, defaultState) in kindsMap {
                let baseTiles = (tab == .pipeline && kind == .models) ? freshModelTiles : defaultState.items
                let tileSnapshot = savedKindMap[kind.rawValue]
                updatedKindMap[kind] = InfoTileListState.restoring(
                    from: tileSnapshot,
                    defaultTiles: baseTiles
                )
            }
            restoredColumns[tab] = updatedKindMap
        }
        columnTilesByTabAndKind = restoredColumns
        if actorTag.isSubAgent {
            applySubagentContext(
                lifecycleState: subagentState,
                snapshot: subagentWorkingContext,
                contextGraph: contextGraph
            )
        }
        promptComposerViewModel.promptText = snapshot.promptDraftText
        promptComposerViewModel.clearPendingAttachments()
    }

    // MARK: - Канонические стартовые наборы плиток по умолчанию (Zero Magic в View / 100% DRY)

    nonisolated public static func makeDefaultColumnTiles(
        for actorTag: AgentActorTag,
        harnessCatalog: HarnessCatalogSnapshot = .empty,
        disabledHarnessIDs: Set<String> = [],
        modelCatalog: LLMModelCatalogConfiguration = LLMModelCatalogConfiguration(),
        contextGraph: ContextGraphSnapshot = .empty,
        telemetrySnapshot: AgentSessionTelemetrySnapshot? = nil,
        mcpAccessPolicy: SubagentMCPAccessPolicy = .inherited,
        subagentState: SubagentLifecycleState = .sleeping
    ) -> [WorkspaceTopTab: [WorkspaceTopColumnKind: InfoTileListState<InfoTileEntity>]] {
        WorkspaceSampleTileCatalog.makeDefaultColumnTiles(
            for: actorTag,
            harnessCatalog: harnessCatalog,
            disabledHarnessIDs: disabledHarnessIDs,
            modelCatalog: modelCatalog,
            contextGraph: contextGraph,
            telemetrySnapshot: telemetrySnapshot,
            mcpAccessPolicy: mcpAccessPolicy,
            subagentState: subagentState
        )
    }
}
