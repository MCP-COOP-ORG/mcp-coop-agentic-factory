//
//  WorkspaceAgentSession.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/Models
//  Изолированная сессия агента в рабочей области: хранит в памяти выбранный сегмент, поток вывода и черновик промпта с мгновенным восстановлением состояния (SRP / DRY / KISS)
//

import Foundation
import Observation

/// Изолированный контейнер состояния конкретного агента (`[MA]`, `[SA-1]`, `[SA-2]`) внутри `Workspace`.
/// Хранит в оперативной памяти:
/// - последнюю открытую вкладку верхней секции (`selectedTab`, при запуске приложения всегда стартует с `.pipeline`);
/// - собственный поток сообщений вывода (`outputViewModel`);
/// - собственный композер ввода промпта с черновиком текста (`promptComposerViewModel`).
/// При переключении между агентами в `WorkspaceViewModel` экземпляры не пересоздаются, что обеспечивает мгновенный рестор состояния (`O(1)`).
@Observable
@MainActor
public final class WorkspaceAgentSession: Identifiable {
    public let actorTag: AgentActorTag
    private var tabState: SegmentedTabState<WorkspaceTopTab>
    public let outputViewModel: AgentOutputViewModel
    public let promptComposerViewModel: PromptComposerViewModel

    public var id: String { actorTag.id }

    public var availableTabs: [WorkspaceTopTab] {
        tabState.availableTabs
    }

    public var selectedTab: WorkspaceTopTab {
        tabState.selectedTab
    }

    public init(
        actorTag: AgentActorTag,
        availableTabs: [WorkspaceTopTab] = WorkspaceTopTab.allCases,
        initialTab: WorkspaceTopTab = .pipeline,
        outputViewModel: AgentOutputViewModel? = nil,
        promptComposerViewModel: PromptComposerViewModel? = nil,
        onTabSelected: ((WorkspaceTopTab) -> Void)? = nil
    ) {
        self.actorTag = actorTag
        self.tabState = SegmentedTabState(
            availableTabs: availableTabs,
            initialTab: initialTab,
            onTabSelected: onTabSelected
        )
        let resolvedOutputViewModel = outputViewModel ?? AgentOutputViewModel()
        let resolvedPromptComposerViewModel = promptComposerViewModel ?? PromptComposerViewModel()
        self.outputViewModel = resolvedOutputViewModel
        self.promptComposerViewModel = resolvedPromptComposerViewModel

        let existingSubmitHandler = resolvedPromptComposerViewModel.onSubmitPrompt
        resolvedPromptComposerViewModel.onSubmitPrompt = { [weak resolvedOutputViewModel] submittedPrompt in
            resolvedOutputViewModel?.appendUserPrompt(submittedPrompt)
            existingSubmitHandler?(submittedPrompt)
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
}
