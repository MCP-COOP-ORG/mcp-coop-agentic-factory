// ABOUTME: EngineSandbox/Persistence/AgentEventBus.swift
// ROLE: Потокобезопасная неизолированная шина событий рантайма поверх MutexBox с кольцевым буфером AsyncStream и CQRS-индексаторами.
// BOUNDARIES: Запрещены NSLock, привязка к @MainActor и файловый I/O.
// CONTEXT: Неизолированная шина событий и эфемерных потоков телеметрии/пульсов в EngineSandbox.

package import Domain
package import Foundation
import CommonFoundation

/// Потокобезопасная шина событий сессии агента поверх `CommonFoundation.MutexBox`.
package final class AgentEventBus: Sendable {
    private struct State: Sendable {
        var continuations: [UUID: AsyncStream<AgentSessionEvent>.Continuation] = [:]
        var rateLimitContinuations: [UUID: AsyncStream<LLMProviderRateLimitSnapshot>.Continuation] = [:]
        var domainEventContinuations: [UUID: AsyncStream<RuntimeDomainEvent>.Continuation] = [:]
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
        let sinksSnapshot = state.read { currentState -> [KnowledgeBaseIndexingSink] in
            for continuation in currentState.continuations.values {
                continuation.yield(event)
            }
            for continuation in currentState.domainEventContinuations.values {
                continuation.yield(domainEvent)
            }
            return Array(currentState.knowledgeBaseSinks.values)
        }

        for sink in sinksSnapshot {
            await sink.onEvent(event)
        }
    }

    /// Публикует эфемерный импульс обращения к узлу графа в единый поток доменных событий.
    package func publishContextQueryPulse(_ pulse: ContextGraphQueryPulseEvent) {
        let domainEvent = RuntimeDomainEvent.contextQueryPulse(pulse)
        state.read { currentState in
            for continuation in currentState.domainEventContinuations.values {
                continuation.yield(domainEvent)
            }
        }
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
        state.read { currentState in
            for continuation in currentState.rateLimitContinuations.values {
                continuation.yield(snapshot)
            }
            for continuation in currentState.domainEventContinuations.values {
                continuation.yield(domainEvent)
            }
        }
    }

    /// Создаёт единый поток доменных событий рантайма с кольцевым буфером `SandboxTokens.eventBusBufferCapacity`.
    package func subscribeDomainEvents() -> AsyncStream<RuntimeDomainEvent> {
        let subscriberID = UUID()
        return AsyncStream(
            bufferingPolicy: .bufferingNewest(SandboxTokens.eventBusBufferCapacity)
        ) { continuation in
            state.withLock { mutableState in
                mutableState.domainEventContinuations[subscriberID] = continuation
            }
            continuation.onTermination = { [weak self] _ in
                self?.removeDomainEventSubscriber(id: subscriberID)
            }
        }
    }

    /// Публикует унифицированное доменное событие рантайма всем активным подписчикам.
    package func publishDomainEvent(_ event: RuntimeDomainEvent) {
        state.read { currentState in
            for continuation in currentState.domainEventContinuations.values {
                continuation.yield(event)
            }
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
        state.withLock { mutableState in
            _ = mutableState.domainEventContinuations.removeValue(forKey: id)
        }
    }
}
