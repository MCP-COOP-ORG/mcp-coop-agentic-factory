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
        resolvedPromptComposerViewModel.onSubmitPrompt = { [weak self, weak resolvedOutputViewModel] submittedPrompt in
            resolvedOutputViewModel?.appendUserPrompt(submittedPrompt)
            existingSubmitHandler?(submittedPrompt)
            if let self {
                self.onPromptSubmitted?(self.actorTag, submittedPrompt)
            }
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

    // MARK: - Канонические стартовые наборы плиток по умолчанию (Zero Magic в View / 100% DRY)

    nonisolated public static func makeDefaultColumnTiles(
        for actorTag: AgentActorTag
    ) -> [WorkspaceTopTab: [WorkspaceTopColumnKind: InfoTileListState<InfoTileEntity>]] {
        WorkspaceSampleTileCatalog.makeDefaultColumnTiles(for: actorTag)
    }
}
