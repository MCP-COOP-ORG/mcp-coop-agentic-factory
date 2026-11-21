// ABOUTME: CommonFoundation/Concurrency/CoalescingGate.swift
// ROLE: Координатор дедупликации параллельных асинхронных операций (Single-Flight) для защиты от Cache Stampede.
// BOUNDARIES: Запрещены неструктурированные detached tasks без привязки к вызывающему скоупу и утечки подписчиков.
// CONTEXT: .context/entities/modules/mod-domain.md

import Synchronization

/// Потокобезопасный шлюз коалесцирования параллельных запросов (`Single-Flight`) по ключу.
/// Предотвращает дублирующие вычисления и сетевые запросы при одновременных обращениях к одному ресурсу.
// periphery:ignore
package final class CoalescingGate<Key: Hashable & Sendable, Value: Sendable>: Sendable {
    private let activeTasks = Mutex<[Key: Task<Value, any Error>]>([:])

    /// Создаёт новый экземпляр координатора коалесцирования.
    package init() {}

    /// Выполняет операцию для указанного ключа. Если операция для этого ключа уже выполняется,
    /// ожидает её завершения и возвращает общий результат без повторного запуска.
    package func execute(
        key: Key,
        operation: @escaping @Sendable () async throws -> Value
    ) async throws -> Value {
        let (task, isOwner): (Task<Value, any Error>, Bool) = activeTasks.withLock { registry in
            if let existing = registry[key] {
                return (existing, false)
            }
            let created = Task {
                try await operation()
            }
            registry[key] = created
            return (created, true)
        }

        defer {
            if isOwner {
                _ = activeTasks.withLock { registry in
                    registry.removeValue(forKey: key)
                }
            }
        }

        return try await task.value
    }

    /// Количество выполняющихся в данный момент непустых фоновых задач.
    package var inFlightCount: Int {
        activeTasks.withLock { $0.count }
    }
}
