//
//  InspectorViewModel.swift
//  MCP Coop: Agentic Factory
//  Features/Inspector/ViewModels
//  Координатор вкладок инспектора, обобщённая ViewModel вкладки с сортировкой, делегированием и управлением раскрытием групп (Clean Architecture / @Observable / DRY)
//

import Foundation
import Observation

/// Протокол делегирования API верхней капсулы сортировки и состояния скролла от конкретной фичи инспектора (`AgentLogsViewModel`, `AgentChangesViewModel`, `AgentArtifactsViewModel`)
/// к встроенной `InspectorTabFeatureViewModel<Criterion>` (100% DRY / Zero Boilerplate).
/// Избавляет все ViewModel вкладок инспектора от ручного дублирования прокси-свойств и методов выбора/сброса фильтра.
@MainActor
public protocol InspectorTabViewModelDelegating: AnyObject {
    associatedtype Criterion: InspectorSortCriterion
    var tabViewModel: InspectorTabFeatureViewModel<Criterion> { get }
}

public extension InspectorTabViewModelDelegating {
    var sortState: AppSortState<Criterion> {
        tabViewModel.sortState
    }

    var pickerConfig: AppSegmentedPickerConfig {
        tabViewModel.pickerConfig
    }

    var scrollFadeState: ScrollEdgeFadeState {
        tabViewModel.scrollFadeState
    }

    var options: [AppSortOption<Criterion>] {
        tabViewModel.options
    }

    var selectedOption: AppSortOption<Criterion> {
        tabViewModel.selectedOption
    }

    var activeCriterion: Criterion? {
        tabViewModel.activeCriterion
    }

    var isResetSelected: Bool {
        tabViewModel.isResetSelected
    }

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

    func configurePicker(_ config: AppSegmentedPickerConfig) {
        tabViewModel.configurePicker(config)
    }

    func updateScrollFadeState(_ newState: ScrollEdgeFadeState) {
        tabViewModel.updateScrollFadeState(newState)
    }

    func resetScrollFadeState() {
        tabViewModel.resetScrollFadeState()
    }

    func resolveRowAccessibilityID<Item: InspectorCriterionAssociable>(
        for item: Item,
        primarySampleIDs: Set<UUID>
    ) -> String where Item.Criterion == Criterion, Item.ID == UUID {
        tabViewModel.resolveRowAccessibilityID(
            for: item,
            primarySampleIDs: primarySampleIDs
        )
    }
}

/// Обобщённое состояние раскрытия/сворачивания групп инспектора (`Changes` — папки по `String`, `Artifacts` — категории по `AgentArtifactKind`) (`100% DRY`).
/// По умолчанию множество свёрнутых ключей пусто — все группы открыты (`isExpanded == true`).
public struct InspectorGroupExpansionState<Key: Hashable & Sendable>: Sendable, Equatable {
    public private(set) var collapsedKeys: Set<Key> = []

    public init(collapsedKeys: Set<Key> = []) {
        self.collapsedKeys = collapsedKeys
    }

    /// Возвращает `true`, если группа по ключу раскрыта (не входит в `collapsedKeys`).
    public func isExpanded(_ key: Key) -> Bool {
        !collapsedKeys.contains(key)
    }

    /// Переключает состояние раскрытия группы по ключу.
    public mutating func toggle(_ key: Key) {
        if collapsedKeys.contains(key) {
            collapsedKeys.remove(key)
        } else {
            collapsedKeys.insert(key)
        }
    }

    /// Раскрывает все группы, очищая множество свёрнутых ключей.
    public mutating func expandAll() {
        collapsedKeys.removeAll()
    }
}

/// Обобщённая ViewModel отдельной модульной вкладки инспектора.
/// Инкапсулирует `AppSortState<Criterion>` с гарантированной первой кнопкой «Все» (Сброс),
/// фильтрацию списка элементов, формирование Accessibility ID строк и состояние градиентного затухания краёв скролла (`scrollFadeState`).
@Observable
@MainActor
public final class InspectorTabFeatureViewModel<Criterion: InspectorSortCriterion> {
    public private(set) var sortState: AppSortState<Criterion>
    public private(set) var pickerConfig: AppSegmentedPickerConfig
    public let sortBarAccessibilityID: String
    public let contentAccessibilityID: String
    /// Состояние градиентного затухания верхнего и нижнего краёв вертикального списка внутри вкладки инспектора.
    public private(set) var scrollFadeState: ScrollEdgeFadeState = .hidden

    /// Упорядоченный список опций капсульной панели сортировки (первая кнопка — всегда `.reset`).
    public var options: [AppSortOption<Criterion>] {
        sortState.options
    }

    /// Активная выбранная опция в капсульной панели сортировки.
    public var selectedOption: AppSortOption<Criterion> {
        sortState.selectedOption
    }

    /// Активный доменный критерий сортировки или `nil`, если выбрана первая кнопка «Все» (`.reset`).
    public var activeCriterion: Criterion? {
        sortState.activeCriterion
    }

    /// Возвращает `true`, если активна первая кнопка сброса («Все»).
    public var isResetSelected: Bool {
        sortState.isResetSelected
    }

    public init(
        criteria: [Criterion] = Array(Criterion.allCases),
        resetAccessibilityID: String? = nil,
        sortBarAccessibilityID: String? = nil,
        contentAccessibilityID: String? = nil,
        pickerConfig: AppSegmentedPickerConfig = .sortBarIconOnly,
        initialCriterion: Criterion? = nil,
        onSortChanged: ((AppSortOption<Criterion>) -> Void)? = nil
    ) {
        self.pickerConfig = pickerConfig
        self.sortBarAccessibilityID = sortBarAccessibilityID ?? Criterion.sortBarAccessibilityID
        self.contentAccessibilityID = contentAccessibilityID ?? Criterion.contentAccessibilityID
        self.sortState = AppSortState(
            criteria: criteria,
            resetAccessibilityID: resetAccessibilityID ?? Criterion.resetAccessibilityID,
            resetSymbol: Criterion.resetSystemImage,
            initialCriterion: initialCriterion,
            onOptionSelected: onSortChanged
        )
    }

    /// Выбирает опцию в капсуле сортировки (включая `.reset`).
    public func selectSortOption(_ option: AppSortOption<Criterion>) {
        sortState.select(option)
    }

    /// Выбирает конкретный доменный критерий сортировки/фильтрации.
    public func selectCriterion(_ criterion: Criterion) {
        sortState.selectCriterion(criterion)
    }

    /// Сбрасывает сортировку к первой кнопке «Все» (`.reset`).
    public func resetSort() {
        sortState.reset()
    }

    /// Динамически обновляет набор доступных критериев, сохраняя кнопку «Все» первой слева.
    public func configureCriteria(_ criteria: [Criterion]) {
        sortState.configureCriteria(criteria)
    }

    /// Динамически обновляет конфигурацию отображения капсулы сортировки (`.sortBarIconOnly` / `.sortBarIconAndTitle`).
    public func configurePicker(_ config: AppSegmentedPickerConfig) {
        guard pickerConfig != config else {
            return
        }
        pickerConfig = config
    }

    /// Обновляет состояние верхней и нижней масок затухания краёв скролла при изменении геометрии списка.
    public func updateScrollFadeState(_ newState: ScrollEdgeFadeState) {
        guard scrollFadeState != newState else {
            return
        }
        scrollFadeState = newState
    }

    /// Сбрасывает маску затухания краёв скролла в скрытое состояние (`.hidden`).
    public func resetScrollFadeState() {
        updateScrollFadeState(.hidden)
    }

    /// Универсальная фильтрация элементов потока по активному критерию сортировки (100% DRY между `Logs`, `Changes`, `Artifacts`).
    public func filterItems<Item: InspectorCriterionAssociable>(_ items: [Item]) -> [Item] where Item.Criterion == Criterion {
        guard let activeCriterion else {
            return items
        }
        return items.filter { $0.criterion == activeCriterion }
    }

    /// Формирует стабильный Accessibility ID для строки элемента:
    /// для эталонных первичных записей возвращает канонический ID критерия (`rowAccessibilityID`), а для остальных — с префиксом `rowAccessibilityPrefix`.
    public func resolveRowAccessibilityID<Item: InspectorCriterionAssociable>(
        for item: Item,
        primarySampleIDs: Set<UUID>
    ) -> String where Item.Criterion == Criterion, Item.ID == UUID {
        if primarySampleIDs.contains(item.id) {
            return item.criterion.rowAccessibilityID
        }
        return "\(Criterion.rowAccessibilityPrefix)\(item.criterion.id).\(item.id.uuidString)"
    }
}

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
