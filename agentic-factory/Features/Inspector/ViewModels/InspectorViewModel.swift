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
    private var isRestoringSnapshot: Bool = false

    /// Дочерняя ViewModel изолированной фичи `Features/AgentLogs`.
    public let logsViewModel: AgentLogsViewModel
    /// Дочерняя ViewModel изолированной фичи `Features/AgentChanges`.
    public let changesViewModel: AgentChangesViewModel
    /// Дочерняя ViewModel изолированной фичи `Features/AgentArtifacts`.
    public let artifactsViewModel: AgentArtifactsViewModel

    /// Колбэк уведомления об изменении состояния инспектора (вкладки, фильтра сортировки или свёрнутых групп) для сохранения в `manifest.json` активного чата (`AC-4`).
    public var onInspectorStateDidChange: ((SessionInspectorSnapshot) -> Void)?

    /// Колбэк явного выбора вкладки инспектора пользователем для реактивной актуализации данных активной вкладки.
    public var onTabSelected: ((InspectorTab) -> Void)?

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
        self.onTabSelected = onTabSelected
        self.tabState = SegmentedTabState(
            availableTabs: availableTabs,
            initialTab: initialTab
        )
        let resolvedLogsVM = logsViewModel ?? AgentLogsViewModel(pickerConfig: sortPickerConfig)
        let resolvedChangesVM = changesViewModel ?? AgentChangesViewModel(pickerConfig: sortPickerConfig)
        let resolvedArtifactsVM = artifactsViewModel ?? AgentArtifactsViewModel(pickerConfig: sortPickerConfig)
        self.logsViewModel = resolvedLogsVM
        self.changesViewModel = resolvedChangesVM
        self.artifactsViewModel = resolvedArtifactsVM

        bindChildStateObservation()
    }

    /// Переключает активную вкладку инспектора.
    public func selectTab(_ tab: InspectorTab) {
        let previous = tabState.selectedTab
        tabState.select(tab)
        if tabState.selectedTab != previous {
            notifyInspectorStateChangedIfNeeded()
        }
    }

    /// Позволяет динамически сконфигурировать набор доступных вкладок инспектора.
    public func configureTabs(_ tabs: [InspectorTab]) {
        let previous = tabState.selectedTab
        tabState.configure(tabs)
        if tabState.selectedTab != previous {
            notifyInspectorStateChangedIfNeeded()
        }
    }

    // MARK: - Снимок и восстановление состояния инспектора для сессии чата (AC-4, AC-5, AC-6)

    /// Формирует полный сериализуемый слепок текущего состояния инспектора (`Logs / Changes / Artifacts`, фильтры и свёрнутые группы).
    public func makeInspectorSnapshot() -> SessionInspectorSnapshot {
        SessionInspectorSnapshot(
            selectedTabRawValue: selectedTab.rawValue,
            selectedLogCriterionRawValue: logsViewModel.activeCriterion?.rawValue,
            selectedChangeCriterionRawValue: changesViewModel.activeCriterion?.rawValue,
            selectedArtifactCriterionRawValue: artifactsViewModel.activeCriterion?.rawValue,
            collapsedChangeDirectories: changesViewModel.groupExpansionState.collapsedKeys.sorted(),
            collapsedArtifactCategories: artifactsViewModel.groupExpansionState.collapsedKeys.map(\.rawValue).sorted()
        )
    }

    /// Применяет сохранённый слепок состояния инспектора (либо сбрасывает к чистому состоянию по умолчанию при `snapshot == nil` для нового чата).
    public func applyInspectorSnapshot(_ snapshot: SessionInspectorSnapshot?) {
        isRestoringSnapshot = true
        defer { isRestoringSnapshot = false }

        guard let snapshot else {
            tabState.select(.logs)
            logsViewModel.resetSort()
            changesViewModel.resetSort()
            changesViewModel.expandAllDirectories()
            artifactsViewModel.resetSort()
            artifactsViewModel.expandAllCategories()
            return
        }

        if let restoredTab = InspectorTab(rawValue: snapshot.selectedTabRawValue) {
            tabState.select(restoredTab)
        } else {
            tabState.select(.logs)
        }

        logsViewModel.restoreSortCriterion(fromRawValue: snapshot.selectedLogCriterionRawValue)
        changesViewModel.restoreSortCriterion(fromRawValue: snapshot.selectedChangeCriterionRawValue)
        changesViewModel.replaceCollapsedGroupKeys(Set(snapshot.collapsedChangeDirectories))

        artifactsViewModel.restoreSortCriterion(fromRawValue: snapshot.selectedArtifactCriterionRawValue)
        let collapsedKinds = Set(snapshot.collapsedArtifactCategories.compactMap(AgentArtifactKind.init(rawValue:)))
        artifactsViewModel.replaceCollapsedGroupKeys(collapsedKinds)
    }

    private func bindChildStateObservation() {
        tabState.onTabSelected = { [weak self] selected in
            guard let self, !self.isRestoringSnapshot else {
                return
            }
            self.onTabSelected?(selected)
        }
        logsViewModel.tabViewModel.onSortStateDidChange = { [weak self] in
            self?.notifyInspectorStateChangedIfNeeded()
        }
        changesViewModel.tabViewModel.onSortStateDidChange = { [weak self] in
            self?.notifyInspectorStateChangedIfNeeded()
        }
        artifactsViewModel.tabViewModel.onSortStateDidChange = { [weak self] in
            self?.notifyInspectorStateChangedIfNeeded()
        }
        changesViewModel.onGroupExpansionChanged = { [weak self] in
            self?.notifyInspectorStateChangedIfNeeded()
        }
        artifactsViewModel.onGroupExpansionChanged = { [weak self] in
            self?.notifyInspectorStateChangedIfNeeded()
        }
    }

    private func notifyInspectorStateChangedIfNeeded() {
        guard !isRestoringSnapshot else {
            return
        }
        onInspectorStateDidChange?(makeInspectorSnapshot())
    }
}
