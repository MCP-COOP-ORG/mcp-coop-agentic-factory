//
//  PromptAutocompletePaletteScaffoldView.swift
//  MCP Coop: Agentic Factory
//  Features/PromptComposer/Components
//  Универсальный generic-контейнер всплывающей карточки автодополнения (/ и @) над композером (AC-2, AC-3 / DRY / Swift 6)
//

import SwiftUI

/// Универсальный каркас всплывающей вверх карточки автодополнения над полем ввода `PromptComposerView` (`AC-2`, `AC-3`).
/// Инкапсулирует:
/// - Фиксированную шапку с разделителем `AppDivider`.
/// - Динамическую геометрию высоты ровно по контенту для `1...maxVisibleRows` строк (по умолчанию 5).
/// - Вертикальный скролл `ScrollView` со `ScrollViewReader` при превышении лимита строк.
/// - Автоматическую плавную прокрутку к выбранному элементу при навигации стрелками `↑` / `↓`.
/// - Семантический фон `surfaceSidebar`, рамку `borderSubtle`, скругление и тень темы.
public struct PromptAutocompletePaletteScaffoldView<
    Item: Identifiable,
    HeaderView: View,
    RowView: View,
    EmptyStateView: View
>: View {
    public let items: [Item]
    public let selectedIndex: Int
    public let maxVisibleRows: Int
    public let accessibilityIdentifier: String
    @ViewBuilder public let header: () -> HeaderView
    @ViewBuilder public let emptyView: () -> EmptyStateView
    @ViewBuilder public let rowView: (_ item: Item, _ index: Int, _ isSelected: Bool) -> RowView

    @Environment(\.theme) private var theme

    public init(
        items: [Item],
        selectedIndex: Int,
        maxVisibleRows: Int? = nil,
        accessibilityIdentifier: String,
        @ViewBuilder header: @escaping () -> HeaderView,
        @ViewBuilder emptyView: @escaping () -> EmptyStateView,
        @ViewBuilder rowView: @escaping (_ item: Item, _ index: Int, _ isSelected: Bool) -> RowView
    ) {
        self.items = items
        self.selectedIndex = selectedIndex
        self.maxVisibleRows = maxVisibleRows ?? ThemeDimensions.Prompt.standard.slashPaletteMaxVisibleRows
        self.accessibilityIdentifier = accessibilityIdentifier
        self.header = header
        self.emptyView = emptyView
        self.rowView = rowView
    }

    public var body: some View {
        let promptMetrics = theme.dimensions.prompt

        VStack(alignment: .leading, spacing: .zero) {
            // 1. Верхний слот шапки с подсказкой навигации или кнопкой возврата
            header()
                .fixedSize(horizontal: false, vertical: true)

            AppDivider()

            // 2. Список контента или пустое состояние
            if items.isEmpty {
                emptyView()
                    .padding(promptMetrics.slashPalettePadding)
            } else if items.count <= maxVisibleRows {
                rowsVStack(itemsToRender: items, promptMetrics: promptMetrics)
            } else {
                rowsVStack(
                    itemsToRender: Array(items.prefix(maxVisibleRows)),
                    promptMetrics: promptMetrics
                )
                .hidden()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .overlay {
                    ScrollViewReader { proxy in
                        ScrollView(.vertical, showsIndicators: true) {
                            rowsVStack(itemsToRender: items, promptMetrics: promptMetrics)
                        }
                        .onAppear {
                            scrollToSelectedItem(using: proxy, animated: false)
                        }
                        .onChange(of: selectedIndex) { _, _ in
                            scrollToSelectedItem(using: proxy, animated: true)
                        }
                    }
                }
            }
        }
        .background(theme.surfaceSidebar)
        .clipShape(RoundedRectangle(cornerRadius: promptMetrics.cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: promptMetrics.cornerRadius, style: .continuous)
                .strokeBorder(theme.borderSubtle, lineWidth: theme.dimensions.dividerThickness)
        )
        .shadow(
            color: Color.black.opacity(AppAnimations.autocompletePaletteShadowOpacity),
            radius: promptMetrics.slashPaletteShadowRadius,
            x: .zero,
            y: promptMetrics.slashPaletteShadowYOffset
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(accessibilityIdentifier)
    }

    // MARK: - Подкомпоненты

    @ViewBuilder
    private func rowsVStack(
        itemsToRender: [Item],
        promptMetrics: ThemeDimensions.Prompt
    ) -> some View {
        VStack(alignment: .leading, spacing: promptMetrics.slashPaletteRowSpacing) {
            ForEach(Array(itemsToRender.enumerated()), id: \.element.id) { offset, item in
                let actualIndex = items.firstIndex(where: { $0.id == item.id }) ?? offset
                rowView(item, actualIndex, actualIndex == selectedIndex)
                    .id(item.id)
            }
        }
        .padding(promptMetrics.slashPalettePadding)
    }

    private func scrollToSelectedItem(using proxy: ScrollViewProxy, animated: Bool) {
        guard items.indices.contains(selectedIndex) else {
            return
        }
        let targetID = items[selectedIndex].id
        if animated {
            withAnimation(AppAnimations.microInteraction) {
                proxy.scrollTo(targetID, anchor: .center)
            }
        } else {
            proxy.scrollTo(targetID, anchor: .center)
        }
    }
}

// MARK: - Удобный инициализатор без пустого состояния (EmptyView по умолчанию)

public extension PromptAutocompletePaletteScaffoldView where EmptyStateView == EmptyView {
    init(
        items: [Item],
        selectedIndex: Int,
        maxVisibleRows: Int? = nil,
        accessibilityIdentifier: String,
        @ViewBuilder header: @escaping () -> HeaderView,
        @ViewBuilder rowView: @escaping (_ item: Item, _ index: Int, _ isSelected: Bool) -> RowView
    ) {
        self.init(
            items: items,
            selectedIndex: selectedIndex,
            maxVisibleRows: maxVisibleRows,
            accessibilityIdentifier: accessibilityIdentifier,
            header: header,
            emptyView: { EmptyView() },
            rowView: rowView
        )
    }
}
