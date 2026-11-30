// ABOUTME: Domain/Entities/InfoTileEntities.swift
// ROLE: Доменные сущности информационных плашек верхнего бара (InfoTileItem, InfoTileKind, InfoTileTone).
// BOUNDARIES: Запрещены зависимости от DesignSystem/ThemePalette и вёрстка SwiftUI.
// CONTEXT: Модели информационных плиток верхнего бара (состояние песочницы, расход токенов, Git-статус).

import Foundation

/// Универсальный протокол сущности, управляемой стейт-машиной списка информационных плиток.
package protocol InfoTilePresentable: Identifiable, Sendable, Equatable where ID: Hashable & Sendable {
    var pinMode: InfoTilePinMode { get }
    var isActive: Bool { get }

    func withPinMode(_ newPinMode: InfoTilePinMode) -> Self
    func withActivity(isActive: Bool, topAccessory: InfoTileTopAccessory?) -> Self
}

/// Универсальная модель плитки для разделов Agents, Hooks, Skills, MCP, Models и Context.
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
package struct InfoTileListState<Item: InfoTilePresentable>: Sendable, Equatable {
    package private(set) var items: [Item]
    package private(set) var selectedID: Item.ID?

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
    }

    package mutating func select(_ id: Item.ID) {
        guard items.contains(where: { $0.id == id }) else {
            return
        }
        selectedID = id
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

        if isActive, !previous.isActive {
            promoteActiveItemToTopOfItsZone(id: id)
        }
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
