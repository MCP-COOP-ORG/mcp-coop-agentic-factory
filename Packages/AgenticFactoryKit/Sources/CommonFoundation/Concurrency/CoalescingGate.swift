// ABOUTME: CommonFoundation/Concurrency/CoalescingGate.swift
// ROLE: Координатор дедупликации параллельных асинхронных операций (Single-Flight) с кооперативной отменой ожидающих.
// BOUNDARIES: Запрещены неструктурированные detached tasks без привязки к вызывающему скоупу и утечки подписчиков.
// CONTEXT: Базовый примитив конкурентности на базе Synchronization.Mutex для дедупликации параллельных запросов.

import Foundation
import Synchronization

/// Потокобезопасный шлюз коалесцирования параллельных запросов (`Single-Flight`) по ключу.
/// Поддерживает кооперативную отмену отдельного вызывающего и автоматическую отмену фоновой задачи при отмене всех
/// ожидающих.
package final class CoalescingGate<Key: Hashable & Sendable, Value: Sendable>: Sendable {
    private struct InFlightEntry {
        let generation: UUID
        var task: Task<Void, Never>?
        var waiters: [UUID: CheckedContinuation<Value, any Error>] = [:]
    }

    private let activeTasks = Mutex<[Key: InFlightEntry]>([:])

    /// Создаёт новый экземпляр координатора коалесцирования.
    package init() {}

    /// Выполняет операцию для указанного ключа. Если операция для этого ключа уже выполняется,
    /// ожидает её завершения и возвращает общий результат без повторного запуска.
    package func execute(
        key: Key,
        operation: @escaping @Sendable () async throws -> Value
    ) async throws -> Value {
        try Task.checkCancellation()
        let waiterID = UUID()
        let generation = UUID()

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                var immediateCancellation: CheckedContinuation<Value, any Error>?

                activeTasks.withLock { registry in
                    if Task.isCancelled {
                        immediateCancellation = continuation
                        return
                    }
                    if var existing = registry[key] {
                        existing.waiters[waiterID] = continuation
                        registry[key] = existing
                        return
                    }
                    var createdEntry = InFlightEntry(
                        generation: generation,
                        task: nil,
                        waiters: [waiterID: continuation]
                    )
                    let runner = Task { [weak self] in
                        let outcome: Result<Value, any Error>
                        do {
                            outcome = try await .success(operation())
                        } catch {
                            outcome = .failure(error)
                        }
                        self?.completeEntry(key: key, generation: generation, result: outcome)
                    }
                    createdEntry.task = runner
                    registry[key] = createdEntry
                }

                if let immediateCancellation {
                    immediateCancellation.resume(throwing: CancellationError())
                }
            }
        } onCancel: {
            cancelWaiter(key: key, waiterID: waiterID)
        }
    }

    /// Количество выполняющихся в данный момент непустых фоновых задач.
    package var inFlightCount: Int {
        activeTasks.withLock { $0.count }
    }

    private func completeEntry(key: Key, generation: UUID, result: Result<Value, any Error>) {
        let waitersToResume: [CheckedContinuation<Value, any Error>] = activeTasks.withLock { registry in
            guard let entry = registry[key], entry.generation == generation else {
                return []
            }
            registry.removeValue(forKey: key)
            return Array(entry.waiters.values)
        }
        for waiter in waitersToResume {
            waiter.resume(with: result)
        }
    }

    private func cancelWaiter(key: Key, waiterID: UUID) {
        let cancellationOutcome: (
            continuation: CheckedContinuation<Value, any Error>?,
            taskToCancel: Task<Void, Never>?
        ) =
            activeTasks.withLock { registry in
                guard var entry = registry[key],
                      let removed = entry.waiters.removeValue(forKey: waiterID) else {
                    return (nil, nil)
                }
                if entry.waiters.isEmpty {
                    registry.removeValue(forKey: key)
                    return (removed, entry.task)
                }
                registry[key] = entry
                return (removed, nil)
            }
        cancellationOutcome.continuation?.resume(throwing: CancellationError())
        cancellationOutcome.taskToCancel?.cancel()
    }
}
