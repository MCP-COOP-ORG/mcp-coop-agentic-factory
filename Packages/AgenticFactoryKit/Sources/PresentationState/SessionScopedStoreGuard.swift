// ABOUTME: PresentationState/SessionScopedStoreGuard.swift
// ROLE: Единый протокол и хелпер защиты от устаревших async-ответов (stale-await guard) в сторах PresentationState.
// BOUNDARIES: Запрещены импорты SwiftUI, AppKit и Engine*; работает только с activeSessionID на @MainActor.
// CONTEXT: Устраняет дублирование проверок activeSessionID == capturedSessionID после await в дочерних сторах.

package import Foundation

/// Именованные лимиты LRU-кэшей снимков сессий и рабочих пространств в памяти.
enum SessionCacheTokens {
    static let maxCachedSessions = 12
    static let maxCachedWorkspaces = 6
}

/// Детерминированный ограниченный LRU-кэш снимков состояния с поддержкой пометки устаревания (`dirty`).
package struct BoundedLRUCache<Key: Hashable, Value> {
    private let capacity: Int
    private var valuesByKey: [Key: Value] = [:]
    private var accessOrder: [Key] = []
    private var dirtyKeys: Set<Key> = []

    package init(capacity: Int) {
        self.capacity = max(1, capacity)
    }

    /// Возвращает сохранённое значение и поднимает ключ в конец LRU-очереди.
    package mutating func get(_ key: Key) -> Value? {
        guard let value = valuesByKey[key] else {
            return nil
        }
        touch(key)
        return value
    }

    /// Читает значение без изменения порядка LRU.
    package func peek(_ key: Key) -> Value? {
        valuesByKey[key]
    }

    /// Сохраняет свежее значение, снимает флаг `dirty` и при необходимости вытесняет самый старый ключ.
    package mutating func set(_ value: Value, for key: Key) {
        valuesByKey[key] = value
        dirtyKeys.remove(key)
        touch(key)
        evictIfNeeded()
    }

    /// Помечает запись как требующую фонового обновления при следующем доступе.
    package mutating func markDirty(_ key: Key) {
        if valuesByKey[key] != nil {
            dirtyKeys.insert(key)
        }
    }

    /// Возвращает `true`, если запись отсутствует или помечена как устаревшая.
    package func isDirty(_ key: Key) -> Bool {
        valuesByKey[key] == nil || dirtyKeys.contains(key)
    }

    /// Удаляет конкретную запись из кэша и снимает её флаг `dirty`.
    package mutating func remove(_ key: Key) {
        valuesByKey.removeValue(forKey: key)
        accessOrder.removeAll { $0 == key }
        dirtyKeys.remove(key)
    }

    /// Полностью очищает кэш.
    package mutating func removeAll() {
        valuesByKey.removeAll()
        accessOrder.removeAll()
        dirtyKeys.removeAll()
    }

    private mutating func touch(_ key: Key) {
        accessOrder.removeAll { $0 == key }
        accessOrder.append(key)
    }

    private mutating func evictIfNeeded() {
        while accessOrder.count > capacity {
            let evicted = accessOrder.removeFirst()
            valuesByKey.removeValue(forKey: evicted)
            dirtyKeys.remove(evicted)
        }
    }
}

/// Общий контракт стора, привязанного к текущей активной сессии `activeSessionID`.
package protocol SessionScopedStore: AnyObject {
    var activeSessionID: UUID? { get }
}

package extension SessionScopedStore {
    /// Выполняет асинхронную операцию и применяет результат или ошибку только если активная сессия не сменилась.
    @discardableResult
    func performIfSessionActive<Result>(
        _ targetSessionID: UUID?,
        operation: () async throws -> Result,
        onSuccess: (Result) -> Void = { _ in },
        onError: ((any Error) -> Void)? = nil
    ) async -> Bool {
        do {
            let result = try await operation()
            guard activeSessionID == targetSessionID else { return false }
            onSuccess(result)
            return true
        } catch {
            guard activeSessionID == targetSessionID else { return false }
            onError?(error)
            return false
        }
    }
}
