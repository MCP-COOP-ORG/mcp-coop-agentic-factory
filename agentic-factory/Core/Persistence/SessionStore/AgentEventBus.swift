//
//  AgentEventBus.swift
//  MCP Coop: Agentic Factory
//  Core/Persistence/SessionStore
//  Потокобезопасная неизолированная шина событий рантайма на базе Synchronization.Mutex с поддержкой кольцевого буфера AsyncStream и фоновых CQRS-индексаторов личной базы знаний (AC-8, AC-10 / Swift 6 Strict Concurrency / Sendable / Zero Magic)
//

import Foundation
import Synchronization

/// Потокобезопасная шина событий сессии агента (`AC-8`, `AC-10`).
/// Защищает реестр активных `AsyncStream`-подписчиков UI/Инспектора и фоновых `KnowledgeBaseIndexingSink`
/// через примитив `Synchronization.Mutex` без использования устаревшего `NSLock` и без привязки к `@MainActor`.
nonisolated public final class AgentEventBus: Sendable {
    // MARK: - Внутреннее состояние под защитой Mutex

    nonisolated private struct State: Sendable {
        var continuations: [UUID: AsyncStream<AgentSessionEvent>.Continuation] = [:]
        var knowledgeBaseSinks: [String: KnowledgeBaseIndexingSink] = [:]
    }

    private let state = Mutex(State())

    // MARK: - Инициализация

    public init() {}

    // MARK: - Диагностические метрики подписчиков

    /// Количество активных потоковых подписчиков `AsyncStream`.
    public var activeSubscriberCount: Int {
        state.withLock { $0.continuations.count }
    }

    /// Упорядоченный список идентификаторов зарегистрированных `CQRS`-индексаторов базы знаний (`AC-8`).
    public var registeredSinkIDs: [String] {
        state.withLock { Array($0.knowledgeBaseSinks.keys).sorted() }
    }

    // MARK: - Подписка на поток событий (UI / Inspector Telemetry)

    /// Создаёт новый поток событий с кольцевым буфером `SandboxTokens.eventBusBufferCapacity`
    /// и автоматической очисткой `continuation` при отмене или завершении задачи-подписчика.
    public func subscribe() -> AsyncStream<AgentSessionEvent> {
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

    // MARK: - Регистрация CQRS-индексаторов личной базы знаний (AC-8)

    /// Регистрирует или обновляет подписчика индексации персональной базы знаний (`SQLite FTS5 / Vector / Graph DB`).
    public func registerKnowledgeBaseSink(_ sink: KnowledgeBaseIndexingSink) {
        state.withLock { mutableState in
            mutableState.knowledgeBaseSinks[sink.id] = sink
        }
    }

    /// Удаляет подписчика индексации базы знаний по его идентификатору.
    public func unregisterKnowledgeBaseSink(id: String) {
        state.withLock { mutableState in
            _ = mutableState.knowledgeBaseSinks.removeValue(forKey: id)
        }
    }

    // MARK: - Публикация события

    /// Синхронно доставляет событие во все активные `AsyncStream`-подписки под снимком мьютекса
    /// и затем асинхронно уведомляет все зарегистрированные `KnowledgeBaseIndexingSink` (`AC-8`).
    public func publish(_ event: AgentSessionEvent) async {
        let sinksSnapshot = state.withLock { currentState -> [KnowledgeBaseIndexingSink] in
            for continuation in currentState.continuations.values {
                continuation.yield(event)
            }
            return Array(currentState.knowledgeBaseSinks.values)
        }

        for sink in sinksSnapshot {
            await sink.onEvent(event)
        }
    }

    // MARK: - Приватные помощники

    private func removeSubscriber(id: UUID) {
        state.withLock { mutableState in
            _ = mutableState.continuations.removeValue(forKey: id)
        }
    }
}
