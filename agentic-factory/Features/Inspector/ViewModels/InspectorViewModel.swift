//
//  InspectorViewModel.swift
//  MCP Coop: Agentic Factory
//  Features/Inspector/ViewModels
//  Координатор вкладок инспектора (Clean Architecture / @Observable / DRY)
//

import Foundation
import Observation

/// Координатор правой колонки `Inspector` (`30%` ширины рабочей сцены).
/// Управляет верхним переключателем вкладок (`Logs`, `Changes`, `Artifacts`) и хранит дочерние ViewModel каждой вкладки,
/// чтобы выбранный фильтр сортировки и состояние раскрытых групп сохранялись при переключении между вкладками.
@Observable
@MainActor
public final class InspectorViewModel {
    private var tabState: SegmentedTabState<InspectorTab>

    /// Дочерняя ViewModel изолированной фичи `Features/AgentLogs`.
    public let logsViewModel: AgentLogsViewModel
    /// Дочерняя ViewModel изолированной фичи `Features/AgentChanges`.
    public let changesViewModel: AgentChangesViewModel
    /// Дочерняя ViewModel изолированной фичи `Features/AgentArtifacts`.
    public let artifactsViewModel: AgentArtifactsViewModel

    /// Упорядоченный список доступных вкладок инспектора.
    public var availableTabs: [InspectorTab] {
        tabState.availableTabs
    }

    /// Текущая выбранная вкладка инспектора (`Logs` по умолчанию).
    public var selectedTab: InspectorTab {
        tabState.selectedTab
    }

    /// Заголовок активной вкладки инспектора.
    public var title: String {
        selectedTab.title
    }

    public init(
        availableTabs: [InspectorTab] = Array(InspectorTab.allCases),
        initialTab: InspectorTab = .logs,
        sortPickerConfig: AppSegmentedPickerConfig = .sortBarIconOnly,
        logsViewModel: AgentLogsViewModel? = nil,
        changesViewModel: AgentChangesViewModel? = nil,
        artifactsViewModel: AgentArtifactsViewModel? = nil,
        onTabSelected: ((InspectorTab) -> Void)? = nil
    ) {
        self.tabState = SegmentedTabState(
            availableTabs: availableTabs,
            initialTab: initialTab,
            onTabSelected: onTabSelected
        )
        self.logsViewModel = logsViewModel ?? AgentLogsViewModel(pickerConfig: sortPickerConfig)
        self.changesViewModel = changesViewModel ?? AgentChangesViewModel(pickerConfig: sortPickerConfig)
        self.artifactsViewModel = artifactsViewModel ?? AgentArtifactsViewModel(pickerConfig: sortPickerConfig)
    }

    /// Переключает активную вкладку инспектора.
    public func selectTab(_ tab: InspectorTab) {
        tabState.select(tab)
    }

    /// Позволяет динамически сконфигурировать набор доступных вкладок инспектора.
    public func configureTabs(_ tabs: [InspectorTab]) {
        tabState.configure(tabs)
    }
}
