//
//  AppSegmentedTabPicker.swift
//  MCP Coop: Agentic Factory
//  Core/Components
//  Универсальный тематический сегментированный переключатель вкладок, единая модель состояния и компонент заглушки (SOLID / Open-Closed / DRY)
//

import SwiftUI

/// Контракт элемента вкладки для универсального сегментированного переключателя `AppSegmentedTabPicker`.
/// Позволяет конфигурировать любые наборы вкладок из ViewModel без изменения UI-компонента (Open-Closed).
public protocol AppSegmentedTabItem: Identifiable, Equatable {
    var title: String { get }
    var systemImage: String? { get }
    var accessibilityID: String { get }
}

public extension AppSegmentedTabItem {
    var systemImage: String? { nil }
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

/// Переиспользуемый сегментированный переключатель текстовых вкладок в форме капсулы с плавно ездящим ползунком.
/// Принимает конфигурируемый массив `items`, текущую выбранную вкладку `selectedItem` и колбэк `onSelect`.
public struct AppSegmentedTabPicker<Item: AppSegmentedTabItem>: View {
    public let items: [Item]
    public let selectedItem: Item
    public let accessibilityID: String
    public let onSelect: (Item) -> Void

    @Environment(\.theme) private var theme
    @Namespace private var selectionNamespace

    public init(
        items: [Item],
        selectedItem: Item,
        accessibilityID: String,
        onSelect: @escaping (Item) -> Void
    ) {
        self.items = items
        self.selectedItem = selectedItem
        self.accessibilityID = accessibilityID
        self.onSelect = onSelect
    }

    public var body: some View {
        HStack(spacing: theme.dimensions.iconGroupSpacing) {
            ForEach(items) { item in
                AppSegmentedTabButton(
                    title: item.title,
                    systemImage: item.systemImage,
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
                Image(systemName: systemImage)
                    .font(theme.typography.windowTitle)
                    .foregroundStyle(theme.textSecondary)
            }

            Text(tab.title)
                .font(theme.typography.windowTitle)
                .foregroundStyle(theme.textSecondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }
}

/// Изолированный дочерний узел кнопки вкладки: при ховере на неактивной вкладке плавно подсвечивает только иконку и текст,
/// не создавая дублирующую капсулу фона.
private struct AppSegmentedTabButton: View {
    let title: String
    let systemImage: String?
    let isSelected: Bool
    let accessibilityID: String
    let action: () -> Void

    @Environment(\.theme) private var theme
    @State private var isHovered = false

    private var foregroundColor: Color {
        if isSelected {
            return theme.textPrimary
        }
        return isHovered ? theme.textPrimary : theme.textSecondary
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: theme.dimensions.sidebarRowIconTextSpacing) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(theme.typography.sectionHeader)
                        .foregroundStyle(foregroundColor)
                }

                Text(title)
                    .font(theme.typography.sectionHeader)
                    .foregroundStyle(foregroundColor)
                    .lineLimit(1)
            }
            .padding(.horizontal, theme.dimensions.sidebarHorizontalPadding)
            .padding(.vertical, theme.dimensions.sidebarRowVerticalPadding)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(accessibilityID)
        .onHover { hovering in
            withAnimation(AppAnimations.microInteraction) {
                isHovered = hovering
            }
        }
    }
}
