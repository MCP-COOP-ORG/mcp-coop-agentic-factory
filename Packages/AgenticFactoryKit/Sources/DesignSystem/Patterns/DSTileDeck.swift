// ABOUTME: DesignSystem/Patterns/DSTileDeck.swift
// ROLE: Универсальный адаптивный каркас горизонтальной ленты плиток с Pin, Drag & Drop, тайтл-поповером и пустым состоянием.
// BOUNDARIES: Не знает о размерах вложенных DSTile и бизнес-логике сущностей; работает поверх токенов и паттернов DesignSystem.
// CONTEXT: Единый контейнер для горизонтальных конвейеров плиток в Pipeline, Harness, Telemetry и будущих экранах.

package import SwiftUI

/// Описание интерактивной тайтл-кнопки и её мини-поповера над каркасом `DSTileDeck`.
package struct DSTileDeckHeader: Sendable, Equatable {
    package let title: String
    package let systemImage: String
    package let countText: String
    package let description: String
    package let addButtonTitle: String?

    package init(
        title: String,
        systemImage: String,
        countText: String,
        description: String,
        addButtonTitle: String? = nil
    ) {
        self.title = title
        self.systemImage = systemImage
        self.countText = countText
        self.description = description
        self.addButtonTitle = addButtonTitle
    }
}

/// Описание компактного пустого состояния фиксированной высоты плитки внутри `DSTileDeck`.
package struct DSTileDeckEmptyState: Sendable, Equatable {
    package let systemImage: String
    package let title: String

    package init(systemImage: String, title: String) {
        self.systemImage = systemImage
        self.title = title
    }
}

/// Конфигурация интерактивного поведения каркаса `DSTileDeck` (Pin, Lock, Drag & Drop, кнопка добавления).
package struct DSTileDeckBehavior<Item: Identifiable> {
    package let showsPinDragRail: Bool
    package let allowsReorder: Bool
    package let pinTooltip: String
    package let lockedTooltip: String
    package let isPinned: (Item) -> Bool
    package let isLocked: (Item) -> Bool
    package let pinAccessibilityID: ((Item) -> String?)?
    package let onTogglePin: ((Item.ID) -> Void)?
    package let onReorder: ((Item.ID, Item.ID) -> Void)?
    package let onAddAction: (() -> Void)?

    package init(
        showsPinDragRail: Bool = true,
        allowsReorder: Bool = true,
        pinTooltip: String = "",
        lockedTooltip: String = "",
        isPinned: @escaping (Item) -> Bool = { _ in false },
        isLocked: @escaping (Item) -> Bool = { _ in false },
        pinAccessibilityID: ((Item) -> String?)? = nil,
        onTogglePin: ((Item.ID) -> Void)? = nil,
        onReorder: ((Item.ID, Item.ID) -> Void)? = nil,
        onAddAction: (() -> Void)? = nil
    ) {
        self.showsPinDragRail = showsPinDragRail
        self.allowsReorder = allowsReorder
        self.pinTooltip = pinTooltip
        self.lockedTooltip = lockedTooltip
        self.isPinned = isPinned
        self.isLocked = isLocked
        self.pinAccessibilityID = pinAccessibilityID
        self.onTogglePin = onTogglePin
        self.onReorder = onReorder
        self.onAddAction = onAddAction
    }
}

private enum DSTileDeckTokens {
    static let headerHeight: CGFloat = 20
    static let headerSpacing: CGFloat = DSSpacing.sm
}

/// Универсальный адаптивный каркас горизонтальной ленты плиток `DSTile`.
package struct DSTileDeck<
    Item: Identifiable,
    TileContent: View,
    TrailingHeader: View
>: View where Item.ID: LosslessStringConvertible & Hashable {
    @Environment(\.theme) private var theme

    @State private var isHeaderPopoverPresented = false
    @State private var dropTargetID: Item.ID?
    @State private var deckWidth: CGFloat?

    private let header: DSTileDeckHeader
    private let items: [Item]
    private let emptyState: DSTileDeckEmptyState?
    private let behavior: DSTileDeckBehavior<Item>
    private let trailingHeader: () -> TrailingHeader
    private let tileContent: (Item) -> TileContent

    package init(
        header: DSTileDeckHeader,
        items: [Item],
        emptyState: DSTileDeckEmptyState? = nil,
        behavior: DSTileDeckBehavior<Item>,
        @ViewBuilder trailingHeader: @escaping () -> TrailingHeader,
        @ViewBuilder content: @escaping (Item) -> TileContent
    ) {
        self.header = header
        self.items = items
        self.emptyState = emptyState
        self.behavior = behavior
        self.trailingHeader = trailingHeader
        tileContent = content
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: DSTileDeckTokens.headerSpacing) {
            headerRow(for: header)
            collectionBody
                .frame(minWidth: .zero, maxWidth: .infinity, alignment: .leading)
                .onGeometryChange(for: CGFloat.self) { proxy in
                    floor(proxy.size.width)
                } action: { newWidth in
                    guard newWidth > .zero, deckWidth != newWidth else { return }
                    deckWidth = newWidth
                }
        }
    }

    private func headerRow(for header: DSTileDeckHeader) -> some View {
        HStack(spacing: DSSpacing.sm) {
            titlePopoverButton(for: header)
            Spacer(minLength: DSSpacing.sm)
            trailingHeader()
        }
        .frame(height: DSTileDeckTokens.headerHeight)
    }

    private func titlePopoverButton(for header: DSTileDeckHeader) -> some View {
        Button {
            isHeaderPopoverPresented.toggle()
        } label: {
            DSButtonLabel(
                "\(header.title) (\(header.countText))",
                leadingSymbol: header.systemImage
            )
        }
        .buttonStyle(.ds(.bare(
            tone: .neutral,
            size: .s,
            behavior: DSButtonBehavior(isActive: isHeaderPopoverPresented)
        )))
        .frame(height: DSTileDeckTokens.headerHeight, alignment: .center)
        .popover(isPresented: $isHeaderPopoverPresented, arrowEdge: .bottom) {
            headerPopoverContent(for: header)
        }
    }

    private func headerPopoverContent(for header: DSTileDeckHeader) -> some View {
        DSPopoverContainer(width: DSControlMetrics.popoverDefaultWidth, surface: .nativeGlass) {
            VStack(alignment: .leading, spacing: DSSpacing.sm) {
                HStack(spacing: DSSpacing.xs) {
                    Image(systemName: header.systemImage)
                        .font(DSTypography.cardTitle)
                        .foregroundStyle(theme.accentPrimary)
                    Text(header.title)
                        .font(DSTypography.cardTitle)
                        .foregroundStyle(theme.textPrimary)
                    Spacer(minLength: DSSpacing.xs)
                    DSBadge(text: header.countText, tone: .accent, isMonospaced: true)
                }

                Text(header.description)
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                if let addButtonTitle = header.addButtonTitle,
                   !addButtonTitle.isEmpty,
                   let onAddAction = behavior.onAddAction {
                    DSDivider()

                    Button {
                        onAddAction()
                        isHeaderPopoverPresented = false
                    } label: {
                        DSButtonLabel(addButtonTitle, leadingSymbol: AppSymbols.plus)
                    }
                    .buttonStyle(.ds(.pill(tone: .accent, size: .m)))
                }
            }
        }
        .onExitCommand {
            isHeaderPopoverPresented = false
        }
    }

    @ViewBuilder
    private var collectionBody: some View {
        if items.isEmpty, let emptyState {
            DSTileDeckEmptyRow(systemImage: emptyState.systemImage, title: emptyState.title)
        } else {
            let itemOrderKey = items.map(\.id)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: DSSpacing.sm) {
                    ForEach(items) { item in
                        cellView(for: item)
                    }
                }
                .animation(DSAnimation.listReorder, value: itemOrderKey)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func cellView(for item: Item) -> some View {
        let itemPinned = behavior.isPinned(item)
        let itemLocked = behavior.isLocked(item)
        let canDragDrop = behavior.allowsReorder && !itemLocked && behavior.onReorder != nil
        let context = DSTileCellContext(
            showsPinDragRail: behavior.showsPinDragRail,
            isPinned: itemPinned,
            isLocked: itemLocked,
            isDropTarget: dropTargetID == item.id,
            dragPayload: canDragDrop ? String(item.id) : nil,
            pinTooltip: behavior.pinTooltip,
            lockedTooltip: behavior.lockedTooltip,
            pinAccessibilityID: behavior.pinAccessibilityID?(item),
            onTogglePin: {
                withAnimation(DSAnimation.listReorder) {
                    behavior.onTogglePin?(item.id)
                }
            }
        )

        return tileContent(item)
            .environment(\.dsTileCellContext, context)
            .environment(\.dsTileDeckWidth, deckWidth)
            .modifier(
                DSTileDeckDropModifier(
                    isEnabled: canDragDrop,
                    onDropTargetChanged: { targeted in
                        if targeted {
                            dropTargetID = item.id
                        } else if dropTargetID == item.id {
                            dropTargetID = nil
                        }
                    },
                    onDropSourceID: { sourceID in
                        guard sourceID != item.id else { return }
                        withAnimation(DSAnimation.listReorder) {
                            behavior.onReorder?(sourceID, item.id)
                        }
                    }
                )
            )
    }
}

package extension DSTileDeck where TrailingHeader == EmptyView {
    init(
        header: DSTileDeckHeader,
        items: [Item],
        emptyState: DSTileDeckEmptyState? = nil,
        behavior: DSTileDeckBehavior<Item>,
        @ViewBuilder content: @escaping (Item) -> TileContent
    ) {
        self.init(
            header: header,
            items: items,
            emptyState: emptyState,
            behavior: behavior,
            trailingHeader: { EmptyView() },
            content: content
        )
    }
}

private struct DSTileDeckDropModifier<ItemID: LosslessStringConvertible & Hashable>: ViewModifier {
    let isEnabled: Bool
    let onDropTargetChanged: (Bool) -> Void
    let onDropSourceID: (ItemID) -> Void

    func body(content: Content) -> some View {
        if isEnabled {
            content
                .dropDestination(for: String.self) { droppedRawIDs, _ in
                    onDropTargetChanged(false)
                    guard let raw = droppedRawIDs.first,
                          let sourceID = ItemID(raw) else {
                        return false
                    }
                    onDropSourceID(sourceID)
                    return true
                } isTargeted: { targeted in
                    onDropTargetChanged(targeted)
                }
        } else {
            content
        }
    }
}

/// Компактная пустая строка фиксированной высоты одной плитки (`ribbonCardHeight`), чтобы пустая лента не ломала сетку.
private struct DSTileDeckEmptyRow: View {
    @Environment(\.theme) private var theme

    let systemImage: String
    let title: String

    var body: some View {
        HStack(spacing: DSSpacing.sm) {
            Image(systemName: systemImage)
                .font(DSTypography.callout)
                .foregroundStyle(theme.textMuted)
            Text(title)
                .font(DSTypography.caption)
                .foregroundStyle(theme.textMuted)
                .lineLimit(1)
        }
        .frame(
            maxWidth: .infinity,
            minHeight: DSControlMetrics.ribbonCardHeight,
            maxHeight: DSControlMetrics.ribbonCardHeight
        )
        .background(
            RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                .fill(theme.surfaceElevated.opacity(DSOpacity.disabled))
        )
        .overlay(
            RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                .strokeBorder(theme.borderSubtle, lineWidth: DSStroke.subtle)
        )
    }
}
