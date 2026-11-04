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
    public let outputViewModel: AgentOutputViewModel
    public let promptComposerViewModel: PromptComposerViewModel
    public var onPromptSubmitted: ((AgentActorTag, String) -> Void)?
    public var onPromptSubmittedWithAttachments: ((AgentActorTag, String, [AgentArtifactItem]) -> Void)?
    public var onRequestAttachContext: ((AgentActorTag, PromptContextAttachmentMode) -> Void)?
    public var onRemovePendingAttachment: ((AgentActorTag, AgentArtifactItem) -> Void)?

    public var id: String { actorTag.id }

    public var availableTabs: [WorkspaceTopTab] {
        tabState.availableTabs
    }

    public var selectedTab: WorkspaceTopTab {
        tabState.selectedTab
    }

    /// Возвращает упорядоченный список уникальных идентификаторов плиток хуков (`Pipeline -> Hooks` и `Harness -> Hooks`) для передачи в `AgentHookPayload`.
    public var activeHookTileIDs: [String] {
        let pipelineHooks = tileListState(for: .pipeline, kind: .hooks).items.map(\.id)
        let harnessHooks = tileListState(for: .harness, kind: .hooks).items.map(\.id)
        var seen: Set<String> = []
        return (pipelineHooks + harnessHooks).filter { seen.insert($0).inserted }
    }

    public init(
        actorTag: AgentActorTag,
        availableTabs: [WorkspaceTopTab] = WorkspaceTopTab.allCases,
        initialTab: WorkspaceTopTab = .pipeline,
        columnTilesByTabAndKind: [WorkspaceTopTab: [WorkspaceTopColumnKind: InfoTileListState<InfoTileEntity>]]? = nil,
        outputViewModel: AgentOutputViewModel? = nil,
        promptComposerViewModel: PromptComposerViewModel? = nil,
        onTabSelected: ((WorkspaceTopTab) -> Void)? = nil,
        onPromptSubmitted: ((AgentActorTag, String) -> Void)? = nil
    ) {
        self.actorTag = actorTag
        self.tabState = SegmentedTabState(
            availableTabs: availableTabs,
            initialTab: initialTab,
            onTabSelected: onTabSelected
        )
        self.columnTilesByTabAndKind = columnTilesByTabAndKind
            ?? Self.makeDefaultColumnTiles(for: actorTag)

        let resolvedOutputViewModel = outputViewModel ?? AgentOutputViewModel()
        let resolvedPromptComposerViewModel = promptComposerViewModel ?? PromptComposerViewModel()
        self.outputViewModel = resolvedOutputViewModel
        self.promptComposerViewModel = resolvedPromptComposerViewModel
        self.onPromptSubmitted = onPromptSubmitted

        let existingSubmitHandler = resolvedPromptComposerViewModel.onSubmitPrompt
        resolvedPromptComposerViewModel.onSubmitPrompt = { [weak self, weak resolvedOutputViewModel, weak resolvedPromptComposerViewModel] submittedPrompt in
            let submittedAttachments = resolvedPromptComposerViewModel?.pendingAttachments ?? []
            resolvedPromptComposerViewModel?.clearPendingAttachments()
            resolvedOutputViewModel?.appendUserPrompt(submittedPrompt)
            existingSubmitHandler?(submittedPrompt)
            if let self {
                self.onPromptSubmitted?(self.actorTag, submittedPrompt)
                self.onPromptSubmittedWithAttachments?(self.actorTag, submittedPrompt, submittedAttachments)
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
    }

    // MARK: - Сериализуемый слепок и восстановление состояния агента для сессии чата (AC-3, AC-5, AC-6)

    /// Создаёт сериализуемый слепок состояния агента (активная вкладка, порядок и булавки всех колонок, черновик промпта).
    public func makeSessionSnapshot() -> SessionAgentWorkspaceSnapshot {
        var serializedColumns: [String: [String: SessionTileListSnapshot]] = [:]
        for tab in WorkspaceTopTab.allCases {
            guard let kindsMap = columnTilesByTabAndKind[tab] else { continue }
            var kindSnapshots: [String: SessionTileListSnapshot] = [:]
            for (kind, state) in kindsMap {
                kindSnapshots[kind.rawValue] = state.makeSnapshot()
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
        modelCatalog: LLMModelCatalogConfiguration
    ) {
        let defaultColumns = Self.makeDefaultColumnTiles(for: actorTag)
        let freshModelTiles = WorkspaceSampleTileCatalog.makeLocalizedModelModuleTiles(
            for: actorTag,
            catalog: modelCatalog
        )

        guard let snapshot else {
            tabState.select(.pipeline)
            var resetColumns = defaultColumns
            var pipelineMap = resetColumns[.pipeline] ?? [:]
            pipelineMap[.models] = InfoTileListState(items: freshModelTiles)
            resetColumns[.pipeline] = pipelineMap
            columnTilesByTabAndKind = resetColumns
            promptComposerViewModel.promptText = ""
            promptComposerViewModel.clearPendingAttachments()
            return
        }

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
        promptComposerViewModel.promptText = snapshot.promptDraftText
        promptComposerViewModel.clearPendingAttachments()
    }

    // MARK: - Канонические стартовые наборы плиток по умолчанию (Zero Magic в View / 100% DRY)

    nonisolated public static func makeDefaultColumnTiles(
        for actorTag: AgentActorTag
    ) -> [WorkspaceTopTab: [WorkspaceTopColumnKind: InfoTileListState<InfoTileEntity>]] {
        WorkspaceSampleTileCatalog.makeDefaultColumnTiles(for: actorTag)
    }
}
