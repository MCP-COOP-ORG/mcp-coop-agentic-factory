//
//  AppInfoTileListView.swift
//  MCP Coop: Agentic Factory
//  Core/Components
//  Универсальный перетаскиваемый вертикальный список информационных плиток с анимацией перестановки, поддержкой Pin/Locked зон и заморозкой при Drag-and-Drop (AC-2 .. AC-6 / SOLID / DRY / Zero Magic)
//

import SwiftUI
import UniformTypeIdentifiers

/// Универсальный вертикальный список плиток `AppInfoTileView`, управляемый чистой доменной стейт-машиной `InfoTileListState`.
/// Обеспечивает:
/// - плавную пружинную анимацию перестроения (`AppAnimations.tileReorderSpring`) при переключении булавки, всплытии активных элементов и ручном перетаскивании;
/// - вертикальный Drag-and-Drop внутри родительского `ScrollView` с заморозкой фоновой сортировки на время удержания плитки (`AC-3`, `AC-4`);
/// - защиту жёстко закреплённых элементов (`.pinnedLocked`, например `[MA]`) от сдвига (`AC-5`).
struct AppInfoTileListView<Item: InfoTilePresentable>: View {
    @Binding var state: InfoTileListState<Item>
    var tileAccessibilityIDProvider: ((Item) -> String)? = nil
    var onSelect: ((Item) -> Void)? = nil
    var onTogglePin: ((Item) -> Void)? = nil
    var onTopAccessoryTap: ((Item) -> Void)? = nil
    var onBottomAccessoryTap: ((Item) -> Void)? = nil

    @Environment(\.theme) private var theme

    var body: some View {
        let tileMetrics = theme.dimensions.tile

        VStack(alignment: .leading, spacing: tileMetrics.listSpacing) {
            ForEach(state.items) { item in
                tileRow(for: item)
            }
        }
        .padding(.vertical, tileMetrics.listVerticalInset)
        .padding(.horizontal, tileMetrics.listHorizontalInset)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .animation(AppAnimations.tileReorderSpring, value: state.items.map(\.id))
    }

    private func tileRow(for item: Item) -> some View {
        let isSelected = state.selectedID == item.id
        let isDragging = state.draggedID == item.id
        let customAccessibilityID = tileAccessibilityIDProvider?(item)
        let tileMetrics = theme.dimensions.tile
        let clampedIndentation = min(max(0, item.indentationLevel), tileMetrics.maxHierarchyIndentationLevel)
        let leadingIndentation = CGFloat(clampedIndentation) * tileMetrics.hierarchyIndentationStep

        let baseTile = AppInfoTileView(
            item: item,
            isSelected: isSelected,
            isDragging: isDragging,
            tileAccessibilityID: customAccessibilityID,
            onSelect: {
                state.select(item.id)
                onSelect?(item)
            },
            onTogglePin: {
                withAnimation(AppAnimations.tileReorderSpring) {
                    state.togglePin(for: item.id)
                }
                if let updated = state.item(for: item.id) {
                    onTogglePin?(updated)
                }
            },
            onTopAccessoryTap: {
                onTopAccessoryTap?(item)
            },
            onBottomAccessoryTap: {
                onBottomAccessoryTap?(item)
            }
        )

        return Group {
            if item.pinMode.isLocked {
                baseTile
            } else {
                baseTile.onDrag {
                    withAnimation(AppAnimations.tileDragLiftAnimation) {
                        _ = state.beginDrag(id: item.id)
                    }
                    return NSItemProvider(object: String(describing: item.id) as NSString)
                }
            }
        }
        .padding(.leading, leadingIndentation)
        .onDrop(
            of: [UTType.plainText],
            delegate: InfoTileDropDelegate(
                targetID: item.id,
                state: $state
            )
        )
    }
}

// MARK: - Делегат вертикального перетаскивания плиток (DropDelegate)
private struct InfoTileDropDelegate<Item: InfoTilePresentable>: DropDelegate {
    let targetID: Item.ID
    @Binding var state: InfoTileListState<Item>

    func dropEntered(info: DropInfo) {
        guard state.draggedID != nil, state.draggedID != targetID else {
            return
        }
        withAnimation(AppAnimations.tileReorderSpring) {
            _ = state.moveDraggedItem(to: targetID)
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        withAnimation(AppAnimations.tileDragLiftAnimation) {
            state.endDrag()
        }
        return true
    }

    func dropExited(info: DropInfo) {
        // Сохраняем режим перетаскивания до завершения дропа внутри списка
    }
}
