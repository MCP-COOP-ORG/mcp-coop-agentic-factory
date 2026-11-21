// ABOUTME: Domain/Entities/InfoTileEntities.swift
// ROLE: Универсальные сущности информационных плиток (InfoTileEntity, InfoTilePresentable, InfoTileListState).
// BOUNDARIES: Запрещены рендеринг SwiftUI-вьюшек и токены дизайна оформления карточек.
// CONTEXT: .context/entities/modules/mod-domain.md

import Foundation

/// Универсальный протокол сущности, управляемой стейт-машиной списка информационных плиток.
// periphery:ignore
package protocol InfoTilePresentable: Identifiable, Sendable, Equatable where ID: Hashable & Sendable {
    var codeBadge: String? { get }
    var kind: InfoTileKind { get }
    var title: String { get }
    var pinMode: InfoTilePinMode { get }
    var isActive: Bool { get }
    var topAccessory: InfoTileTopAccessory { get }
    var bottomAccessory: InfoTileBottomAccessory { get }
    var tags: [InfoTileTagItem] { get }
    var infoTooltip: String? { get }
    var indentationLevel: Int { get }

    func withPinMode(_ newPinMode: InfoTilePinMode) -> Self
    func withActivity(isActive: Bool, topAccessory: InfoTileTopAccessory?) -> Self
}

// periphery:ignore
package extension InfoTilePresentable {
    var infoTooltip: String? {
        nil
    }

    var indentationLevel: Int {
        0
    }
}

/// Универсальная модель плитки для разделов Agents, Hooks, Skills, MCP, Models и Context.
// periphery:ignore
package struct InfoTileEntity: InfoTilePresentable, Hashable {
    package let id: String
    package let codeBadge: String?
    package let kind: InfoTileKind
    package private(set) var title: String
    package private(set) var pinMode: InfoTilePinMode
    package private(set) var isActive: Bool
    package private(set) var topAccessory: InfoTileTopAccessory
    package let bottomAccessory: InfoTileBottomAccessory
    package private(set) var tags: [InfoTileTagItem]
    package let infoTooltip: String?
    package let indentationLevel: Int

    package init(
        id: String,
        codeBadge: String? = nil,
        kind: InfoTileKind = .generic,
        title: String,
        pinMode: InfoTilePinMode = .configurable(isPinned: false),
        isActive: Bool = false,
        topAccessory: InfoTileTopAccessory = .activityRing(activeCount: nil, isSpinning: false),
        bottomAccessory: InfoTileBottomAccessory = .info,
        tags: [InfoTileTagItem] = [],
        infoTooltip: String? = nil,
        indentationLevel: Int = 0
    ) {
        self.id = id
        self.codeBadge = codeBadge.map { InfoTileSyntaxTokens.formatBracketedCode($0) }
        self.kind = kind
        self.title = title
        self.pinMode = pinMode
        self.isActive = isActive
        self.topAccessory = topAccessory
        self.bottomAccessory = bottomAccessory
        self.tags = tags
        self.infoTooltip = infoTooltip
        self.indentationLevel = max(0, indentationLevel)
    }

    private func copy(_ mutate: (inout InfoTileEntity) -> Void) -> InfoTileEntity {
        var duplicate = self
        mutate(&duplicate)
        return duplicate
    }

    package func withPinMode(_ newPinMode: InfoTilePinMode) -> InfoTileEntity {
        copy { $0.pinMode = newPinMode }
    }

    package func withActivity(
        isActive: Bool,
        topAccessory: InfoTileTopAccessory? = nil
    ) -> InfoTileEntity {
        let resolvedTopAccessory: InfoTileTopAccessory = if let topAccessory {
            topAccessory
        } else if case let .activityRing(activeCount, _) = self.topAccessory {
            .activityRing(activeCount: activeCount, isSpinning: isActive)
        } else {
            self.topAccessory
        }

        return copy {
            $0.isActive = isActive
            $0.topAccessory = resolvedTopAccessory
        }
    }
}

/// Чистая доменная стейт-машина перетаскиваемого списка информационных плиток.
// periphery:ignore
package struct InfoTileListState<Item: InfoTilePresentable>: Sendable, Equatable {
    package private(set) var items: [Item]
    package private(set) var selectedID: Item.ID?
    package private(set) var draggedID: Item.ID?

    package var isDragging: Bool {
        draggedID != nil
    }

    package var selectedItem: Item? {
        guard let selectedID else {
            return nil
        }
        return items.first { $0.id == selectedID }
    }

    package init(
        items: [Item],
        selectedID: Item.ID? = nil
    ) {
        let normalized = Self.normalizeZones(in: items)
        self.items = normalized
        if let selectedID, normalized.contains(where: { $0.id == selectedID }) {
            self.selectedID = selectedID
        } else {
            self.selectedID = normalized.first?.id
        }
        self.draggedID = nil
    }

    package mutating func select(_ id: Item.ID) {
        guard items.contains(where: { $0.id == id }) else {
            return
        }
        selectedID = id
    }

    package func item(for id: Item.ID) -> Item? {
        items.first { $0.id == id }
    }

    package mutating func togglePin(for id: Item.ID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else {
            return
        }
        let current = items[index]
        guard current.pinMode.isInteractive else {
            return
        }
        let updated = current.withPinMode(current.pinMode.toggled())
        items[index] = updated
        items = Self.normalizeZones(in: items)
    }

    package mutating func setActivity(
        for id: Item.ID,
        isActive: Bool,
        topAccessory: InfoTileTopAccessory? = nil
    ) {
        guard let index = items.firstIndex(where: { $0.id == id }) else {
            return
        }
        let previous = items[index]
        let updated = previous.withActivity(isActive: isActive, topAccessory: topAccessory)
        items[index] = updated

        guard !isDragging else {
            return
        }

        if isActive, !previous.isActive {
            promoteActiveItemToTopOfItsZone(id: id)
        }
    }

    package mutating func beginDrag(id: Item.ID) -> Bool {
        guard let item = items.first(where: { $0.id == id }),
              !item.pinMode.isLocked else {
            return false
        }
        draggedID = id
        return true
    }

    package mutating func moveDraggedItem(to targetID: Item.ID) -> Bool {
        guard let currentDraggedID = draggedID,
              currentDraggedID != targetID,
              let fromIndex = items.firstIndex(where: { $0.id == currentDraggedID }),
              let rawToIndex = items.firstIndex(where: { $0.id == targetID }) else {
            return false
        }

        let draggedItem = items[fromIndex]
        guard !draggedItem.pinMode.isLocked else {
            return false
        }

        let lockedCount = items.prefix(while: { $0.pinMode.isLocked }).count
        let pinnedCount = items.dropFirst(lockedCount).prefix(while: { $0.pinMode.isPinned }).count
        let pinnedEnd = lockedCount + pinnedCount
        let zone: ClosedRange<Int> = draggedItem.pinMode.isPinned
            ? lockedCount ... max(lockedCount, pinnedEnd - 1)
            : pinnedEnd ... max(pinnedEnd, items.count - 1)
        let clampedToIndex = min(max(zone.lowerBound, rawToIndex), zone.upperBound)
        guard fromIndex != clampedToIndex else {
            return false
        }

        var reordered = items
        let moved = reordered.remove(at: fromIndex)
        reordered.insert(moved, at: clampedToIndex)
        items = reordered
        return true
    }

    package mutating func endDrag() {
        draggedID = nil
    }

    private mutating func promoteActiveItemToTopOfItsZone(id: Item.ID) {
        guard let currentIndex = items.firstIndex(where: { $0.id == id }) else {
            return
        }
        let item = items[currentIndex]
        guard !item.pinMode.isLocked else {
            return
        }

        let lockedCount = items.prefix(while: { $0.pinMode.isLocked }).count
        let targetIndex: Int
        if item.pinMode.isPinned {
            targetIndex = lockedCount
        } else {
            let firstUnpinnedIndex = items.firstIndex(where: { !$0.pinMode.isPinned }) ?? lockedCount
            targetIndex = max(lockedCount, firstUnpinnedIndex)
        }

        guard currentIndex > targetIndex else {
            return
        }

        var updated = items
        let moved = updated.remove(at: currentIndex)
        updated.insert(moved, at: targetIndex)
        items = updated
    }

    private static func normalizeZones(in source: [Item]) -> [Item] {
        let locked = source.filter(\.pinMode.isLocked)
        let configurablePinned = source.filter { !$0.pinMode.isLocked && $0.pinMode.isPinned }
        let unpinnedActive = source.filter { !$0.pinMode.isPinned && $0.isActive }
        let unpinnedIdle = source.filter { !$0.pinMode.isPinned && !$0.isActive }
        return locked + configurablePinned + unpinnedActive + unpinnedIdle
    }
}

// periphery:ignore
package extension InfoTileListState where Item == InfoTileEntity {
    /// Создаёт сериализуемый слепок порядка карточек, булавок и выбранного элемента.
    func makeSnapshot() -> SessionTileListSnapshot {
        let orderedIDs = items.map(\.id)
        let pinnedIDs = items.compactMap { tile -> String? in
            if case let .configurable(isPinned) = tile.pinMode, isPinned {
                return tile.id
            }
            return nil
        }
        return SessionTileListSnapshot(
            orderedTileIDs: orderedIDs,
            pinnedTileIDs: pinnedIDs,
            selectedTileID: selectedID
        )
    }

    /// Восстанавливает состояние списка из слепка поверх базового набора плиток.
    static func restoring(
        from snapshot: SessionTileListSnapshot?,
        defaultTiles: [InfoTileEntity],
        fallbackSelectedID: String? = nil
    ) -> InfoTileListState<InfoTileEntity> {
        guard let snapshot else {
            return InfoTileListState(items: defaultTiles, selectedID: fallbackSelectedID)
        }
        let pinnedSet = Set(snapshot.pinnedTileIDs)
        let tilesWithRestoredPins = defaultTiles.map { tile -> InfoTileEntity in
            guard case .configurable = tile.pinMode else {
                return tile
            }
            return tile.withPinMode(.configurable(isPinned: pinnedSet.contains(tile.id)))
        }
        let tileMap = Dictionary(uniqueKeysWithValues: tilesWithRestoredPins.map { ($0.id, $0) })
        var orderedTiles: [InfoTileEntity] = []
        var seenIDs: Set<String> = []
        for id in snapshot.orderedTileIDs {
            if let tile = tileMap[id], seenIDs.insert(id).inserted {
                orderedTiles.append(tile)
            }
        }
        for tile in tilesWithRestoredPins where seenIDs.insert(tile.id).inserted {
            orderedTiles.append(tile)
        }
        return InfoTileListState(
            items: orderedTiles,
            selectedID: snapshot.selectedTileID ?? fallbackSelectedID
        )
    }
}
