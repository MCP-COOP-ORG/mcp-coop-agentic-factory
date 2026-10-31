//
//  InspectorViewModel.swift
//  MCP Coop: Agentic Factory
//  Features/Inspector/ViewModels
//  Управление состоянием панели инспектора и изолированных фич вкладок (Logs / Changes / Artifacts) (SOLID / DRY)
//

import Foundation
import Observation

/// Единый протокол-обёртка для ViewModel изолированной фичи вкладки инспектора (`Logs`, `Changes`, `Artifacts`).
/// Обеспечивает 100% DRY без прокси-бойлерплейта: любая ViewModel вкладки, содержащая `tabViewModel: InspectorTabFeatureViewModel<Criterion>`,
/// автоматически получает полный контракт управления капсульной сортировкой, фильтрацией, скролл-маской и расчётом Accessibility ID строк.
@MainActor
public protocol InspectorTabViewModelDelegating: AnyObject {
    associatedtype Criterion: InspectorSortCriterion
    var tabViewModel: InspectorTabFeatureViewModel<Criterion> { get }
}

public extension InspectorTabViewModelDelegating {
    var sortBarAccessibilityID: String { tabViewModel.sortBarAccessibilityID }
    var contentAccessibilityID: String { tabViewModel.contentAccessibilityID }
    var scrollFadeState: ScrollEdgeFadeState { tabViewModel.scrollFadeState }

    var pickerConfig: AppSegmentedPickerConfig {
        get { tabViewModel.pickerConfig }
        set { tabViewModel.pickerConfig = newValue }
    }

    var sortState: AppSortState<Criterion> { tabViewModel.sortState }
    var options: [AppSortOption<Criterion>] { tabViewModel.options }
    var selectedOption: AppSortOption<Criterion> { tabViewModel.selectedOption }
    var activeCriterion: Criterion? { tabViewModel.activeCriterion }
    var isResetSelected: Bool { tabViewModel.isResetSelected }

    func selectSortOption(_ option: AppSortOption<Criterion>) {
        tabViewModel.selectSortOption(option)
    }

    func selectCriterion(_ criterion: Criterion) {
        tabViewModel.selectCriterion(criterion)
    }

    func resetSort() {
        tabViewModel.resetSort()
    }

    func configureCriteria(_ criteria: [Criterion]) {
        tabViewModel.configureCriteria(criteria)
    }

    func updateScrollFadeState(_ newState: ScrollEdgeFadeState) {
        tabViewModel.updateScrollFadeState(newState)
    }

    /// Единый метод расчёта стабильного `accessibilityIdentifier` для строки элемента в потоке инспектора (`Logs` / `Changes`) без дублирования кода (`100% DRY`).
    func resolveRowAccessibilityID<Item: InspectorCriterionAssociable>(
        for item: Item,
        primarySampleIDs: Set<UUID>
    ) -> String where Item.Criterion == Criterion, Item.ID == UUID {
        if primarySampleIDs.contains(item.id) {
            return item.criterion.rowAccessibilityID
        }
        return Criterion.rowAccessibilityPrefix + item.id.uuidString
    }
}

/// Обобщённая ViewModel отдельной вкладки инспектора с капсульной сортировкой сверху, фильтрацией элементов и состоянием скролл-маски (100% DRY).
/// Исключает дублирование прокси-методов выбора/сброса сортировки, фильтрации доменных элементов и расчёта градиентного затухания краёв скролла между `Logs`, `Changes` и `Artifacts`.
@Observable
@MainActor
public final class InspectorTabFeatureViewModel<Criterion: InspectorSortCriterion> {
    public let sortBarAccessibilityID: String
    public let contentAccessibilityID: String
    public var pickerConfig: AppSegmentedPickerConfig
    public private(set) var sortState: AppSortState<Criterion>

    /// Состояние верхней и нижней градиентных масок затухания краёв при вертикальном скролле списка элементов вкладки инспектора (`DRY`).
    public private(set) var scrollFadeState: ScrollEdgeFadeState = .hidden

    public var options: [AppSortOption<Criterion>] {
        sortState.options
    }

    public var selectedOption: AppSortOption<Criterion> {
        sortState.selectedOption
    }

    public var activeCriterion: Criterion? {
        sortState.activeCriterion
    }

    public var isResetSelected: Bool {
        sortState.isResetSelected
    }

    public init(
        criteria: [Criterion] = Array(Criterion.allCases),
        resetAccessibilityID: String? = nil,
        sortBarAccessibilityID: String? = nil,
        contentAccessibilityID: String? = nil,
        pickerConfig: AppSegmentedPickerConfig = .sortBarIconOnly,
        initialCriterion: Criterion? = nil
    ) {
        self.sortBarAccessibilityID = sortBarAccessibilityID ?? Criterion.sortBarAccessibilityID
        self.contentAccessibilityID = contentAccessibilityID ?? Criterion.contentAccessibilityID
        self.pickerConfig = pickerConfig
        self.sortState = AppSortState(
            criteria: criteria,
            resetAccessibilityID: resetAccessibilityID ?? Criterion.resetAccessibilityID,
            initialCriterion: initialCriterion
        )
    }

    /// Выбирает указанную опцию в капсульной панели сортировки (включая `.reset`).
    public func selectSortOption(_ option: AppSortOption<Criterion>) {
        sortState.select(option)
    }

    /// Выбирает конкретный доменный критерий сортировки/фильтрации.
    public func selectCriterion(_ criterion: Criterion) {
        sortState.selectCriterion(criterion)
    }

    /// Сбрасывает активный фильтр к первому элементу слева («Все / Сбросить сортировку»).
    public func resetSort() {
        sortState.reset()
    }

    /// Обновляет набор доступных критериев сортировки вкладки.
    public func configureCriteria(_ criteria: [Criterion]) {
        sortState.configureCriteria(criteria)
    }

    /// Обновляет состояние градиентной маски затухания краёв при вертикальном скролле (`DRY` для всех вкладок инспектора).
    public func updateScrollFadeState(_ newState: ScrollEdgeFadeState) {
        if scrollFadeState != newState {
            scrollFadeState = newState
        }
    }

    /// Сбрасывает состояние градиентной маски затухания краёв к `.hidden`.
    public func resetScrollFadeState() {
        scrollFadeState = .hidden
    }

    /// Универсальный обобщённый фильтр коллекции доменных элементов по активному критерию сортировки (100% DRY).
    public func filterItems<Item: InspectorCriterionAssociable>(_ items: [Item]) -> [Item] where Item.Criterion == Criterion {
        guard let activeCriterion else {
            return items
        }
        return items.filter { $0.criterion == activeCriterion }
    }
}

/// Специализированный тип ViewModel для вкладки `Artifacts` (пока используется обобщённый каркас).
public typealias ArtifactsInspectorViewModel = InspectorTabFeatureViewModel<AgentArtifactKind>

/// ViewModel независимой колонки инспектора (`Features/Inspector`),
/// занимающей 30% (но не менее `inspectorColumnMinWidth = 200pt`) рабочей области.
/// Координирует верхний переключатель вкладок `Logs`, `Changes`, `Artifacts` и хранит дочерние ViewModel каждой фичи,
/// сохраняя состояние их сортировки при переключении между вкладками.
@Observable
@MainActor
public final class InspectorViewModel {
    private var tabState: SegmentedTabState<InspectorTab>

    public let logsViewModel: AgentLogsViewModel
    public let changesViewModel: AgentChangesViewModel
    public let artifactsViewModel: ArtifactsInspectorViewModel

    public var availableTabs: [InspectorTab] { tabState.availableTabs }
    public var selectedTab: InspectorTab { tabState.selectedTab }
    public var title: String { selectedTab.title }

    public var onTabSelected: ((InspectorTab) -> Void)? {
        get { tabState.onTabSelected }
        set { tabState.onTabSelected = newValue }
    }

    public init(
        availableTabs: [InspectorTab] = InspectorTab.allCases,
        initialTab: InspectorTab = .logs,
        sortPickerConfig: AppSegmentedPickerConfig = .sortBarIconOnly,
        logsViewModel: AgentLogsViewModel? = nil,
        changesViewModel: AgentChangesViewModel? = nil,
        artifactsViewModel: ArtifactsInspectorViewModel? = nil,
        onTabSelected: ((InspectorTab) -> Void)? = nil
    ) {
        self.tabState = SegmentedTabState(
            availableTabs: availableTabs,
            initialTab: initialTab,
            onTabSelected: onTabSelected
        )
        self.logsViewModel = logsViewModel ?? AgentLogsViewModel(pickerConfig: sortPickerConfig)
        self.changesViewModel = changesViewModel ?? AgentChangesViewModel(pickerConfig: sortPickerConfig)
        self.artifactsViewModel = artifactsViewModel ?? ArtifactsInspectorViewModel(pickerConfig: sortPickerConfig)
    }

    public func selectTab(_ tab: InspectorTab) {
        tabState.select(tab)
    }

    public func configureTabs(_ tabs: [InspectorTab]) {
        tabState.configure(tabs)
    }
}
