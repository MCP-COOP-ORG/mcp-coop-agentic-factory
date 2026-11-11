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
    @ObservationIgnored public var onPromptSubmitted: ((AgentActorTag, String, [AgentArtifactItem]) -> Void)?
    @ObservationIgnored public var onPromptSubmittedWithMentions: ((AgentActorTag, String, [AgentArtifactItem], [AtMentionAttachment]) -> Void)?
    @ObservationIgnored public var onStopRequested: ((AgentActorTag) -> Void)?
    @ObservationIgnored public var onRequestAttachContext: ((AgentActorTag, PromptContextAttachmentMode) -> Void)?
    @ObservationIgnored public var onRemovePendingAttachment: ((AgentActorTag, AgentArtifactItem) -> Void)?
    @ObservationIgnored public var onUndoTurnRequested: ((AgentActorTag, ConversationUndoConfirmationState) -> Void)?
    @ObservationIgnored public var onCopyTextRequested: ((String) -> Void)?
    @ObservationIgnored public var onRevealInFinderRequested: ((String) -> Void)?
    @ObservationIgnored public var onDismissStickySlashMode: ((AgentActorTag) -> Void)?
    @ObservationIgnored public var onSelectLocalPermissionMode: ((AgentLocalPermissionMode) -> Void)?
    @ObservationIgnored public var onSelectGrillOption: ((AgentActorTag, UUID, InteractiveGrillOption) -> Void)?
    @ObservationIgnored public var onProceedWithPlan: ((AgentActorTag, UUID) -> Void)?
    @ObservationIgnored public var onOpenLiveBrowserRequested: (() -> Void)?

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
        onPromptSubmitted: ((AgentActorTag, String, [AgentArtifactItem]) -> Void)? = nil,
        onPromptSubmittedWithMentions: ((AgentActorTag, String, [AgentArtifactItem], [AtMentionAttachment]) -> Void)? = nil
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
        self.onPromptSubmittedWithMentions = onPromptSubmittedWithMentions

        let existingSubmitHandler = resolvedPromptComposerViewModel.onSubmitPrompt
        resolvedPromptComposerViewModel.onSubmitPrompt = { [weak self, weak resolvedOutputViewModel, weak resolvedPromptComposerViewModel] submittedPrompt in
            let submittedAttachments = resolvedPromptComposerViewModel?.pendingAttachments ?? []
            let submittedMentions = resolvedPromptComposerViewModel?.pendingMentions ?? []
            resolvedPromptComposerViewModel?.clearPendingAttachments()
            resolvedPromptComposerViewModel?.clearPendingMentions()

            let availableCommands = resolvedPromptComposerViewModel?.availableSlashCommands ?? []
            let matchedSlug = SlashCommandInputParser.extractExplicitCommand(
                from: submittedPrompt,
                catalog: availableCommands
            )?.descriptor.slug

            resolvedOutputViewModel?.appendUserPrompt(
                submittedPrompt,
                attachments: submittedAttachments,
                mentions: submittedMentions,
                invokedSlashCommandSlug: matchedSlug
            )
            existingSubmitHandler?(submittedPrompt)
            if let self {
                self.onPromptSubmittedWithMentions?(self.actorTag, submittedPrompt, submittedAttachments, submittedMentions)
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
        resolvedPromptComposerViewModel.onSelectLocalPermissionMode = { [weak self] mode in
            self?.onSelectLocalPermissionMode?(mode)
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
            resolvedPromptComposerViewModel?.clearPendingMentions()
            if !undoState.mentions.isEmpty {
                resolvedPromptComposerViewModel?.restorePendingMentions(undoState.mentions)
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
        let existingOpenBrowserHandler = resolvedOutputViewModel.onOpenLiveBrowserRequested
        resolvedOutputViewModel.onOpenLiveBrowserRequested = { [weak self] in
            existingOpenBrowserHandler?()
            self?.onOpenLiveBrowserRequested?()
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

    private func restoreAndSetColumnTiles(
        _ freshTiles: [InfoTileEntity],
        for tab: WorkspaceTopTab,
        kind: WorkspaceTopColumnKind,
        fallbackSelectedID: String? = nil
    ) {
        let restoredState: InfoTileListState<InfoTileEntity>
        if freshTiles.isEmpty {
            restoredState = InfoTileListState(items: [])
        } else {
            let currentState = tileListState(for: tab, kind: kind)
            let snapshotToRestore = !currentState.items.isEmpty
                ? currentState.makeSnapshot()
                : lastRestoredColumnSnapshots[tab.rawValue]?[kind.rawValue]
            restoredState = InfoTileListState.restoring(
                from: snapshotToRestore,
                defaultTiles: freshTiles,
                fallbackSelectedID: fallbackSelectedID
            )
        }
        var tabMap = columnTilesByTabAndKind[tab] ?? [:]
        tabMap[kind] = restoredState
        columnTilesByTabAndKind[tab] = tabMap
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
            restoreAndSetColumnTiles(rawColumns[tab]?[kind] ?? [], for: tab, kind: kind)
        }
    }

    /// Синхронизирует колонку `Context` главного агента `[MA]` с актуальным снимком графа контекста `ContextGraphSnapshot`,
    /// сохраняя пользовательские булавки (`Pin`) и выбранный элемент (`AC-1`, `AC-4`, `AC-5`, `AC-9`).
    public func applyContextGraph(_ contextGraph: ContextGraphSnapshot) {
        guard !actorTag.isSubAgent else {
            return
        }
        let freshTiles = WorkspaceContextTileTreeBuilder.makeContextTiles(from: contextGraph)
        restoreAndSetColumnTiles(freshTiles, for: .context, kind: .context)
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
        let freshTiles = WorkspaceSubagentContextTileBuilder.buildTiles(
            actorTag: actorTag,
            lifecycleState: lifecycleState,
            snapshot: snapshot,
            contextGraphSnapshot: contextGraph
        )
        restoreAndSetColumnTiles(freshTiles, for: .context, kind: .context)
    }

    /// Синхронизирует колонку `Telemetry` с актуальным снимком телеметрии сессии `AgentSessionTelemetrySnapshot`,
    /// перестраивая 3-уровневое дерево плашек `[SUM] -> [TURN] -> [THK]/[DEC]/[EXC]` (а для спящего субагента без ходов — честно возвращая `[]` (`0`) — `AC-2`, `AC-10`).
    public func applyTelemetrySnapshot(
        _ snapshot: AgentSessionTelemetrySnapshot,
        subagentState: SubagentLifecycleState = .sleeping
    ) {
        self.telemetrySnapshot = snapshot
        if WorkspaceSampleTileCatalog.shouldHideSleepingSubagentTelemetry(
            actorTag: actorTag,
            subagentState: subagentState,
            snapshot: snapshot
        ) {
            restoreAndSetColumnTiles([], for: .telemetry, kind: .telemetry)
            return
        }

        let freshTiles = WorkspaceTelemetryTileTreeBuilder.buildTiles(from: snapshot)
        restoreAndSetColumnTiles(
            freshTiles,
            for: .telemetry,
            kind: .telemetry,
            fallbackSelectedID: freshTiles.first?.id
        )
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
