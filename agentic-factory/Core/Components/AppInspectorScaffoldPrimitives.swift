//
//  AppInspectorScaffoldPrimitives.swift
//  MCP Coop: Agentic Factory
//  Core/Components
//  Общие архитектурные примитивы инспектора: протоколы сортировки, делегирования потока и групп, обобщённая ViewModel вкладки и UI-каркасы (SOLID / DRY / Zero Magic Numbers)
//

import Foundation
import Observation
import SwiftUI

// MARK: - 1. Контракт критерия сортировки и фильтрации вкладки инспектора

/// Расширенный контракт критерия сортировки конкретной вкладки инспектора.
/// Инкапсулирует Accessibility ID первой кнопки сброса («Все»), самой капсулы сортировки,
/// контейнера контента и строк потока карточек.
public protocol InspectorSortCriterion: AppSortCriterion {
    static var resetAccessibilityID: String { get }
    static var resetSystemImage: String { get }
    static var sortBarAccessibilityID: String { get }
    static var contentAccessibilityID: String { get }
    static var rowAccessibilityPrefix: String { get }
    var rowAccessibilityID: String { get }
}

public extension InspectorSortCriterion {
    static var resetSystemImage: String { AppSymbols.sortResetAll }
    static var rowAccessibilityPrefix: String { "" }
    var rowAccessibilityID: String { "" }
}

// MARK: - 2. Протоколы делегирования ViewModel вкладки инспектора (100% DRY)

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

    func restoreSortCriterion(fromRawValue rawValue: String?) where Criterion: RawRepresentable, Criterion.RawValue == String {
        if let rawValue, let criterion = Criterion(rawValue: rawValue) {
            selectCriterion(criterion)
        } else {
            resetSort()
        }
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

/// Протокол однородного потока элементов вкладки инспектора (`Logs`, `Changes`, `Artifacts`),
/// устраняющий дублирование `customItems ?? defaultItems`, `filteredItems`, `setItems`, `resetToDefaultItems` и `rowAccessibilityID(for:)` (100% DRY).
@MainActor
public protocol InspectorStreamTabViewModelDelegating: InspectorTabViewModelDelegating {
    associatedtype Item: InspectorCriterionAssociable where Item.Criterion == Criterion, Item.ID == UUID
    var customItemsStorage: [Item]? { get set }
    static var primarySampleIDs: Set<UUID> { get }
    static func makeDefaultSampleItems() -> [Item]
}

public extension InspectorStreamTabViewModelDelegating {
    var streamItems: [Item] {
        customItemsStorage ?? Self.makeDefaultSampleItems()
    }

    var filteredStreamItems: [Item] {
        tabViewModel.filterItems(streamItems)
    }

    func replaceStreamItems(_ newItems: [Item]) {
        customItemsStorage = newItems
    }

    func resetStreamToDefaultItems() {
        customItemsStorage = nil
        tabViewModel.resetScrollFadeState()
    }

    func rowAccessibilityID(for item: Item) -> String {
        resolveRowAccessibilityID(for: item, primarySampleIDs: Self.primarySampleIDs)
    }
}

public extension InspectorStreamTabViewModelDelegating where Item: InspectorRuntimeSyncableItem {
    /// Единый алгоритм синхронизации элементов вкладки инспектора (`Changes`, `Artifacts`) с рантаймом (`100% DRY`):
    /// сохраняет существующий `UUID` для элементов с тем же `runtimeIdentityKey` (чтобы `EquatableView` не пересоздавал строки)
    /// и сбрасывает `selectedItemID`, если выбранный элемент был удалён.
    func replaceWithRuntimeItems(
        _ newItems: [Item],
        selectedItemID: inout UUID?
    ) {
        let existingMap = Dictionary(
            (customItemsStorage ?? []).map { ($0.runtimeIdentityKey, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let resolvedItems = newItems.map { item -> Item in
            guard let existing = existingMap[item.runtimeIdentityKey], existing.id != item.id else {
                return item
            }
            return existing.mergingRuntimeState(from: item)
        }
        customItemsStorage = resolvedItems
        if let currentSelectedID = selectedItemID,
           !resolvedItems.contains(where: { $0.id == currentSelectedID }) {
            selectedItemID = nil
        }
    }

    /// Единый алгоритм upsert элемента в поток вкладки инспектора (`Changes`, `Artifacts`) по `runtimeIdentityKey` с сохранением `UUID` (`100% DRY`).
    @discardableResult
    func upsertRuntimeItem(_ candidate: Item) -> Item {
        var current = streamItems
        let updated = current.upsertRuntimeItem(candidate)
        customItemsStorage = current
        return updated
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

    /// Заменяет множество свёрнутых ключей сохранённым набором из слепка сессии (`AC-4`).
    public mutating func replaceCollapsedKeys(_ keys: Set<Key>) {
        collapsedKeys = keys
    }
}

/// Протокол вкладки инспектора с раскрывающимися группами (`Changes` — папки по `String`, `Artifacts` — категории по `AgentArtifactKind`).
@MainActor
public protocol InspectorCollapsibleGroupTabViewModelDelegating: InspectorStreamTabViewModelDelegating {
    associatedtype GroupKey: Hashable & Sendable
    var groupExpansionState: InspectorGroupExpansionState<GroupKey> { get set }
    var onGroupExpansionChanged: (() -> Void)? { get set }
    func normalizeGroupKey(_ rawKey: GroupKey) -> GroupKey
}

public extension InspectorCollapsibleGroupTabViewModelDelegating {
    var onGroupExpansionChanged: (() -> Void)? {
        get { nil }
        set {}
    }

    func normalizeGroupKey(_ rawKey: GroupKey) -> GroupKey { rawKey }

    func isGroupExpanded(_ key: GroupKey) -> Bool {
        groupExpansionState.isExpanded(normalizeGroupKey(key))
    }

    func toggleGroup(_ key: GroupKey) {
        groupExpansionState.toggle(normalizeGroupKey(key))
        onGroupExpansionChanged?()
    }

    func expandAllGroups() {
        groupExpansionState.expandAll()
        onGroupExpansionChanged?()
    }

    func replaceCollapsedGroupKeys(_ keys: Set<GroupKey>) {
        let normalized = Set(keys.map { normalizeGroupKey($0) })
        groupExpansionState.replaceCollapsedKeys(normalized)
        onGroupExpansionChanged?()
    }

    func resetCollapsibleStreamToDefaults() {
        customItemsStorage = nil
        groupExpansionState.expandAll()
        tabViewModel.resetScrollFadeState()
        onGroupExpansionChanged?()
    }
}

// MARK: - 3. Обобщённая ViewModel вкладки инспектора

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
    /// Дополнительный наблюдатель смены критерия сортировки для синхронизации со слепком сессии (`AC-4`).
    public var onSortStateDidChange: (() -> Void)?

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
        let previous = sortState.selectedOption
        sortState.select(option)
        if sortState.selectedOption != previous {
            onSortStateDidChange?()
        }
    }

    /// Выбирает конкретный доменный критерий сортировки/фильтрации.
    public func selectCriterion(_ criterion: Criterion) {
        let previous = sortState.selectedOption
        sortState.selectCriterion(criterion)
        if sortState.selectedOption != previous {
            onSortStateDidChange?()
        }
    }

    /// Сбрасывает сортировку к первой кнопке «Все» (`.reset`).
    public func resetSort() {
        let previous = sortState.selectedOption
        sortState.reset()
        if sortState.selectedOption != previous {
            onSortStateDidChange?()
        }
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

// MARK: - 4. Переиспользуемые UI-каркасы и примитивы вкладки инспектора

/// Унифицированный каркас любой вкладки внутри панели `Inspector`.
/// Принимает обобщённую `InspectorTabFeatureViewModel<Criterion>` и рендерит:
/// 1) Центрированную капсульную панель сортировки/фильтрации с первой кнопкой «Все» (Сброс),
/// 2) Кастомный список элементов (`InspectorItemStreamListView`) либо произвольный контент вкладки.
public struct InspectorTabScaffoldView<Criterion: InspectorSortCriterion, Content: View>: View {
    public let viewModel: InspectorTabFeatureViewModel<Criterion>
    @ViewBuilder public let content: () -> Content

    @Environment(\.theme) private var theme

    public init(
        viewModel: InspectorTabFeatureViewModel<Criterion>,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.viewModel = viewModel
        self.content = content
    }

    public var body: some View {
        let dimensions = theme.dimensions

        VStack(alignment: .leading, spacing: .zero) {
            HStack(spacing: .zero) {
                Spacer(minLength: .zero)

                AppSegmentedTabPicker(
                    items: viewModel.options,
                    selectedItem: viewModel.selectedOption,
                    config: viewModel.pickerConfig,
                    accessibilityID: viewModel.sortBarAccessibilityID,
                    onSelect: { option in
                        viewModel.selectSortOption(option)
                    }
                )

                Spacer(minLength: .zero)
            }
            .padding(.horizontal, dimensions.inspectorSortHeaderHorizontalPadding)
            .padding(.vertical, dimensions.inspectorSortHeaderVerticalPadding)

            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

public extension InspectorTabScaffoldView {
    /// Конструктор каркаса вкладки инспектора с вертикальным скроллируемым потоком карточек (`Logs`, `Changes`, `Artifacts`).
    /// Автоматически связывает `scrollFadeState` из `InspectorTabFeatureViewModel` со скроллом списка (`100% DRY`).
    init<Item: Identifiable & Equatable, RowContent: View>(
        viewModel: InspectorTabFeatureViewModel<Criterion>,
        items: [Item],
        scrollViewAccessibilityID: String,
        @ViewBuilder rowContent: @escaping (Item) -> RowContent
    ) where Content == InspectorItemStreamListView<Item, RowContent> {
        self.init(viewModel: viewModel) {
            InspectorItemStreamListView(
                items: items,
                scrollFadeState: viewModel.scrollFadeState,
                scrollViewAccessibilityID: scrollViewAccessibilityID,
                onScrollFadeChanged: { newState in
                    viewModel.updateScrollFadeState(newState)
                },
                rowContent: rowContent
            )
        }
    }
}

/// Переиспользуемый вертикальный скролл-список карточек инспектора (`Logs`, `Changes`, `Artifacts`)
/// с плавной анимацией фильтрации и адаптивной градиентной маской затухания краёв (`100% DRY`).
/// Использует обычный `VStack` вместо `LazyVStack`, чтобы гарантировать 100% видимость всех элементов в дереве Accessibility (XCUITest).
public struct InspectorItemStreamListView<Item: Identifiable & Equatable, RowContent: View>: View {
    public let items: [Item]
    public let scrollFadeState: ScrollEdgeFadeState
    public let scrollViewAccessibilityID: String
    public let itemSpacing: CGFloat?
    public let topPadding: CGFloat?
    public let onScrollFadeChanged: (ScrollEdgeFadeState) -> Void
    @ViewBuilder public let rowContent: (Item) -> RowContent

    @Environment(\.theme) private var theme

    public init(
        items: [Item],
        scrollFadeState: ScrollEdgeFadeState,
        scrollViewAccessibilityID: String,
        itemSpacing: CGFloat? = nil,
        topPadding: CGFloat? = nil,
        onScrollFadeChanged: @escaping (ScrollEdgeFadeState) -> Void,
        @ViewBuilder rowContent: @escaping (Item) -> RowContent
    ) {
        self.items = items
        self.scrollFadeState = scrollFadeState
        self.scrollViewAccessibilityID = scrollViewAccessibilityID
        self.itemSpacing = itemSpacing
        self.topPadding = topPadding
        self.onScrollFadeChanged = onScrollFadeChanged
        self.rowContent = rowContent
    }

    private var rowTransition: AnyTransition {
        .asymmetric(
            insertion: .opacity.combined(
                with: .scale(scale: AppAnimations.logRowTransitionScale, anchor: .top)
            ),
            removal: .opacity.combined(
                with: .scale(scale: AppAnimations.logRowTransitionScale, anchor: .top)
            )
        )
    }

    public var body: some View {
        let dimensions = theme.dimensions

        ScrollView(.vertical) {
            VStack(
                alignment: .leading,
                spacing: itemSpacing ?? dimensions.inspectorListVerticalSpacing
            ) {
                ForEach(items) { item in
                    rowContent(item)
                        .transition(rowTransition)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, dimensions.inspectorListHorizontalPadding)
            .padding(.top, topPadding ?? dimensions.inspectorListVerticalPadding)
            .padding(.bottom, dimensions.inspectorListVerticalPadding)
        }
        .scrollIndicators(.automatic)
        .accessibilityIdentifier(scrollViewAccessibilityID)
        .animation(AppAnimations.logListTransition, value: items.map(\.id))
        .appScrollEdgeFadeTracking(
            state: scrollFadeState,
            fadeHeight: dimensions.inspectorListScrollFadeHeight,
            threshold: dimensions.layoutSubpixelThreshold,
            onStateChange: onScrollFadeChanged
        )
    }
}

/// Единый переиспользуемый компонент раскрывающейся группы инспектора без рамок (`Changes` — папки, `Artifacts` — категории артефактов) (`100% DRY`).
/// Рендерит кликабельную шапку (иконка слева, заголовок с `AppTruncatedTextView`, шеврон справа, подсветка при ховере)
/// и вложенный список дочерних строк с отступом иерархии (`settingsSidebarGroupItemsLeadingIndent = 8pt`).
public struct InspectorCollapsibleGroupView<Content: View>: View {
    public let systemImage: String
    public let title: String
    public let titleTruncationMode: Text.TruncationMode
    public let isExpanded: Bool
    public let headerAccessibilityID: String
    public let onToggleExpand: () -> Void
    @ViewBuilder public let content: () -> Content

    @Environment(\.theme) private var theme
    @State private var isHeaderHovered = false

    public init(
        systemImage: String,
        title: String,
        titleTruncationMode: Text.TruncationMode = .tail,
        isExpanded: Bool,
        headerAccessibilityID: String,
        onToggleExpand: @escaping () -> Void,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.systemImage = systemImage
        self.title = title
        self.titleTruncationMode = titleTruncationMode
        self.isExpanded = isExpanded
        self.headerAccessibilityID = headerAccessibilityID
        self.onToggleExpand = onToggleExpand
        self.content = content
    }

    public var body: some View {
        let dimensions = theme.dimensions
        let rowShape = RoundedRectangle(
            cornerRadius: dimensions.buttonCornerRadius,
            style: .continuous
        )

        VStack(alignment: .leading, spacing: dimensions.sectionHeaderVerticalPadding) {
            Button(action: {
                withAnimation(AppAnimations.sidebarTransition) {
                    onToggleExpand()
                }
            }) {
                HStack(alignment: .center, spacing: dimensions.inspectorLogRowItemSpacing) {
                    Image(systemName: systemImage)
                        .font(theme.typography.sectionHeader)
                        .foregroundStyle(isHeaderHovered ? theme.textPrimary : theme.textSecondary)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: dimensions.inspectorChangesFileIconWidth, alignment: .center)
                        .accessibilityHidden(true)

                    AppTruncatedTextView(
                        title,
                        font: theme.typography.sectionHeader,
                        foregroundStyle: isHeaderHovered ? theme.textPrimary : theme.textSecondary,
                        truncationMode: titleTruncationMode
                    )

                    Image(systemName: AppSymbols.chevronRight)
                        .font(theme.typography.chevron)
                        .foregroundStyle(isHeaderHovered ? theme.textSecondary : theme.textMuted)
                        .rotationEffect(
                            .degrees(
                                isExpanded
                                    ? AppAnimations.chevronExpandedDegrees
                                    : AppAnimations.chevronCollapsedDegrees
                            )
                        )
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, dimensions.sidebarRowInnerHorizontalPadding)
                .padding(.vertical, dimensions.sidebarRowVerticalPadding)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    rowShape
                        .fill(isHeaderHovered ? theme.surfaceHover : Color.clear)
                )
                .contentShape(rowShape)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(headerAccessibilityID)
            .onHover { hovering in
                withAnimation(AppAnimations.microInteraction) {
                    isHeaderHovered = hovering
                }
            }

            if isExpanded {
                VStack(alignment: .leading, spacing: .zero) {
                    content()
                }
                .padding(.leading, dimensions.settingsSidebarGroupItemsLeadingIndent)
            }
        }
    }
}

public extension InspectorCollapsibleGroupView {
    /// Удобный конструктор раскрывающейся группы инспектора для коллекции элементов `items` (`Changes` / `Artifacts`) без ручного `ForEach` (`100% DRY`).
    init<Item: Identifiable, RowContent: View>(
        systemImage: String,
        title: String,
        titleTruncationMode: Text.TruncationMode = .tail,
        isExpanded: Bool,
        headerAccessibilityID: String,
        items: [Item],
        onToggleExpand: @escaping () -> Void,
        @ViewBuilder rowContent: @escaping (Item) -> RowContent
    ) where Content == ForEach<[Item], Item.ID, RowContent> {
        self.init(
            systemImage: systemImage,
            title: title,
            titleTruncationMode: titleTruncationMode,
            isExpanded: isExpanded,
            headerAccessibilityID: headerAccessibilityID,
            onToggleExpand: onToggleExpand
        ) {
            ForEach(items) { item in
                rowContent(item)
            }
        }
    }
}

/// Единый `Equatable`-компонент рендеринга имени файла инспектора (`Changes` / `Artifacts`)
/// с переходом цвета `textSecondary -> textPrimary` при ховере, подсветкой расширения `.ext` цветом `statusWarning` и тултипом при усечении (`100% DRY`).
public struct InspectorFileNameTextView: View, Equatable {
    public let fileName: String
    public let fileExtensionWithDot: String?
    public let isHovered: Bool
    public let tooltipText: String
    public let accessibilityID: String

    @Environment(\.theme) private var theme

    public init(
        fileName: String,
        fileExtensionWithDot: String?,
        isHovered: Bool,
        tooltipText: String,
        accessibilityID: String
    ) {
        self.fileName = fileName
        self.fileExtensionWithDot = fileExtensionWithDot
        self.isHovered = isHovered
        self.tooltipText = tooltipText
        self.accessibilityID = accessibilityID
    }

    public static func == (lhs: InspectorFileNameTextView, rhs: InspectorFileNameTextView) -> Bool {
        lhs.fileName == rhs.fileName &&
        lhs.fileExtensionWithDot == rhs.fileExtensionWithDot &&
        lhs.isHovered == rhs.isHovered &&
        lhs.tooltipText == rhs.tooltipText &&
        lhs.accessibilityID == rhs.accessibilityID
    }

    private var activeExtensionOpacity: Double {
        isHovered
            ? AppAnimations.statusIconActiveOpacity
            : AppAnimations.statusIconInactiveOpacity
    }

    public var body: some View {
        AppTruncatedTextView(
            fileName,
            font: theme.typography.logMessage,
            foregroundStyle: isHovered ? theme.textPrimary : theme.textSecondary,
            truncationMode: .tail,
            highlightedSuffix: fileExtensionWithDot,
            highlightedSuffixColor: theme.statusWarning.opacity(activeExtensionOpacity),
            tooltipText: tooltipText,
            accessibilityID: accessibilityID
        )
    }
}

/// Модификатор интерактивной строки файла внутри раскрывающейся группы инспектора (`Changes` / `Artifacts`) (`100% DRY`).
private struct InspectorInteractiveFileRowModifier: ViewModifier {
    @Binding var isHovered: Bool
    let isSelected: Bool

    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        let dimensions = theme.dimensions
        let rowShape = RoundedRectangle(
            cornerRadius: dimensions.buttonCornerRadius,
            style: .continuous
        )
        let isHighlighted = isHovered || isSelected

        content
            .padding(.horizontal, dimensions.sidebarRowInnerHorizontalPadding)
            .padding(.vertical, dimensions.inspectorChangesFileRowVerticalPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                rowShape
                    .fill(isHighlighted ? theme.surfaceHover : Color.clear)
            )
            .contentShape(rowShape)
            .onHover { hovering in
                withAnimation(AppAnimations.microInteraction) {
                    isHovered = hovering
                }
            }
    }
}

public extension View {
    /// Применяет единые внутренние отступы, плашку `surfaceHover` (при наведении или выборе строки) и отслеживание курсора для строки файла в инспекторе (`100% DRY`).
    func inspectorInteractiveFileRowChrome(
        isHovered: Binding<Bool>,
        isSelected: Bool = false
    ) -> some View {
        modifier(
            InspectorInteractiveFileRowModifier(
                isHovered: isHovered,
                isSelected: isSelected
            )
        )
    }

    /// Добавляет единое контекстное меню строки файла инспектора (`Reveal in Finder` и `Copy Path` — `AC-2` / `100% DRY`).
    @ViewBuilder
    func inspectorFileRowContextMenu(
        filePath: String?,
        onRevealInFinder: ((String) -> Void)? = nil,
        onCopyPath: ((String) -> Void)? = nil
    ) -> some View {
        if let filePath, !filePath.isEmpty, (onRevealInFinder != nil || onCopyPath != nil) {
            self.contextMenu {
                if let onRevealInFinder {
                    Button {
                        onRevealInFinder(filePath)
                    } label: {
                        Label(
                            AppStrings.sidebarProjectRevealInFinder,
                            systemImage: AppSymbols.revealInFinder
                        )
                    }
                }
                if let onCopyPath {
                    Button {
                        onCopyPath(filePath)
                    } label: {
                        Label(
                            AppStrings.sidebarProjectCopyPath,
                            systemImage: AppSymbols.copy
                        )
                    }
                }
            }
        } else {
            self
        }
    }
}
