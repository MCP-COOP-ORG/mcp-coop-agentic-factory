// ABOUTME: EngineRuntime/Kernel/Subagents/AgentTurnCancellationRegistry.swift
// ROLE: Потокобезопасный реестр гранулярной и каскадной отмены активных ходов [MA] и [SA-1..N] на базе MutexBox и AtomicCounter.
// BOUNDARIES: Nonisolated-классы; запрещены зависимости от SwiftUI, @MainActor, AppStrings и небезопасные NSLock/@unchecked Sendable.
// CONTEXT: Используется RuntimeTurnOrchestrator, AgentKernel и SubagentOrchestrationService для мгновенного прерывания родительских и дочерних ходов.

package import Domain
package import Foundation
import CommonFoundation

/// Потокобезопасный неблокирующий счётчик шагов хода (`1, 2, 3...`), делегирующий атомарное приращение `AtomicCounter`.
package final class NonisolatedStepIndexCounter: Sendable {
    private let counter: AtomicCounter

    package init() {
        self.counter = AtomicCounter(0)
    }

    package func next() -> Int {
        counter.increment()
    }
}

/// Потокобезопасный реестр управления отменой активных `Task`-дескрипторов по ключу `(sessionID, actorTag)`.
///
/// Обеспечивает точечную остановку отдельного саб-агента без срыва родительского хода `[MA]`
/// и каскадную остановку всех активных саб-агентов сессии при отмене `.defaultRoot`.
package final class AgentTurnCancellationRegistry: Sendable {
    private struct TurnKey: Hashable, Sendable {
        let sessionID: UUID
        let actorTag: AgentActorTag
    }

    private enum RaceOutcome<Value: Sendable>: Sendable {
        case finished(Value)
        case cancelledSignal
    }

    private struct ActiveTurnEntry: Sendable {
        let tokenID: UUID
        let cancelAction: @Sendable () -> Void
        var isCancelled: Bool = false
        var cascadedFromMain: Bool = false
        var waiters: [UUID: CheckedContinuation<Void, Never>] = [:]
    }

    private struct CancellationBatchItem: Sendable {
        let action: @Sendable () -> Void
        let waiters: [CheckedContinuation<Void, Never>]
    }

    private let entries: MutexBox<[TurnKey: ActiveTurnEntry]>

    package init() {
        self.entries = MutexBox([:])
    }

    /// Регистрирует активный ход агента и возвращает уникальный токен регистрации.
    @discardableResult
    package func registerTurn(
        sessionID: UUID,
        actorTag: AgentActorTag,
        cancelAction: @escaping @Sendable () -> Void
    ) -> UUID {
        let tokenID = UUID()
        let key = TurnKey(sessionID: sessionID, actorTag: actorTag)
        let staleWaiters: [CheckedContinuation<Void, Never>] = entries.withLock { map in
            let previousWaiters = map[key].map { Array($0.waiters.values) } ?? []
            map[key] = ActiveTurnEntry(
                tokenID: tokenID,
                cancelAction: cancelAction
            )
            return previousWaiters
        }
        for waiter in staleWaiters {
            waiter.resume()
        }
        return tokenID
    }

    /// Снимает регистрацию завершённого хода, если `tokenID` совпадает с текущим активным ходом.
    package func unregisterTurn(
        sessionID: UUID,
        actorTag: AgentActorTag,
        tokenID: UUID
    ) {
        let key = TurnKey(sessionID: sessionID, actorTag: actorTag)
        let pendingWaiters: [CheckedContinuation<Void, Never>] = entries.withLock { map in
            guard let existing = map[key], existing.tokenID == tokenID else {
                return []
            }
            _ = map.removeValue(forKey: key)
            return Array(existing.waiters.values)
        }
        for waiter in pendingWaiters {
            waiter.resume()
        }
    }

    /// Проверяет, был ли данный ход явно отменён через реестр.
    package func isTurnCancelled(
        sessionID: UUID,
        actorTag: AgentActorTag,
        tokenID: UUID? = nil
    ) -> Bool {
        let key = TurnKey(sessionID: sessionID, actorTag: actorTag)
        return entries.read { map in
            guard let entry = map[key] else { return false }
            if let tokenID, entry.tokenID != tokenID {
                return false
            }
            return entry.isCancelled
        }
    }

    /// Проверяет, была ли отмена саб-агента вызвана каскадной остановкой родительского `Coordinator`.
    package func wasCascadedFromMain(
        sessionID: UUID,
        actorTag: AgentActorTag,
        tokenID: UUID
    ) -> Bool {
        let key = TurnKey(sessionID: sessionID, actorTag: actorTag)
        let mainKey = TurnKey(sessionID: sessionID, actorTag: .defaultRoot)
        return entries.read { map in
            if map[mainKey]?.isCancelled == true {
                return true
            }
            guard let entry = map[key], entry.tokenID == tokenID else {
                return false
            }
            return entry.cascadedFromMain
        }
    }

    /// Возвращает множество всех активно выполняющихся агентов указанной сессии.
    package func activeAgents(in sessionID: UUID) -> Set<AgentActorTag> {
        entries.read { map in
            var result = Set<AgentActorTag>()
            for (key, entry) in map where key.sessionID == sessionID && !entry.isCancelled {
                result.insert(key.actorTag)
            }
            return result
        }
    }

    /// Отменяет активный ход указанного агента: каскадно для `.defaultRoot` или точечно для дочернего экземпляра.
    package func cancelAgent(sessionID: UUID, actorTag: AgentActorTag) {
        let actionsAndWaiters: [CancellationBatchItem] = entries.withLock { map in
            var collected: [CancellationBatchItem] = []
            if actorTag.isDefaultRoot {
                for (key, var entry) in map where key.sessionID == sessionID {
                    guard !entry.isCancelled else { continue }
                    entry.isCancelled = true
                    entry.cascadedFromMain = true
                    let waiters = Array(entry.waiters.values)
                    entry.waiters.removeAll()
                    map[key] = entry
                    collected.append(CancellationBatchItem(action: entry.cancelAction, waiters: waiters))
                }
            } else {
                let targetKey = TurnKey(sessionID: sessionID, actorTag: actorTag)
                if var entry = map[targetKey], !entry.isCancelled {
                    entry.isCancelled = true
                    let waiters = Array(entry.waiters.values)
                    entry.waiters.removeAll()
                    map[targetKey] = entry
                    collected.append(CancellationBatchItem(action: entry.cancelAction, waiters: waiters))
                }
            }
            return collected
        }

        for item in actionsAndWaiters {
            item.action()
            for waiter in item.waiters {
                waiter.resume()
            }
        }
    }

    /// Отменяет и очищает все активные задачи указанной сессии.
    package func cancelSession(_ sessionID: UUID) {
        cancelAgent(sessionID: sessionID, actorTag: .defaultRoot)
        let remaining: [CancellationBatchItem] = entries.withLock { map in
            var collected: [CancellationBatchItem] = []
            for (key, entry) in map where key.sessionID == sessionID {
                collected.append(
                    CancellationBatchItem(
                        action: entry.cancelAction,
                        waiters: Array(entry.waiters.values)
                    )
                )
            }
            map = map.filter { $0.key.sessionID != sessionID }
            return collected
        }
        for item in remaining {
            item.action()
            for waiter in item.waiters {
                waiter.resume()
            }
        }
    }

    /// Ожидает сигнала отмены конкретного токена хода или отмены текущей структурированной задачи.
    package func waitForCancellation(
        sessionID: UUID,
        actorTag: AgentActorTag,
        tokenID: UUID
    ) async {
        let waiterID = UUID()
        let key = TurnKey(sessionID: sessionID, actorTag: actorTag)
        let taskCancelled = MutexBox(false)

        await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                let resumeImmediately: Bool = entries.withLock { map in
                    let isAlreadyCancelled = taskCancelled.value
                    guard !isAlreadyCancelled,
                          var entry = map[key],
                          entry.tokenID == tokenID,
                          !entry.isCancelled else {
                        return true
                    }
                    entry.waiters[waiterID] = continuation
                    map[key] = entry
                    return false
                }
                if resumeImmediately {
                    continuation.resume()
                }
            }
        } onCancel: {
            let waiterToResume: CheckedContinuation<Void, Never>? = self.entries.withLock { map in
                taskCancelled.withLock { $0 = true }
                guard var entry = map[key], entry.tokenID == tokenID else {
                    return nil
                }
                let removed = entry.waiters.removeValue(forKey: waiterID)
                map[key] = entry
                return removed
            }
            waiterToResume?.resume()
        }
    }

    /// Запускает изолированную задачу хода агента с мостом мгновенного разблокирования при вызове `cancelAgent`.
    package func runInterruptibleTurn<T: Sendable>(
        sessionID: UUID,
        actorTag: AgentActorTag,
        operation: @escaping @Sendable () async -> T,
        onCancelledFallback: @Sendable () async -> T
    ) async -> (value: T, wasCancelled: Bool, wasCascadedFromMain: Bool) {
        let cancelBox = MutexBox<(cancelled: Bool, task: Task<T, Never>?)>((false, nil))
        let tokenID = registerTurn(sessionID: sessionID, actorTag: actorTag) {
            let task = cancelBox.withLock { state in
                state.cancelled = true
                return state.task
            }
            task?.cancel()
        }
        let innerTask = Task<T, Never> {
            await operation()
        }
        let alreadyCancelled = cancelBox.withLock { state in
            state.task = innerTask
            return state.cancelled
        }
        if alreadyCancelled {
            innerTask.cancel()
        }

        let raceResult: RaceOutcome<T> = await withTaskCancellationHandler {
            await withTaskGroup(of: RaceOutcome<T>.self) { group in
                group.addTask {
                    let result = await innerTask.value
                    return .finished(result)
                }
                group.addTask { [self] in
                    await self.waitForCancellation(
                        sessionID: sessionID,
                        actorTag: actorTag,
                        tokenID: tokenID
                    )
                    return .cancelledSignal
                }

                let first = await group.next() ?? .cancelledSignal
                group.cancelAll()
                return first
            }
        } onCancel: {
            self.cancelAgent(sessionID: sessionID, actorTag: actorTag)
        }

        let cancelledFlag = isTurnCancelled(sessionID: sessionID, actorTag: actorTag, tokenID: tokenID) || Task
            .isCancelled
        let cascadedFlag = wasCascadedFromMain(sessionID: sessionID, actorTag: actorTag, tokenID: tokenID) || Task
            .isCancelled
        unregisterTurn(sessionID: sessionID, actorTag: actorTag, tokenID: tokenID)

        switch raceResult {
        case let .finished(value) where !cancelledFlag:
            return (value, false, false)
        case .finished, .cancelledSignal:
            innerTask.cancel()
            let fallback = await onCancelledFallback()
            return (fallback, true, cascadedFlag)
        }
    }
}
