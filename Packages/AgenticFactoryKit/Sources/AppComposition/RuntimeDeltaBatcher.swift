// ABOUTME: AppComposition/RuntimeDeltaBatcher.swift
// ROLE: Фоновый актор коалесцинга высокочастотных текстовых дельт (.chunkEmitted) с tail-flush перед любым структурным событием.
// BOUNDARIES: Запрещены @MainActor-состояния и импорты SwiftUI/AppKit; доставляет готовые пакеты событий через @MainActor-колбэк.
// CONTEXT: Разгружает главный поток в RuntimeEventStreamBinder при быстром SSE-стриминге без потери порядка событий.

import Domain
import Foundation

/// Канал текстовой дельты для группировки буфера коалесцинга.
nonisolated enum RuntimeDeltaBatchChannel: Hashable, Sendable {
    case assistantText
}

/// Изолированный вне `@MainActor` актор батчинга потоковых дельт `TurnLiveDeltaEvent.chunkEmitted`.
actor RuntimeDeltaBatcher {
    private enum TimingTokens {
        static let defaultCoalesceMilliseconds: Int = 18
    }

    private nonisolated struct BatchKey: Hashable, Sendable {
        let sessionID: UUID
        let actorCode: String
        let channel: RuntimeDeltaBatchChannel
    }

    private nonisolated struct BufferedDelta {
        let actorTag: AgentActorTag
        var text: String
    }

    private let coalesceInterval: Duration
    private let deliverBatch: @MainActor @Sendable ([RuntimeDomainEvent]) -> Void
    private var orderedKeys: [BatchKey] = []
    private var buffersByKey: [BatchKey: BufferedDelta] = [:]
    private var flushTask: Task<Void, Never>?

    init(
        coalesceInterval: Duration = .milliseconds(TimingTokens.defaultCoalesceMilliseconds),
        deliverBatch: @escaping @MainActor @Sendable ([RuntimeDomainEvent]) -> Void
    ) {
        self.coalesceInterval = coalesceInterval
        self.deliverBatch = deliverBatch
    }

    /// Читает поток событий до завершения или отмены, гарантируя финальный tail-flush накопленных дельт.
    func run(stream: AsyncStream<RuntimeDomainEvent>) async {
        for await event in stream {
            if Task.isCancelled {
                break
            }
            await consume(event)
        }
        if !Task.isCancelled {
            await flushNow()
        }
    }

    /// Буферизует `.chunkEmitted` по ключу `(sessionID, actorTag, channel)` или немедленно сбрасывает буфер перед
    /// любым не-текстовым/структурным событием.
    func consume(_ event: RuntimeDomainEvent) async {
        if case let .turnDelta(sessionID, .chunkEmitted(actorTag, text)) = event {
            guard !text.isEmpty else { return }
            let key = BatchKey(sessionID: sessionID, actorCode: actorTag.code, channel: .assistantText)
            if buffersByKey[key] != nil {
                buffersByKey[key]?.text.append(text)
            } else {
                orderedKeys.append(key)
                buffersByKey[key] = BufferedDelta(actorTag: actorTag, text: text)
            }
            if flushTask == nil {
                scheduleFlush()
            }
            return
        }

        flushTask?.cancel()
        flushTask = nil
        var batch = drainBufferedDeltas()
        batch.append(event)
        await deliverBatch(batch)
    }

    /// Принудительно сбрасывает все накопленные дельты на `@MainActor`.
    package func flushNow() async {
        flushTask?.cancel()
        flushTask = nil
        let batch = drainBufferedDeltas()
        guard !batch.isEmpty else { return }
        await deliverBatch(batch)
    }

    /// Отменяет таймер сброса и очищает незавершённый буфер при остановке биндера.
    package func cancel() {
        flushTask?.cancel()
        flushTask = nil
        orderedKeys.removeAll()
        buffersByKey.removeAll()
    }

    private func scheduleFlush() {
        let interval = coalesceInterval
        flushTask = Task { [weak self] in
            try? await Task.sleep(for: interval)
            guard !Task.isCancelled, let self else { return }
            await self.flushNow()
        }
    }

    private func drainBufferedDeltas() -> [RuntimeDomainEvent] {
        guard !orderedKeys.isEmpty else { return [] }
        var drained: [RuntimeDomainEvent] = []
        drained.reserveCapacity(orderedKeys.count)
        for key in orderedKeys {
            guard let entry = buffersByKey.removeValue(forKey: key), !entry.text.isEmpty else { continue }
            drained.append(
                .turnDelta(
                    sessionID: key.sessionID,
                    delta: .chunkEmitted(actorTag: entry.actorTag, text: entry.text)
                )
            )
        }
        orderedKeys.removeAll(keepingCapacity: true)
        return drained
    }
}
