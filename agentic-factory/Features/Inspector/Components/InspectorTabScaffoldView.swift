//
//  InspectorTabScaffoldView.swift
//  MCP Coop: Agentic Factory
//  Features/Inspector/Components
//  Единый переиспользуемый каркас вкладки инспектора: центрированная капсульная сортировка сверху и контентная область снизу без разделительной линии (DRY / SOLID)
//

import SwiftUI

/// Унифицированный каркас вкладки инспектора (`Logs`, `Changes`, `Artifacts`).
/// Централизует верхнюю капсульную панель сортировки (`AppSegmentedTabPicker`) по центру блока
/// и нижнюю контентную область конкретной фичи без лишней разделительной линии.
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
                    viewModel.selectSortOption(option)
                }
            )
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.horizontal, theme.dimensions.inspectorSortHeaderHorizontalPadding)
            .padding(.top, theme.dimensions.inspectorSortHeaderVerticalPadding)

            // Контентная область конкретной фичи вкладки инспектора
            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(viewModel.selectedOption.title)
                .accessibilityIdentifier(viewModel.contentAccessibilityID)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

public extension InspectorTabScaffoldView where Content == AppTabPlaceholderView<AppSortOption<Criterion>> {
    /// Упрощённый инициализатор с дефолтным отображением выбранной категории через `AppTabPlaceholderView` (Zero Boilerplate).
    init(viewModel: InspectorTabFeatureViewModel<Criterion>) {
        self.init(viewModel: viewModel) {
            AppTabPlaceholderView(tab: viewModel.selectedOption)
        }
    }
}
