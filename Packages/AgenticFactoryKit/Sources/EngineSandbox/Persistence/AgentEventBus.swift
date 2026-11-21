// ABOUTME: EngineSandbox/Persistence/AgentEventBus.swift
// ROLE: Потокобезопасная неизолированная шина событий рантайма поверх MutexBox с кольцевым буфером AsyncStream и CQRS-индексаторами.
// BOUNDARIES: Запрещены NSLock, привязка к @MainActor и файловый I/O.
// CONTEXT: Неизолированная шина событий и эфемерных потоков телеметрии/пульсов в EngineSandbox.

package import Domain
import CommonFoundation
import Foundation

/// Потокобезопасная шина событий сессии агента поверх `CommonFoundation.MutexBox`.
package final class AgentEventBus: Sendable {
    private struct State: Sendable {
        var continuations: [UUID: AsyncStream<AgentSessionEvent>.Continuation] = [:]
        var contextPulseContinuations: [UUID: AsyncStream<ContextGraphQueryPulseEvent>.Continuation] = [:]
        var rateLimitContinuations: [UUID: AsyncStream<LLMProviderRateLimitSnapshot>.Continuation] = [:]
        var knowledgeBaseSinks: [String: KnowledgeBaseIndexingSink] = [:]
    }

    private let state = MutexBox(State())

    package init() {}

    /// Количество активных потоковых подписчиков `AsyncStream`.
    // periphery:ignore
    package var activeSubscriberCount: Int {
        state.read { $0.continuations.count }
    }

    /// Упорядоченный список идентификаторов зарегистрированных `CQRS`-индексаторов базы знаний.
    // periphery:ignore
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

    // periphery:ignore
    package func registerKnowledgeBaseSink(_ sink: KnowledgeBaseIndexingSink) {
        state.withLock { mutableState in
            mutableState.knowledgeBaseSinks[sink.id] = sink
        }
    }

    // periphery:ignore
    package func unregisterKnowledgeBaseSink(id: String) {
        state.withLock { mutableState in
            _ = mutableState.knowledgeBaseSinks.removeValue(forKey: id)
        }
    }

    /// Синхронно отправляет событие во все активные `AsyncStream`-подписки и затем уведомляет
    /// `KnowledgeBaseIndexingSink`.
    package func publish(_ event: AgentSessionEvent) async {
        let sinksSnapshot = state.read { currentState -> [KnowledgeBaseIndexingSink] in
            for continuation in currentState.continuations.values {
                continuation.yield(event)
            }
            return Array(currentState.knowledgeBaseSinks.values)
        }

        for sink in sinksSnapshot {
            await sink.onEvent(event)
        }
    }

    /// Создаёт поток эфемерных импульсов `query_context` для живого радара карты контекста (без записи в JSONL).
    package func subscribeContextQueryPulses() -> AsyncStream<ContextGraphQueryPulseEvent> {
        let subscriberID = UUID()
        return AsyncStream(
            bufferingPolicy: .bufferingNewest(SandboxTokens.eventBusBufferCapacity)
        ) { continuation in
            state.withLock { mutableState in
                mutableState.contextPulseContinuations[subscriberID] = continuation
            }
            continuation.onTermination = { [weak self] _ in
                self?.removePulseSubscriber(id: subscriberID)
            }
        }
    }

    /// Публикует эфемерный импульс обращения к узлу графа во все активные подписчики радара.
    package func publishContextQueryPulse(_ pulse: ContextGraphQueryPulseEvent) {
        state.read { currentState in
            for continuation in currentState.contextPulseContinuations.values {
                continuation.yield(pulse)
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
        state.read { currentState in
            for continuation in currentState.rateLimitContinuations.values {
                continuation.yield(snapshot)
            }
        }
    }

    private func removeSubscriber(id: UUID) {
        state.withLock { mutableState in
            _ = mutableState.continuations.removeValue(forKey: id)
        }
    }

    private func removePulseSubscriber(id: UUID) {
        state.withLock { mutableState in
            _ = mutableState.contextPulseContinuations.removeValue(forKey: id)
        }
    }

    private func removeRateLimitSubscriber(id: UUID) {
        state.withLock { mutableState in
            _ = mutableState.rateLimitContinuations.removeValue(forKey: id)
        }
    }
}
