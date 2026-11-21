// ABOUTME: DesignSystem/Patterns/TabbedCardContainer+AccessoryBars.swift
// ROLE: Удобные инициализаторы и конфигурация видимости верхнего/нижнего слотов контролов TabbedCardContainer.
// BOUNDARIES: Расширение презентационного паттерна DesignSystem без бизнес-логики и зависимостей от Feature-модулей.
// CONTEXT: Сохраняет компактность TabbedCardContainer.swift (< 500 строк) и исключает дублирование инициализаторов.

package import SwiftUI

/// Правило отображения верхней и нижней панелей контролов в зависимости от активной вкладки.
package nonisolated struct TabbedCardBarVisibility<ID: Hashable & Sendable>: Sendable {
    package let showsTop: @Sendable (ID, Bool) -> Bool
    package let showsBottom: @Sendable (ID, Bool) -> Bool

    package init(
        showsTop: @escaping @Sendable (ID, Bool) -> Bool,
        showsBottom: @escaping @Sendable (ID, Bool) -> Bool
    ) {
        self.showsTop = showsTop
        self.showsBottom = showsBottom
    }

    /// Показывать панель автоматически, если её тип отличен от `EmptyView`.
    package static var automatic: Self {
        Self(
            showsTop: { _, isNonEmpty in isNonEmpty },
            showsBottom: { _, isNonEmpty in isNonEmpty }
        )
    }

    /// Показывать нижнюю панель только для вкладок, удовлетворяющих предикату.
    // periphery:ignore
    package static func bottomOnly(_ predicate: @escaping @Sendable (ID) -> Bool) -> Self {
        Self(
            showsTop: { _, _ in false },
            showsBottom: { tab, isNonEmpty in isNonEmpty && predicate(tab) }
        )
    }
}

package extension TabbedCardContainer where TopBar == EmptyView, BottomBar == EmptyView, LeadingGutter == EmptyView {
    /// Автономный инициализатор без дополнительных панелей контролов.
    init(
        items: [TabbedCardItem<ID>],
        initialSelection: ID,
        tabPlacement: TabbedCardTabPlacement = .topLeading,
        surfaceConfig: TabbedCardSurfaceConfig = .sepia,
        innerHorizontalPadding: CGFloat = TabbedCardMetrics.innerContentPadding,
        innerVerticalPadding: CGFloat = TabbedCardMetrics.innerContentPadding,
        @ViewBuilder content: @escaping (ID) -> Content
    ) {
        self.init(
            items: items,
            initialSelection: initialSelection,
            tabPlacement: tabPlacement,
            surfaceConfig: surfaceConfig,
            barVisibility: .automatic,
            innerHorizontalPadding: innerHorizontalPadding,
            innerVerticalPadding: innerVerticalPadding,
            topBar: { _ in EmptyView() },
            bottomBar: { _ in EmptyView() },
            content: content
        )
    }

    /// Управляемый инициализатор с `Binding<ID>` без дополнительных панелей контролов.
    // periphery:ignore
    init(
        items: [TabbedCardItem<ID>],
        selection: Binding<ID>,
        tabPlacement: TabbedCardTabPlacement = .topLeading,
        surfaceConfig: TabbedCardSurfaceConfig = .sepia,
        innerHorizontalPadding: CGFloat = TabbedCardMetrics.innerContentPadding,
        innerVerticalPadding: CGFloat = TabbedCardMetrics.innerContentPadding,
        @ViewBuilder content: @escaping (ID) -> Content
    ) {
        self.init(
            items: items,
            selection: selection,
            tabPlacement: tabPlacement,
            surfaceConfig: surfaceConfig,
            barVisibility: .automatic,
            innerHorizontalPadding: innerHorizontalPadding,
            innerVerticalPadding: innerVerticalPadding,
            topBar: { _ in EmptyView() },
            bottomBar: { _ in EmptyView() },
            content: content
        )
    }
}

package extension TabbedCardContainer where TopBar == EmptyView, LeadingGutter == EmptyView {
    /// Автономный инициализатор с нижней панелью контролов между внутренней рамкой и внешним бордером.
    // periphery:ignore
    init(
        items: [TabbedCardItem<ID>],
        initialSelection: ID,
        tabPlacement: TabbedCardTabPlacement = .topLeading,
        surfaceConfig: TabbedCardSurfaceConfig = .sepia,
        barVisibility: TabbedCardBarVisibility<ID> = .automatic,
        @ViewBuilder bottomBar: @escaping (ID) -> BottomBar,
        @ViewBuilder content: @escaping (ID) -> Content
    ) {
        self.init(
            items: items,
            initialSelection: initialSelection,
            tabPlacement: tabPlacement,
            surfaceConfig: surfaceConfig,
            barVisibility: barVisibility,
            topBar: { _ in EmptyView() },
            bottomBar: bottomBar,
            content: content
        )
    }

    /// Управляемый инициализатор с `Binding<ID>` и нижней панелью контролов.
    init(
        items: [TabbedCardItem<ID>],
        selection: Binding<ID>,
        tabPlacement: TabbedCardTabPlacement = .topLeading,
        surfaceConfig: TabbedCardSurfaceConfig = .sepia,
        barVisibility: TabbedCardBarVisibility<ID> = .automatic,
        @ViewBuilder bottomBar: @escaping (ID) -> BottomBar,
        @ViewBuilder content: @escaping (ID) -> Content
    ) {
        self.init(
            items: items,
            selection: selection,
            tabPlacement: tabPlacement,
            surfaceConfig: surfaceConfig,
            barVisibility: barVisibility,
            topBar: { _ in EmptyView() },
            bottomBar: bottomBar,
            content: content
        )
    }
}
