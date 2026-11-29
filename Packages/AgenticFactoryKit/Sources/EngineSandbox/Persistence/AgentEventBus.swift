// ABOUTME: EngineSandbox/Persistence/AgentEventBus.swift
// ROLE: Потокобезопасная неизолированная шина событий рантайма поверх MutexBox с кольцевым буфером AsyncStream и CQRS-индексаторами.
// BOUNDARIES: Запрещены NSLock, привязка к @MainActor и файловый I/O.
// CONTEXT: Неизолированная шина событий и эфемерных потоков телеметрии/пульсов в EngineSandbox.

package import Domain
package import Foundation
import CommonFoundation

/// Потокобезопасная шина событий сессии агента поверх `CommonFoundation.MutexBox` с двухканальной доставкой
/// (надёжный control-канал для событий сессии/аудита и ограниченный delta-канал для токенов стриминга).
package final class AgentEventBus: Sendable {
    private enum BufferCompactionTokens {
        static let headThreshold: Int = 64
    }

    private struct SequencedDomainEvent: Sendable {
        let sequence: UInt64
        let event: RuntimeDomainEvent
    }

    private struct SubscriberQueueState: Sendable {
        var controlEvents: [SequencedDomainEvent] = []
        var deltaEvents: [SequencedDomainEvent] = []
        var controlHead: Int = 0
        var deltaHead: Int = 0
        var waiter: CheckedContinuation<Void, Never>?
        var isTerminated: Bool = false

        var hasPendingEvents: Bool {
            controlHead < controlEvents.count || deltaHead < deltaEvents.count
        }

        mutating func enqueue(
            _ item: SequencedDomainEvent,
            isChunkDelta: Bool,
            deltaCapacity: Int
        ) -> CheckedContinuation<Void, Never>? {
            guard !isTerminated else { return nil }
            if isChunkDelta {
                let effectiveCapacity = max(1, deltaCapacity)
                let pendingDeltas = deltaEvents.count - deltaHead
                if pendingDeltas >= effectiveCapacity {
                    deltaHead += (pendingDeltas - effectiveCapacity + 1)
                    if deltaHead > BufferCompactionTokens.headThreshold, deltaHead * 2 >= deltaEvents.count {
                        deltaEvents.removeFirst(deltaHead)
                        deltaHead = 0
                    }
                }
                deltaEvents.append(item)
            } else {
                controlEvents.append(item)
            }
            let pendingWaiter = waiter
            waiter = nil
            return pendingWaiter
        }

        mutating func popNextEvent() -> RuntimeDomainEvent? {
            let hasControl = controlHead < controlEvents.count
            let hasDelta = deltaHead < deltaEvents.count
            switch (hasControl, hasDelta) {
            case (false, false):
                return nil
            case (true, false):
                return popControl()
            case (false, true):
                return popDelta()
            case (true, true):
                if controlEvents[controlHead].sequence <= deltaEvents[deltaHead].sequence {
                    return popControl()
                }
                return popDelta()
            }
        }

        mutating func terminate() -> CheckedContinuation<Void, Never>? {
            isTerminated = true
            let pendingWaiter = waiter
            waiter = nil
            return pendingWaiter
        }

        private mutating func popControl() -> RuntimeDomainEvent {
            let event = controlEvents[controlHead].event
            controlHead += 1
            if controlHead == controlEvents.count {
                controlEvents.removeAll(keepingCapacity: controlEvents.count <= BufferCompactionTokens.headThreshold)
                controlHead = 0
            } else if controlHead > BufferCompactionTokens.headThreshold, controlHead * 2 >= controlEvents.count {
                controlEvents.removeFirst(controlHead)
                controlHead = 0
            }
            return event
        }

        private mutating func popDelta() -> RuntimeDomainEvent {
            let event = deltaEvents[deltaHead].event
            deltaHead += 1
            if deltaHead == deltaEvents.count {
                deltaEvents.removeAll(keepingCapacity: deltaEvents.count <= BufferCompactionTokens.headThreshold)
                deltaHead = 0
            } else if deltaHead > BufferCompactionTokens.headThreshold, deltaHead * 2 >= deltaEvents.count {
                deltaEvents.removeFirst(deltaHead)
                deltaHead = 0
            }
            return event
        }
    }

    private final class DualChannelDomainSubscriber: Sendable {
        let deltaCapacity: Int
        private let queue = MutexBox(SubscriberQueueState())

        init(deltaCapacity: Int) {
            self.deltaCapacity = deltaCapacity
        }

        func enqueue(_ item: SequencedDomainEvent, isChunkDelta: Bool) -> CheckedContinuation<Void, Never>? {
            queue.withLock { $0.enqueue(item, isChunkDelta: isChunkDelta, deltaCapacity: deltaCapacity) }
        }

        func terminate() {
            let waiter = queue.withLock { $0.terminate() }
            waiter?.resume()
        }

        func nextEvent() async -> RuntimeDomainEvent? {
            while true {
                enum PollResult {
                    case event(RuntimeDomainEvent)
                    case terminated
                    case empty
                }
                let polled = queue.withLock { state -> PollResult in
                    if state.isTerminated {
                        return .terminated
                    }
                    if let next = state.popNextEvent() {
                        return .event(next)
                    }
                    return .empty
                }
                switch polled {
                case let .event(event):
                    return event
                case .terminated:
                    return nil
                case .empty:
                    if Task.isCancelled {
                        terminate()
                        return nil
                    }
                    await waitForSignal()
                }
            }
        }

        private func waitForSignal() async {
            await withTaskCancellationHandler {
                await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                    let shouldResumeNow = queue.withLock { state -> Bool in
                        if state.isTerminated || Task.isCancelled || state.hasPendingEvents {
                            return true
                        }
                        state.waiter = continuation
                        return false
                    }
                    if shouldResumeNow {
                        continuation.resume()
                    }
                }
            } onCancel: {
                terminate()
            }
        }
    }

    private struct State: Sendable {
        var nextSequence: UInt64 = 0
        var continuations: [UUID: AsyncStream<AgentSessionEvent>.Continuation] = [:]
        var rateLimitContinuations: [UUID: AsyncStream<LLMProviderRateLimitSnapshot>.Continuation] = [:]
        var domainSubscribers: [UUID: DualChannelDomainSubscriber] = [:]
        var knowledgeBaseSinks: [String: KnowledgeBaseIndexingSink] = [:]
    }

    private let state = MutexBox(State())

    package init() {}

    /// Количество активных потоковых подписчиков `AsyncStream`.
    package var activeSubscriberCount: Int {
        state.read { $0.continuations.count }
    }

    /// Упорядоченный список идентификаторов зарегистрированных `CQRS`-индексаторов базы знаний.
    package var registeredSinkIDs: [String] {
        state.read { Array($0.knowledgeBaseSinks.keys).sorted() }
    }

    /// Создаёт поток событий с кольцевым буфером `SandboxTokens.eventBusBufferCapacity` и автоочисткой при завершении.
    package func subscribe() -> AsyncStream<AgentSessionEvent> {
        let subscriberID = UUID()
        return AsyncStream(
            bufferingPolicy: .bufferingNewest(SandboxTokens.eventBusBufferCapacity)
        ) { continuation in
            state.withLock { mutableState in
                mutableState.continuations[subscriberID] = continuation
            }
            continuation.onTermination = { [weak self] _ in
                self?.removeSubscriber(id: subscriberID)
            }
        }
    }

    package func registerKnowledgeBaseSink(_ sink: KnowledgeBaseIndexingSink) {
        state.withLock { mutableState in
            mutableState.knowledgeBaseSinks[sink.id] = sink
        }
    }

    package func unregisterKnowledgeBaseSink(id: String) {
        state.withLock { mutableState in
            _ = mutableState.knowledgeBaseSinks.removeValue(forKey: id)
        }
    }

    /// Синхронно отправляет событие во все активные `AsyncStream`-подписки и затем уведомляет
    /// `KnowledgeBaseIndexingSink`.
    package func publish(_ event: AgentSessionEvent) async {
        let domainEvent = RuntimeDomainEvent.sessionEvent(event)
        let (sinksSnapshot, waiters) = state.withLock { currentState -> (
            [KnowledgeBaseIndexingSink],
            [CheckedContinuation<Void, Never>]
        ) in
            for continuation in currentState.continuations.values {
                continuation.yield(event)
            }
            let waiters = enqueueDomainEventLocked(domainEvent, into: &currentState)
            return (Array(currentState.knowledgeBaseSinks.values), waiters)
        }
        for waiter in waiters {
            waiter.resume()
        }

        for sink in sinksSnapshot {
            await sink.onEvent(event)
        }
    }

    /// Публикует эфемерный импульс обращения к узлу графа в единый поток доменных событий.
    package func publishContextQueryPulse(_ pulse: ContextGraphQueryPulseEvent) {
        publishDomainEvent(.contextQueryPulse(pulse))
    }

    /// Создаёт поток эфемерных снимков rate-limit квот моделей без записи в JSONL.
    package func subscribeModelRateLimits() -> AsyncStream<LLMProviderRateLimitSnapshot> {
        let subscriberID = UUID()
        return AsyncStream(
            bufferingPolicy: .bufferingNewest(SandboxTokens.eventBusBufferCapacity)
        ) { continuation in
            state.withLock { mutableState in
                mutableState.rateLimitContinuations[subscriberID] = continuation
            }
            continuation.onTermination = { [weak self] _ in
                self?.removeRateLimitSubscriber(id: subscriberID)
            }
        }
    }

    /// Публикует эфемерный снимок rate-limit квоты модели всем активным подписчикам UI.
    package func publishModelRateLimit(_ snapshot: LLMProviderRateLimitSnapshot) {
        let domainEvent = RuntimeDomainEvent.modelRateLimit(snapshot)
        let waiters = state.withLock { currentState -> [CheckedContinuation<Void, Never>] in
            for continuation in currentState.rateLimitContinuations.values {
                continuation.yield(snapshot)
            }
            return enqueueDomainEventLocked(domainEvent, into: &currentState)
        }
        for waiter in waiters {
            waiter.resume()
        }
    }

    /// Создаёт двухканальный хронологически упорядоченный поток доменных событий:
    /// критические события (`.sessionEvent`, `.securityAudit`, фазы, шаги) никогда не вытесняются потоком токенов
    /// `.chunkEmitted`, чей буфер ограничен `deltaBufferCapacity`.
    package func subscribeDomainEvents(
        deltaBufferCapacity: Int = SandboxTokens.eventBusBufferCapacity
    ) -> AsyncStream<RuntimeDomainEvent> {
        let subscriberID = UUID()
        let subscriber = DualChannelDomainSubscriber(deltaCapacity: deltaBufferCapacity)
        state.withLock { mutableState in
            mutableState.domainSubscribers[subscriberID] = subscriber
        }
        return AsyncStream(
            unfolding: {
                await subscriber.nextEvent()
            },
            onCancel: { [weak self] in
                subscriber.terminate()
                self?.removeDomainEventSubscriber(id: subscriberID)
            }
        )
    }

    /// Публикует унифицированное доменное событие рантайма всем активным подписчикам.
    package func publishDomainEvent(_ event: RuntimeDomainEvent) {
        let waiters = state.withLock { currentState in
            enqueueDomainEventLocked(event, into: &currentState)
        }
        for waiter in waiters {
            waiter.resume()
        }
    }

    /// Публикует живую дельту исполнения хода агента в единый поток доменных событий.
    package func publishTurnDelta(sessionID: UUID, delta: TurnLiveDeltaEvent) {
        publishDomainEvent(.turnDelta(sessionID: sessionID, delta: delta))
    }

    /// Публикует событие аудита безопасности в единый поток доменных событий.
    package func publishSecurityAudit(_ event: SecurityAuditEvent) {
        publishDomainEvent(.securityAudit(event))
    }

    private func enqueueDomainEventLocked(
        _ event: RuntimeDomainEvent,
        into currentState: inout State
    ) -> [CheckedContinuation<Void, Never>] {
        currentState.nextSequence &+= 1
        let sequenced = SequencedDomainEvent(sequence: currentState.nextSequence, event: event)
        let isChunkDelta = if case .turnDelta(_, .chunkEmitted) = event {
            true
        } else {
            false
        }
        var waiters: [CheckedContinuation<Void, Never>] = []
        for subscriber in currentState.domainSubscribers.values {
            if let waiter = subscriber.enqueue(sequenced, isChunkDelta: isChunkDelta) {
                waiters.append(waiter)
            }
        }
        return waiters
    }

    private func removeSubscriber(id: UUID) {
        state.withLock { mutableState in
            _ = mutableState.continuations.removeValue(forKey: id)
        }
    }

    private func removeRateLimitSubscriber(id: UUID) {
        state.withLock { mutableState in
            _ = mutableState.rateLimitContinuations.removeValue(forKey: id)
        }
    }

    private func removeDomainEventSubscriber(id: UUID) {
        let removed = state.withLock { mutableState in
            mutableState.domainSubscribers.removeValue(forKey: id)
        }
        removed?.terminate()
    }
}
