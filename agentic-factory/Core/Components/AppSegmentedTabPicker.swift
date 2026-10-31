//
//  AppSegmentedTabPicker.swift
//  MCP Coop: Agentic Factory
//  Core/Components
//  Универсальный тематический сегментированный переключатель вкладок и капсульной сортировки, единая модель состояния, компонент иконки и заглушки (SOLID / Open-Closed / DRY)
//

import SwiftUI

/// Единый переиспользуемый компонент рендеринга SF Symbol с поддержкой одноцветного и палитрового (`.palette`) режимов (100% DRY).
/// Исключает дублирование логики `symbolRenderingMode(.palette)` между `AppSegmentedTabButton`, `AppTabPlaceholderView` и `AgentChangeKind.styledStatusIcon`.
public struct AppPaletteSymbolView: View {
    public let systemImage: String
    public let font: Font
    public let primaryCutoutColor: Color?
    public let symbolColor: Color

    public init(
        systemImage: String,
        font: Font,
        primaryCutoutColor: Color? = nil,
        symbolColor: Color
    ) {
        self.systemImage = systemImage
        self.font = font
        self.primaryCutoutColor = primaryCutoutColor
        self.symbolColor = symbolColor
    }

    public var body: some View {
        if let primaryCutoutColor {
            Image(systemName: systemImage)
                .symbolRenderingMode(.palette)
                .font(font)
                .foregroundStyle(primaryCutoutColor, symbolColor)
        } else {
            Image(systemName: systemImage)
                .font(font)
                .foregroundStyle(symbolColor)
        }
    }
}

/// Контракт элемента вкладки или кнопки сортировки для универсального переключателя `AppSegmentedTabPicker`.
/// Позволяет конфигурировать любые наборы вкладок и фильтров из ViewModel без изменения UI-компонента (Open-Closed).
public protocol AppSegmentedTabItem: Identifiable, Equatable {
    var title: String { get }
    var systemImage: String? { get }
    var tooltip: String { get }
    var accessibilityID: String { get }
    func symbolColor(in theme: any ThemePalette) -> Color?
    /// Возвращает первичный цвет выреза палитры (`symbolRenderingMode(.palette)`) для залитых символов (например, белая буква `A` / `D` внутри квадрата `a.square.fill` / `d.square.fill`).
    func symbolPrimaryCutoutColor(in theme: any ThemePalette) -> Color?
    /// Позволяет переопределить размер шрифта иконки только для конкретных элементов (например, `18pt` для буквенных бейджей `A` / `M` / `D`), не трогая остальные иконки.
    func customSymbolFont(in theme: any ThemePalette) -> Font?
}

public extension AppSegmentedTabItem {
    var systemImage: String? { nil }
    var tooltip: String { title }
    func symbolColor(in theme: any ThemePalette) -> Color? { nil }
    func symbolPrimaryCutoutColor(in theme: any ThemePalette) -> Color? { nil }
    func customSymbolFont(in theme: any ThemePalette) -> Font? { nil }
}

/// Режим отображения содержимого кнопок внутри `AppSegmentedTabPicker`.
public enum AppSegmentedLabelStyle: Sendable, Equatable {
    /// Отображает иконку SF Symbol и текстовую подпись рядом.
    case iconAndTitle
    /// Отображает только иконку SF Symbol в ячейке фиксированного размера (компактный режим для панелей сортировки и фильтрации).
    case iconOnly
    /// Отображает только текстовую подпись без иконки.
    case titleOnly
}

/// Способ распределения ширины кнопок внутри капсулы `AppSegmentedTabPicker`.
public enum AppSegmentedDistribution: Sendable, Equatable {
    /// Капсула компактно облегает кнопки по центру, не растягиваясь во всю ширину родительского блока.
    case compact
    /// Капсула растягивается на всю доступную ширину, а кнопки делят пространство поровну.
    case equalWidth
}

/// Конфигурация визуального представления и поведения `AppSegmentedTabPicker` (Open-Closed / Zero Duplication).
public struct AppSegmentedPickerConfig: Sendable, Equatable {
    public let labelStyle: AppSegmentedLabelStyle
    public let distribution: AppSegmentedDistribution
    public let showsTooltips: Bool

    nonisolated public init(
        labelStyle: AppSegmentedLabelStyle = .iconAndTitle,
        distribution: AppSegmentedDistribution = .compact,
        showsTooltips: Bool = false
    ) {
        self.labelStyle = labelStyle
        self.distribution = distribution
        self.showsTooltips = showsTooltips
    }

    /// Стандартный режим переключателя вкладок шапки (`Workspace` / `Inspector`).
    nonisolated public static let standard = AppSegmentedPickerConfig(
        labelStyle: .iconAndTitle,
        distribution: .compact,
        showsTooltips: false
    )

    /// Центрированная капсульная панель сортировки с одинаковыми по размеру иконочными вкладками и нативными тултипами macOS.
    nonisolated public static let sortBarIconOnly = AppSegmentedPickerConfig(
        labelStyle: .iconOnly,
        distribution: .compact,
        showsTooltips: true
    )

    /// Центрированная капсульная панель сортировки с иконками, текстовыми подписями и тултипами.
    nonisolated public static let sortBarIconAndTitle = AppSegmentedPickerConfig(
        labelStyle: .iconAndTitle,
        distribution: .compact,
        showsTooltips: true
    )
}

/// Контракт доменного или презентационного критерия сортировки/фильтрации.
/// Любой `enum`, подписанный на этот протокол, автоматически получает первую кнопку «Все / Сброс» через `AppSortOption`.
public protocol AppSortCriterion: Identifiable, CaseIterable, Equatable {
    var title: String { get }
    var systemImage: String { get }
    var shortcutHint: String? { get }
    var accessibilityID: String { get }
    func symbolColor(in theme: any ThemePalette) -> Color?
    func symbolPrimaryCutoutColor(in theme: any ThemePalette) -> Color?
    func customSymbolFont(in theme: any ThemePalette) -> Font?
}

public extension AppSortCriterion {
    var shortcutHint: String? { nil }
    func symbolColor(in theme: any ThemePalette) -> Color? { nil }
    func symbolPrimaryCutoutColor(in theme: any ThemePalette) -> Color? { nil }
    func customSymbolFont(in theme: any ThemePalette) -> Font? { nil }
}

/// Универсальный элемент капсульной панели сортировки, гарантирующий на уровне типов,
/// что первым элементом слева всегда идёт действие сброса (`.reset`), а за ним — критерии `.criterion(Criterion)`.
public enum AppSortOption<Criterion: AppSortCriterion>: AppSegmentedTabItem {
    /// Первая кнопка слева: сбросить фильтрацию/сортировку и показать все элементы.
    case reset(accessibilityID: String, symbol: String)
    /// Конкретный критерий сортировки или фильтрации вкладки.
    case criterion(Criterion)

    public var id: String {
        switch self {
        case let .reset(accessibilityID, _):
            return accessibilityID
        case let .criterion(criterion):
            return String(describing: criterion.id)
        }
    }

    public var title: String {
        switch self {
        case .reset:
            return AppStrings.inspectorSortAllTitle
        case let .criterion(criterion):
            return criterion.title
        }
    }

    public var systemImage: String? {
        switch self {
        case let .reset(_, symbol):
            return symbol
        case let .criterion(criterion):
            return criterion.systemImage
        }
    }

    public var tooltip: String {
        switch self {
        case .reset:
            return AppStrings.inspectorSortAllTooltip
        case let .criterion(criterion):
            if let shortcutHint = criterion.shortcutHint, !shortcutHint.isEmpty {
                return "\(criterion.title) (\(shortcutHint))"
            }
            return criterion.title
        }
    }

    public var accessibilityID: String {
        switch self {
        case let .reset(accessibilityID, _):
            return accessibilityID
        case let .criterion(criterion):
            return criterion.accessibilityID
        }
    }

    public func symbolColor(in theme: any ThemePalette) -> Color? {
        switch self {
        case .reset:
            return nil
        case let .criterion(criterion):
            return criterion.symbolColor(in: theme)
        }
    }

    public func symbolPrimaryCutoutColor(in theme: any ThemePalette) -> Color? {
        switch self {
        case .reset:
            return nil
        case let .criterion(criterion):
            return criterion.symbolPrimaryCutoutColor(in: theme)
        }
    }

    public func customSymbolFont(in theme: any ThemePalette) -> Font? {
        switch self {
        case .reset:
            return nil
        case let .criterion(criterion):
            return criterion.customSymbolFont(in: theme)
        }
    }
}

/// Обобщённая стейт-машина панели сортировки/фильтрации на базе `SegmentedTabState` (100% DRY).
/// Гарантирует присутствие кнопки `.reset` на первой позиции и инкапсулирует выбор/сброс критерия.
public struct AppSortState<Criterion: AppSortCriterion> {
    public let resetOption: AppSortOption<Criterion>
    private var tabState: SegmentedTabState<AppSortOption<Criterion>>

    /// Полный упорядоченный список опций: `[.reset] + criteria.map(.criterion)`.
    public var options: [AppSortOption<Criterion>] {
        tabState.availableTabs
    }

    /// Текущая выбранная опция в капсуле сортировки.
    public var selectedOption: AppSortOption<Criterion> {
        tabState.selectedTab
    }

    /// Активный критерий сортировки или `nil`, если выбрана первая кнопка сброса («Все»).
    public var activeCriterion: Criterion? {
        if case let .criterion(criterion) = tabState.selectedTab {
            return criterion
        }
        return nil
    }

    /// Возвращает `true`, если активен режим «Все / Сбросить сортировку».
    public var isResetSelected: Bool {
        activeCriterion == nil
    }

    public init(
        criteria: [Criterion] = Array(Criterion.allCases),
        resetAccessibilityID: String,
        resetSymbol: String = AppSymbols.sortResetAll,
        initialCriterion: Criterion? = nil,
        onOptionSelected: ((AppSortOption<Criterion>) -> Void)? = nil
    ) {
        let reset = AppSortOption<Criterion>.reset(
            accessibilityID: resetAccessibilityID,
            symbol: resetSymbol
        )
        let allOptions = Self.makeOptions(reset: reset, criteria: criteria)
        let fallbackOptions = Self.makeOptions(reset: reset, criteria: Array(Criterion.allCases))
        let initialOption = initialCriterion.map(AppSortOption.criterion) ?? reset

        self.resetOption = reset
        self.tabState = SegmentedTabState(
            availableTabs: allOptions,
            initialTab: initialOption,
            fallbackTabs: fallbackOptions,
            onTabSelected: onOptionSelected
        )
    }

    /// Выбирает указанную опцию сортировки (или `.reset`).
    public mutating func select(_ option: AppSortOption<Criterion>) {
        tabState.select(option)
    }

    /// Выбирает конкретный доменный критерий сортировки.
    public mutating func selectCriterion(_ criterion: Criterion) {
        tabState.select(.criterion(criterion))
    }

    /// Сбрасывает сортировку к первому элементу `.reset` («Все»).
    public mutating func reset() {
        tabState.select(resetOption)
    }

    /// Динамически обновляет список доступных критериев, сохраняя кнопку `.reset` первой слева.
    public mutating func configureCriteria(_ criteria: [Criterion]) {
        tabState.configure(Self.makeOptions(reset: resetOption, criteria: criteria))
    }

    /// Единая фабрика списка опций с гарантированным первым элементом `.reset` (DRY).
    private static func makeOptions(
        reset: AppSortOption<Criterion>,
        criteria: [Criterion]
    ) -> [AppSortOption<Criterion>] {
        let resolvedCriteria = criteria.isEmpty ? Array(Criterion.allCases) : criteria
        return [reset] + resolvedCriteria.map(AppSortOption.criterion)
    }
}

/// Единое обобщённое состояние набора вкладок (DRY / Zero Boilerplate).
/// Инкапсулирует инварианты доступных вкладок, активного выбора, фолбэка при реконфигурации и уведомления подписчика.
public struct SegmentedTabState<Tab: AppSegmentedTabItem> {
    public private(set) var availableTabs: [Tab]
    public private(set) var selectedTab: Tab
    public var onTabSelected: ((Tab) -> Void)?

    public init(
        availableTabs: [Tab],
        initialTab: Tab,
        fallbackTabs: [Tab],
        onTabSelected: ((Tab) -> Void)? = nil
    ) {
        let resolvedTabs = availableTabs.isEmpty ? fallbackTabs : availableTabs
        self.availableTabs = resolvedTabs
        self.selectedTab = resolvedTabs.contains(initialTab) ? initialTab : resolvedTabs[0]
        self.onTabSelected = onTabSelected
    }

    /// Переключает выбранную вкладку, если она входит в `availableTabs` и отличается от текущей, и вызывает `onTabSelected`.
    public mutating func select(_ tab: Tab) {
        guard availableTabs.contains(tab), selectedTab != tab else {
            return
        }
        selectedTab = tab
        onTabSelected?(selectedTab)
    }

    /// Обновляет список доступных вкладок. Если активная вкладка удалена из набора,
    /// автоматически переключает на первую доступную и уведомляет через `onTabSelected`.
    public mutating func configure(_ tabs: [Tab]) {
        guard !tabs.isEmpty else {
            return
        }
        availableTabs = tabs
        guard !tabs.contains(selectedTab) else {
            return
        }
        selectedTab = tabs[0]
        onTabSelected?(selectedTab)
    }
}

public extension SegmentedTabState where Tab: CaseIterable {
    init(
        availableTabs: [Tab] = Array(Tab.allCases),
        initialTab: Tab,
        onTabSelected: ((Tab) -> Void)? = nil
    ) {
        self.init(
            availableTabs: availableTabs,
            initialTab: initialTab,
            fallbackTabs: Array(Tab.allCases),
            onTabSelected: onTabSelected
        )
    }
}

/// Переиспользуемый сегментированный переключатель вкладок и фильтров в форме капсулы с плавно ездящим ползунком.
/// Конфигурируется через `AppSegmentedPickerConfig` (`.standard`, `.sortBarIconOnly`, `.sortBarIconAndTitle`).
public struct AppSegmentedTabPicker<Item: AppSegmentedTabItem>: View {
    public let items: [Item]
    public let selectedItem: Item
    public let config: AppSegmentedPickerConfig
    public let accessibilityID: String
    public let onSelect: (Item) -> Void

    @Environment(\.theme) private var theme
    @Namespace private var selectionNamespace

    public init(
        items: [Item],
        selectedItem: Item,
        config: AppSegmentedPickerConfig = .standard,
        accessibilityID: String,
        onSelect: @escaping (Item) -> Void
    ) {
        self.items = items
        self.selectedItem = selectedItem
        self.config = config
        self.accessibilityID = accessibilityID
        self.onSelect = onSelect
    }

    public var body: some View {
        HStack(spacing: theme.dimensions.iconGroupSpacing) {
            ForEach(items) { item in
                AppSegmentedTabButton(
                    title: item.title,
                    systemImage: item.systemImage,
                    customSymbolColor: item.symbolColor(in: theme),
                    primaryCutoutColor: item.symbolPrimaryCutoutColor(in: theme),
                    customSymbolFont: item.customSymbolFont(in: theme),
                    tooltip: item.tooltip,
                    config: config,
                    isSelected: item == selectedItem,
                    accessibilityID: item.accessibilityID,
                    action: {
                        withAnimation(AppAnimations.sidebarTransition) {
                            onSelect(item)
                        }
                    }
                )
                .matchedGeometryEffect(
                    id: item.id,
                    in: selectionNamespace,
                    properties: .frame,
                    isSource: true
                )
            }
        }
        .frame(maxWidth: config.distribution == .equalWidth ? .infinity : nil)
        .background {
            // Единственная капсула-ползунок, плавно переезжающая между вкладками по координатам выбранного элемента
            activeThumbCapsule
                .matchedGeometryEffect(
                    id: selectedItem.id,
                    in: selectionNamespace,
                    properties: .frame,
                    isSource: false
                )
                .animation(AppAnimations.sidebarTransition, value: selectedItem.id)
        }
        .padding(theme.dimensions.segmentedPickerPadding)
        .background(
            Capsule()
                .fill(theme.colorScheme == .dark ? theme.surfaceWindow : theme.surfaceSidebar)
        )
        .overlay(
            Capsule()
                .strokeBorder(theme.borderSubtle, lineWidth: theme.dimensions.dividerThickness)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(accessibilityID)
    }

    /// Выпуклая капсула активной вкладки, адаптированная под тёмную (`Warm Graphite`) и светлую (`Light`) темы.
    private var activeThumbCapsule: some View {
        Capsule()
            .fill(theme.surfaceContent)
            .overlay(
                Capsule()
                    .fill(theme.colorScheme == .dark ? theme.surfaceHover : Color.clear)
            )
            .overlay(
                Capsule()
                    .strokeBorder(theme.borderSubtle, lineWidth: theme.dimensions.dividerThickness)
            )
    }
}

/// Унифицированное представление-заглушка активной вкладки (иконка + заголовок по центру секции) (DRY).
public struct AppTabPlaceholderView<Item: AppSegmentedTabItem>: View {
    public let tab: Item

    @Environment(\.theme) private var theme

    public init(tab: Item) {
        self.tab = tab
    }

    public var body: some View {
        HStack(spacing: theme.dimensions.sidebarRowIconTextSpacing) {
            if let systemImage = tab.systemImage {
                AppPaletteSymbolView(
                    systemImage: systemImage,
                    font: theme.typography.windowTitle,
                    primaryCutoutColor: tab.symbolPrimaryCutoutColor(in: theme),
                    symbolColor: tab.symbolColor(in: theme) ?? theme.textSecondary
                )
            }

            Text(tab.title)
                .font(theme.typography.windowTitle)
                .foregroundStyle(theme.textSecondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }
}

/// Изолированный дочерний узел кнопки вкладки или сортировки: при ховере на неактивной кнопке плавно подсвечивает только иконку и текст,
/// не создавая дублирующую капсулу фона. В режиме `.iconOnly` использует фиксированный размер слота, чтобы все вкладки были одинаковыми.
private struct AppSegmentedTabButton: View {
    let title: String
    let systemImage: String?
    let customSymbolColor: Color?
    let primaryCutoutColor: Color?
    let customSymbolFont: Font?
    let tooltip: String
    let config: AppSegmentedPickerConfig
    let isSelected: Bool
    let accessibilityID: String
    let action: () -> Void

    @Environment(\.theme) private var theme
    @State private var isHovered = false

    private var textForegroundColor: Color {
        if isSelected {
            return theme.textPrimary
        }
        return isHovered ? theme.textPrimary : theme.textSecondary
    }

    private var activeSymbolOpacity: Double {
        (isSelected || isHovered)
            ? AppAnimations.statusIconActiveOpacity
            : AppAnimations.statusIconInactiveOpacity
    }

    private var iconForegroundColor: Color {
        if let customSymbolColor {
            return customSymbolColor.opacity(activeSymbolOpacity)
        }
        return textForegroundColor
    }

    private var showsIcon: Bool {
        config.labelStyle != .titleOnly && systemImage != nil
    }

    private var showsTitle: Bool {
        config.labelStyle != .iconOnly || systemImage == nil
    }

    private var isUniformIconSlot: Bool {
        config.labelStyle == .iconOnly && systemImage != nil
    }

    var body: some View {
        Button(action: action) {
            buttonLabel
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityIdentifier(accessibilityID)
        .help(config.showsTooltips ? tooltip : "")
        .onHover { hovering in
            withAnimation(AppAnimations.microInteraction) {
                isHovered = hovering
            }
        }
    }

    private func renderedSymbol(_ systemImage: String) -> some View {
        AppPaletteSymbolView(
            systemImage: systemImage,
            font: customSymbolFont ?? theme.typography.sectionHeader,
            primaryCutoutColor: primaryCutoutColor,
            symbolColor: iconForegroundColor
        )
    }

    @ViewBuilder
    private var buttonLabel: some View {
        if isUniformIconSlot, let systemImage {
            renderedSymbol(systemImage)
                .frame(
                    width: theme.dimensions.segmentedSortIconSlotWidth,
                    height: theme.dimensions.segmentedSortIconSlotHeight
                )
        } else {
            HStack(spacing: theme.dimensions.sidebarRowIconTextSpacing) {
                if showsIcon, let systemImage {
                    renderedSymbol(systemImage)
                }

                if showsTitle {
                    Text(title)
                        .font(theme.typography.sectionHeader)
                        .foregroundStyle(textForegroundColor)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: config.distribution == .equalWidth ? .infinity : nil)
            .padding(.horizontal, theme.dimensions.sidebarHorizontalPadding)
            .padding(.vertical, theme.dimensions.sidebarRowVerticalPadding)
        }
    }
}
