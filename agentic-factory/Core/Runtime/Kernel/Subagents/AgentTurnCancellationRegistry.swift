//
//  AgentTurnCancellationRegistry.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Kernel/Subagents
//  Потокобезопасный реестр гранулярной отмены активных ходов [MA] и [SA-1..N]: точечный Stop отдельного саб-агента без падения [MA] и каскадный Stop от [MA] ко всем рабочим саб-агентам (SDD AC-3, AC-4 / Synchronization.Mutex / Structured Concurrency Bridge / Sendable / Zero Magic)
//

import Foundation
import Synchronization

/// Потокобезопасный реестр управления отменой активных `Task`-дескрипторов по ключу `(sessionID, actorTag)` (`AC-3`).
///
/// **Why & How:**
/// 1. Исполнение каждого саб-агента оборачивается во внутреннюю `Task`, зарегистрированную в реестре под `(sessionID, SA-k)`
///    и связанную с родительской задачей `[MA]` через `withTaskCancellationHandler`.
/// 2. Вызов `cancelAgent(sessionID:actorTag: .subAgent(k))` отменяет **только** внутреннюю задачу `SA-k` и мгновенно пробуждает
///    ожидающий мост оркестратора, возвращая в `[MA]` детерминированный `AgentToolTokens.subagentStoppedByUserNotice` без срыва хода `[MA]` и соседних саб-агентов.
/// 3. Вызов `cancelAgent(sessionID:actorTag: .mainAgent)` каскадно отменяет ход `[MA]` и все активные саб-агенты данной сессии.
nonisolated public final class AgentTurnCancellationRegistry: Sendable {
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

    private let entries: Mutex<[TurnKey: ActiveTurnEntry]>

    public init() {
        self.entries = Mutex([:])
    }

    // MARK: - Регистрация и снятие дескрипторов активных ходов

    /// Регистрирует активный ход агента и возвращает уникальный токен регистрации.
    @discardableResult
    public func registerTurn(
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
    public func unregisterTurn(
        sessionID: UUID,
        actorTag: AgentActorTag,
        tokenID: UUID
    ) {
        let key = TurnKey(sessionID: sessionID, actorTag: actorTag)
        let pendingWaiters: [CheckedContinuation<Void, Never>] = entries.withLock { map in
            guard let existing = map[key], existing.tokenID == tokenID else {
                return []
            }
            map.removeValue(forKey: key)
            return Array(existing.waiters.values)
        }
        for waiter in pendingWaiters {
            waiter.resume()
        }
    }

    /// Проверяет, был ли данный ход явно отменён через реестр.
    public func isTurnCancelled(
        sessionID: UUID,
        actorTag: AgentActorTag,
        tokenID: UUID? = nil
    ) -> Bool {
        let key = TurnKey(sessionID: sessionID, actorTag: actorTag)
        return entries.withLock { map in
            guard let entry = map[key] else { return false }
            if let tokenID, entry.tokenID != tokenID {
                return false
            }
            return entry.isCancelled
        }
    }

    /// Проверяет, была ли отмена саб-агента вызвана каскадной остановкой родительского `[MA]`.
    public func wasCascadedFromMain(
        sessionID: UUID,
        actorTag: AgentActorTag,
        tokenID: UUID
    ) -> Bool {
        let key = TurnKey(sessionID: sessionID, actorTag: actorTag)
        let mainKey = TurnKey(sessionID: sessionID, actorTag: .mainAgent)
        return entries.withLock { map in
            if map[mainKey]?.isCancelled == true {
                return true
            }
            guard let entry = map[key], entry.tokenID == tokenID else {
                return false
            }
            return entry.cascadedFromMain
        }
    }

    /// Возвращает множество всех активно выполняющихся агентов указанной сессии (`AC-3`).
    public func activeAgents(in sessionID: UUID) -> Set<AgentActorTag> {
        entries.withLock { map in
            var result = Set<AgentActorTag>()
            for (key, entry) in map where key.sessionID == sessionID && !entry.isCancelled {
                result.insert(key.actorTag)
            }
            return result
        }
    }

    // MARK: - Гранулярная и каскадная отмена (AC-3)

    /// Отменяет активный ход указанного агента (`Stop`):
    /// - для `.mainAgent` каскадно останавливает `[MA]` и все активные саб-агенты сессии;
    /// - для `.subAgent(k)` точечно останавливает только `SA-k`, не затрагивая `[MA]` и соседние саб-агенты.
    public func cancelAgent(sessionID: UUID, actorTag: AgentActorTag) {
        let actionsAndWaiters: [(action: @Sendable () -> Void, waiters: [CheckedContinuation<Void, Never>])] = entries.withLock { map in
            var collected: [(@Sendable () -> Void, [CheckedContinuation<Void, Never>])] = []
            if actorTag == .mainAgent {
                for (key, var entry) in map where key.sessionID == sessionID {
                    guard !entry.isCancelled else { continue }
                    entry.isCancelled = true
                    entry.cascadedFromMain = true
                    let waiters = Array(entry.waiters.values)
                    entry.waiters.removeAll()
                    map[key] = entry
                    collected.append((entry.cancelAction, waiters))
                }
            } else {
                let targetKey = TurnKey(sessionID: sessionID, actorTag: actorTag)
                if var entry = map[targetKey], !entry.isCancelled {
                    entry.isCancelled = true
                    let waiters = Array(entry.waiters.values)
                    entry.waiters.removeAll()
                    map[targetKey] = entry
                    collected.append((entry.cancelAction, waiters))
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

    /// Отменяет все активные задачи указанной сессии (при переключении/удалении чата или `shutdown`).
    public func cancelSession(_ sessionID: UUID) {
        cancelAgent(sessionID: sessionID, actorTag: .mainAgent)
        let remaining: [(action: @Sendable () -> Void, waiters: [CheckedContinuation<Void, Never>])] = entries.withLock { map in
            var collected: [(action: @Sendable () -> Void, waiters: [CheckedContinuation<Void, Never>])] = []
            for (key, entry) in map where key.sessionID == sessionID {
                collected.append((action: entry.cancelAction, waiters: Array(entry.waiters.values)))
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

    // MARK: - Мост изолированного запуска саб-агента с мгновенным прерыванием (Structured Bridge)

    /// Ожидает сигнала отмены конкретного токена хода или отмены текущей структурированной задачи.
    public func waitForCancellation(
        sessionID: UUID,
        actorTag: AgentActorTag,
        tokenID: UUID
    ) async {
        let waiterID = UUID()
        let key = TurnKey(sessionID: sessionID, actorTag: actorTag)
        let taskCancelled = Mutex(false)

        await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                let resumeImmediately: Bool = entries.withLock { map in
                    let isAlreadyCancelled = taskCancelled.withLock { $0 }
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

    /// Запускает изолированную задачу хода агента (`[MA]` или `[SA-N]`) с мостом отмены и мгновенным разблокированием при `Stop` (`AC-3`).
    public func runInterruptibleTurn<T: Sendable>(
        sessionID: UUID,
        actorTag: AgentActorTag,
        operation: @escaping @Sendable () async -> T,
        onCancelledFallback: @Sendable () async -> T
    ) async -> (value: T, wasCancelled: Bool, wasCascadedFromMain: Bool) {
        let innerTask = Task<T, Never> {
            await operation()
        }
        let tokenID = registerTurn(sessionID: sessionID, actorTag: actorTag) {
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

        let cancelledFlag = isTurnCancelled(sessionID: sessionID, actorTag: actorTag, tokenID: tokenID) || Task.isCancelled
        let cascadedFlag = wasCascadedFromMain(sessionID: sessionID, actorTag: actorTag, tokenID: tokenID) || Task.isCancelled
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

    /// Псевдоним для запуска изолированного хода саб-агента (`100% DRY`).
    public func runInterruptibleSubagentTurn<T: Sendable>(
        sessionID: UUID,
        actorTag: AgentActorTag,
        operation: @escaping @Sendable () async -> T,
        onCancelledFallback: @Sendable () async -> T
    ) async -> (value: T, wasCancelled: Bool, wasCascadedFromMain: Bool) {
        await runInterruptibleTurn(
            sessionID: sessionID,
            actorTag: actorTag,
            operation: operation,
            onCancelledFallback: onCancelledFallback
        )
    }
}
