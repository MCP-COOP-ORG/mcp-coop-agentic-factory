// ABOUTME: PresentationState/Projections/TelemetryModelOrderEngine.swift
// ROLE: Детерминированный движок упорядочивания карточек моделей обсерватории с инвариантом Pinned → Unpinned.
// BOUNDARIES: Чистая неизолированная структура Value Type без SwiftUI, состояния и файлового I/O.
// CONTEXT: Зеркалирует PipelineSubagentGridOrderEngine для горизонтального Drag & Drop и Pin моделей в средней зоне.

import Foundation

/// Детерминированный алгоритм упорядочивания моделей в ленте колец: `Pinned` → `Unpinned`.
package struct TelemetryModelOrderEngine: Sendable {
    package init() {}

    /// Строит упорядоченный список ключей моделей: `Pinned` → `Unpinned` (новые модели добавляются в конец `Unpinned`).
    package static func orderedKeys(
        catalogKeys: [String],
        orderedKeys: [String],
        pinnedKeys: [String]
    ) -> [String] {
        let uniqueCatalog = deduplicatedKeys(catalogKeys)
        let catalogSet = Set(uniqueCatalog)

        var seen: Set<String> = []
        var knownOrdered: [String] = []
        for key in orderedKeys where catalogSet.contains(key) {
            if seen.insert(key).inserted {
                knownOrdered.append(key)
            }
        }

        let newKeys = uniqueCatalog.filter { !seen.contains($0) }
        let combined = knownOrdered + newKeys
        let pinnedSet = Set(pinnedKeys)

        let pinned = combined.filter { pinnedSet.contains($0) }
        let unpinned = combined.filter { !pinnedSet.contains($0) }
        return pinned + unpinned
    }

    /// Переключает закрепление (`Pin`) модели с сохранением относительного порядка внутри обеих групп.
    package static func togglePin(
        _ key: String,
        catalogKeys: [String],
        orderedKeys currentOrder: [String],
        pinnedKeys currentPinned: [String]
    ) -> (orderedKeys: [String], pinnedKeys: [String]) {
        let ordered = orderedKeys(catalogKeys: catalogKeys, orderedKeys: currentOrder, pinnedKeys: currentPinned)
        var pinnedSet = Set(currentPinned)

        guard ordered.contains(key) else {
            return normalizedResult(ordered: ordered, pinnedSet: pinnedSet)
        }

        if pinnedSet.contains(key) {
            pinnedSet.remove(key)
        } else {
            pinnedSet.insert(key)
        }

        return normalizedResult(ordered: ordered, pinnedSet: pinnedSet)
    }

    /// Перемещает модель `sourceKey` перед `targetKey` строго внутри одной группы (`Pinned` или `Unpinned`).
    package static func move(
        sourceKey: String,
        before targetKey: String,
        catalogKeys: [String],
        orderedKeys currentOrder: [String],
        pinnedKeys currentPinned: [String]
    ) -> (orderedKeys: [String], pinnedKeys: [String]) {
        let ordered = orderedKeys(catalogKeys: catalogKeys, orderedKeys: currentOrder, pinnedKeys: currentPinned)
        let pinnedSet = Set(currentPinned)

        guard sourceKey != targetKey,
              ordered.contains(sourceKey),
              ordered.contains(targetKey),
              pinnedSet.contains(sourceKey) == pinnedSet.contains(targetKey) else {
            return normalizedResult(ordered: ordered, pinnedSet: pinnedSet)
        }

        var pinned = ordered.filter { pinnedSet.contains($0) }
        var unpinned = ordered.filter { !pinnedSet.contains($0) }

        if pinnedSet.contains(sourceKey) {
            reorder(&pinned, source: sourceKey, before: targetKey)
        } else {
            reorder(&unpinned, source: sourceKey, before: targetKey)
        }

        return (orderedKeys: pinned + unpinned, pinnedKeys: pinned)
    }

    private static func reorder(_ items: inout [String], source: String, before target: String) {
        guard let sourceIndex = items.firstIndex(of: source) else { return }
        let removed = items.remove(at: sourceIndex)
        guard let targetIndex = items.firstIndex(of: target) else {
            items.append(removed)
            return
        }
        items.insert(removed, at: targetIndex)
    }

    private static func normalizedResult(
        ordered: [String],
        pinnedSet: Set<String>
    ) -> (orderedKeys: [String], pinnedKeys: [String]) {
        let pinned = ordered.filter { pinnedSet.contains($0) }
        let unpinned = ordered.filter { !pinnedSet.contains($0) }
        return (orderedKeys: pinned + unpinned, pinnedKeys: pinned)
    }

    private static func deduplicatedKeys(_ keys: [String]) -> [String] {
        var seen: Set<String> = []
        var result: [String] = []
        for key in keys where seen.insert(key).inserted {
            result.append(key)
        }
        return result
    }
}
