//
//  InspectorTabScaffoldView.swift
//  MCP Coop: Agentic Factory
//  Features/Inspector/Components
//  Единый переиспользуемый каркас вкладки инспектора: центрированная капсульная сортировка сверху и универсальный скролл-список/контент снизу без дублирования кода между Logs, Changes и Artifacts (DRY / SOLID)
//

import SwiftUI

/// Унифицированный каркас вкладки инспектора (`Logs`, `Changes`, `Artifacts`).
/// Централизует верхнюю капсульную панель сортировки (`AppSegmentedTabPicker`) по центру блока
/// и нижнюю контентную область конкретной фичи без навешивания чужих Accessibility-обёрток поверх дочерних списков.
public struct InspectorTabScaffoldView<Criterion: InspectorSortCriterion, Content: View>: View {
    @Bindable var viewModel: InspectorTabFeatureViewModel<Criterion>
    @ViewBuilder let content: () -> Content

    @Environment(\.theme) private var theme

    public init(
        viewModel: InspectorTabFeatureViewModel<Criterion>,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.viewModel = viewModel
        self.content = content
    }

    public var body: some View {
        VStack(alignment: .center, spacing: 0) {
            // Центрированная капсула сортировки и фильтрации (1-й элемент всегда «Все / Сброс», все вкладки одинакового размера)
            AppSegmentedTabPicker(
                items: viewModel.sortState.options,
                selectedItem: viewModel.sortState.selectedOption,
                config: viewModel.pickerConfig,
                accessibilityID: viewModel.sortBarAccessibilityID,
                onSelect: { option in
                    withAnimation(AppAnimations.logListTransition) {
                        viewModel.selectSortOption(option)
                    }
                }
            )
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.horizontal, theme.dimensions.inspectorSortHeaderHorizontalPadding)
            .padding(.top, theme.dimensions.inspectorSortHeaderVerticalPadding)

            // Контентная область конкретной фичи вкладки инспектора (сама фича отвечает за свои accessibilityIdentifier)
            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

// MARK: - Универсальный вертикальный скролл-список карточек для всех фич инспектора (Logs / Changes / Artifacts)

/// Переиспользуемый вертикальный скролл-контейнер карточек вкладки инспектора (`DRY` для `Logs`, `Changes` и `Artifacts`):
/// - неленивый `VStack` сохраняет идентичность выживших карточек при переключении фильтрации без полного ререндера списка;
/// - плавная пружинная анимация вставки/удаления карточек (`.asymmetric` `opacity + scale`);
/// - автоматическое вычисление `ScrollEdgeFadeState` и наложение альфа-маски `.appScrollEdgeFade(...)` сверху и снизу.
public struct InspectorItemStreamListView<
    Criterion: InspectorSortCriterion,
    Item: InspectorCriterionAssociable,
    RowContent: View
>: View where Item.Criterion == Criterion {
    @Bindable var viewModel: InspectorTabFeatureViewModel<Criterion>
    public let items: [Item]
    public let scrollViewAccessibilityID: String
    @ViewBuilder let rowContent: (Item) -> RowContent

    @Environment(\.theme) private var theme

    public init(
        viewModel: InspectorTabFeatureViewModel<Criterion>,
        items: [Item],
        scrollViewAccessibilityID: String,
        @ViewBuilder rowContent: @escaping (Item) -> RowContent
    ) {
        self.viewModel = viewModel
        self.items = items
        self.scrollViewAccessibilityID = scrollViewAccessibilityID
        self.rowContent = rowContent
    }

    public var body: some View {
        let dimensions = theme.dimensions

        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: dimensions.inspectorListVerticalSpacing) {
                ForEach(items) { item in
                    rowContent(item)
                        .transition(
                            .asymmetric(
                                insertion: .opacity.combined(
                                    with: .scale(scale: AppAnimations.logRowTransitionScale, anchor: .top)
                                ),
                                removal: .opacity.combined(
                                    with: .scale(scale: AppAnimations.logRowTransitionScale, anchor: .top)
                                )
                            )
                        )
                }
            }
            .padding(.horizontal, dimensions.inspectorListHorizontalPadding)
            .padding(.vertical, dimensions.inspectorListVerticalPadding)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .animation(AppAnimations.logListTransition, value: items)
        .scrollIndicators(.automatic)
        .accessibilityIdentifier(scrollViewAccessibilityID)
        .onScrollGeometryChange(
            for: ScrollEdgeFadeState.self,
            of: { geometry in
                ScrollEdgeFadeState.calculate(
                    contentOffsetY: max(0, geometry.contentOffset.y + geometry.contentInsets.top),
                    contentHeight: geometry.contentSize.height,
                    viewportHeight: geometry.containerSize.height,
                    threshold: dimensions.layoutSubpixelThreshold
                )
            },
            action: { _, newState in
                viewModel.updateScrollFadeState(newState)
            }
        )
        .appScrollEdgeFade(
            state: viewModel.scrollFadeState,
            fadeHeight: dimensions.inspectorListScrollFadeHeight
        )
    }
}

public extension InspectorTabScaffoldView {
    /// Универсальный инициализатор каркаса вкладки инспектора со встроенным вертикальным скролл-списком карточек (`Logs`, `Changes`, `Artifacts`).
    init<Item: InspectorCriterionAssociable, RowContent: View>(
        viewModel: InspectorTabFeatureViewModel<Criterion>,
        items: [Item],
        scrollViewAccessibilityID: String,
        @ViewBuilder rowContent: @escaping (Item) -> RowContent
    ) where Item.Criterion == Criterion, Content == InspectorItemStreamListView<Criterion, Item, RowContent> {
        self.init(viewModel: viewModel) {
            InspectorItemStreamListView(
                viewModel: viewModel,
                items: items,
                scrollViewAccessibilityID: scrollViewAccessibilityID,
                rowContent: rowContent
            )
        }
    }
}

public extension InspectorTabScaffoldView where Content == AnyView {
    /// Упрощённый инициализатор с дефолтным отображением выбранной категории через `AppTabPlaceholderView` (пока вкладка в режиме заглушки).
    init(viewModel: InspectorTabFeatureViewModel<Criterion>) {
        self.init(viewModel: viewModel) {
            AnyView(
                AppTabPlaceholderView(tab: viewModel.selectedOption)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(viewModel.selectedOption.title)
                    .accessibilityIdentifier(viewModel.contentAccessibilityID)
            )
        }
    }
}
