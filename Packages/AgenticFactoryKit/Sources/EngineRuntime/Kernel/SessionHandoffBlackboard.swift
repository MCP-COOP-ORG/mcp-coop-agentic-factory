// ABOUTME: EngineRuntime/Kernel/SessionHandoffBlackboard.swift
// ROLE: Split-plane доска хэндоффов (#H-N) с горячей RAM-плоскостью на MutexBox и асинхронным персистом в JSONLHandoffLedgerStore.
// BOUNDARIES: Nonisolated Sendable-класс; запрещены actor-hop на горячих чтениях/записях и зависимости от UI/SwiftUI.
// CONTEXT: Центральное хранилище конвертов HandoffEnvelope (#H-N) для AgentKernel, SessionCatalogService и Undo-отката.

package import Domain
package import EngineSandbox
package import Foundation
import CommonFoundation

/// Входные параметры публикации нового конверта хэндоффа на доску `SessionHandoffBlackboard`.
package struct HandoffPublishRequest: Sendable, Equatable {
    package let sessionID: UUID
    package let authorAgentID: AgentInstanceID
    package let authorRoleSlug: String
    package let recipientAgentID: AgentInstanceID?
    package let status: HandoffOutcomeStatus
    package let headline: String
    package let summary: String
    package let exactAnchors: [HandoffExactAnchor]
    package let openRisks: [String]
    package let modifiedRelativePaths: [String]
    package let turnSequence: Int
    package let createdAt: Date

    package init(
        sessionID: UUID,
        authorAgentID: AgentInstanceID,
        authorRoleSlug: String? = nil,
        recipientAgentID: AgentInstanceID? = nil,
        status: HandoffOutcomeStatus = .completed,
        headline: String,
        summary: String,
        exactAnchors: [HandoffExactAnchor] = [],
        openRisks: [String] = [],
        modifiedRelativePaths: [String] = [],
        turnSequence: Int = 0,
        createdAt: Date = Date()
    ) {
        self.sessionID = sessionID
        self.authorAgentID = authorAgentID
        self.authorRoleSlug = authorRoleSlug ?? authorAgentID.roleSlug
        self.recipientAgentID = recipientAgentID
        self.status = status
        self.headline = headline
        self.summary = summary
        self.exactAnchors = exactAnchors
        self.openRisks = openRisks
        self.modifiedRelativePaths = modifiedRelativePaths
        self.turnSequence = max(0, turnSequence)
        self.createdAt = createdAt
    }
}

/// Потокобезопасная split-plane доска хэндоффов (`#H-1`, `#H-2`, ...) с нулевым дисковым I/O на горячих чтениях.
package final class SessionHandoffBlackboard: Sendable {
    private struct SessionLedgerState: Sendable {
        var nextSequenceNumber: Int = HandoffID.minSequenceNumber
        var recordsByID: [HandoffID: HandoffLedgerRecord] = [:]
        var orderedIDs: [HandoffID] = []

        mutating func recalculateNextSequence() {
            let maxExisting = orderedIDs.map(\.sequenceNumber).max() ?? 0
            nextSequenceNumber = max(HandoffID.minSequenceNumber, maxExisting + 1)
        }
    }

    private let sessionsState = MutexBox<[UUID: SessionLedgerState]>([:])
    package let ledgerStore: JSONLHandoffLedgerStore

    package init(ledgerStore: JSONLHandoffLedgerStore = JSONLHandoffLedgerStore()) {
        self.ledgerStore = ledgerStore
    }

    // MARK: - Горячий синхронный путь RAM (0 actor-hop, 0 disk I/O)

    /// Атомарно выделяет монотонный `HandoffID` (`#H-N`) и регистрирует конверт в RAM-плоскости сессии.
    @discardableResult
    package func publish(_ request: HandoffPublishRequest) -> HandoffEnvelope {
        sessionsState.withLock { map in
            var ledger = map[request.sessionID] ?? SessionLedgerState()
            let handoffID = HandoffID(sequenceNumber: ledger.nextSequenceNumber)
            ledger.nextSequenceNumber += 1

            let envelope = HandoffEnvelope(
                id: handoffID,
                sessionID: request.sessionID,
                authorAgentID: request.authorAgentID,
                authorRoleSlug: request.authorRoleSlug,
                recipientAgentID: request.recipientAgentID,
                status: request.status,
                headline: request.headline,
                summary: request.summary,
                bodyBlobReference: nil,
                exactAnchors: request.exactAnchors,
                openRisks: request.openRisks,
                modifiedRelativePaths: request.modifiedRelativePaths,
                createdAt: request.createdAt
            )
            ledger.recordsByID[handoffID] = HandoffLedgerRecord(
                turnSequence: request.turnSequence,
                envelope: envelope
            )
            ledger.orderedIDs.append(handoffID)
            map[request.sessionID] = ledger
            return envelope
        }
    }

    /// Синхронно возвращает конверт из RAM по `handoffID` без обращения к диску.
    package func envelope(sessionID: UUID, handoffID: HandoffID) -> HandoffEnvelope? {
        sessionsState.read { map in
            map[sessionID]?.recordsByID[handoffID]?.envelope
        }
    }

    /// Синхронно возвращает запрошенные конверты в порядке `handoffIDs` без обращения к диску.
    package func envelopes(sessionID: UUID, handoffIDs: [HandoffID]) -> [HandoffEnvelope] {
        sessionsState.read { map in
            guard let ledger = map[sessionID] else {
                return []
            }
            return handoffIDs.compactMap { ledger.recordsByID[$0]?.envelope }
        }
    }

    /// Синхронно возвращает все конверты сессии в порядке их публикации (`#H-1`, `#H-2`, ...).
    package func allEnvelopes(sessionID: UUID) -> [HandoffEnvelope] {
        sessionsState.read { map in
            guard let ledger = map[sessionID] else {
                return []
            }
            return ledger.orderedIDs.compactMap { ledger.recordsByID[$0]?.envelope }
        }
    }

    /// Синхронно строит лёгкие UI-проекции чипов `HandoffChipProjection` из RAM-плоскости.
    package func chipProjections(sessionID: UUID) -> [HandoffChipProjection] {
        allEnvelopes(sessionID: sessionID).map { $0.makeChipProjection() }
    }

    /// Проверяет, загружена ли сессия в RAM-плоскости доски.
    package func isSessionLoaded(_ sessionID: UUID) -> Bool {
        sessionsState.read { map in
            map[sessionID] != nil
        }
    }

    /// Детерминированно гидратирует RAM-плоскость сессии массивом записей `HandoffLedgerRecord`.
    package func hydrate(sessionID: UUID, records: [HandoffLedgerRecord]) {
        sessionsState.withLock { map in
            var ledger = SessionLedgerState()
            for record in records {
                let id = record.envelope.id
                if ledger.recordsByID[id] == nil {
                    ledger.orderedIDs.append(id)
                }
                ledger.recordsByID[id] = record
            }
            ledger.recalculateNextSequence()
            map[sessionID] = ledger
        }
    }

    /// Детерминированно гидратирует RAM-плоскость сессии массивом конвертов `HandoffEnvelope`.
    package func hydrate(sessionID: UUID, envelopes: [HandoffEnvelope]) {
        let records = envelopes.map { HandoffLedgerRecord(turnSequence: 0, envelope: $0) }
        hydrate(sessionID: sessionID, records: records)
    }

    /// Выгружает сессию из RAM-плоскости при LRU-эвикшене без удаления дискового `handoffs.jsonl`.
    package func evictSession(_ sessionID: UUID) {
        sessionsState.withLock { map in
            _ = map.removeValue(forKey: sessionID)
        }
    }

    /// Полностью очищает RAM-плоскость всех сессий при завершении работы ядра (`shutdown`).
    package func evictAll() {
        sessionsState.withLock { map in
            map.removeAll()
        }
    }

    // MARK: - Асинхронный мост персистентности (JSONL + Blob Offload + Replay + Undo)

    /// Публикует конверт в RAM с мгновенным выделением `#H-N` и дописывает его в `handoffs.jsonl`.
    @discardableResult
    package func publishAndPersist(_ request: HandoffPublishRequest) async throws -> HandoffEnvelope {
        let hotEnvelope = publish(request)
        let persisted: HandoffEnvelope
        do {
            persisted = try await ledgerStore.appendEnvelope(
                hotEnvelope,
                turnSequence: request.turnSequence
            )
        } catch {
            removeRAMEntry(sessionID: request.sessionID, handoffID: hotEnvelope.id)
            throw error
        }

        if let blobReference = persisted.bodyBlobReference {
            sessionsState.withLock { map in
                guard var ledger = map[request.sessionID],
                      let existing = ledger.recordsByID[hotEnvelope.id] else {
                    return
                }
                let updatedEnvelope = HandoffEnvelope(
                    id: existing.envelope.id,
                    sessionID: existing.envelope.sessionID,
                    authorAgentID: existing.envelope.authorAgentID,
                    authorRoleSlug: existing.envelope.authorRoleSlug,
                    recipientAgentID: existing.envelope.recipientAgentID,
                    status: existing.envelope.status,
                    headline: existing.envelope.headline,
                    summary: existing.envelope.summary,
                    bodyBlobReference: blobReference,
                    exactAnchors: existing.envelope.exactAnchors,
                    openRisks: existing.envelope.openRisks,
                    modifiedRelativePaths: existing.envelope.modifiedRelativePaths,
                    createdAt: existing.envelope.createdAt
                )
                ledger.recordsByID[hotEnvelope.id] = HandoffLedgerRecord(
                    turnSequence: existing.turnSequence,
                    envelope: updatedEnvelope
                )
                map[request.sessionID] = ledger
            }
        }
        return envelope(sessionID: request.sessionID, handoffID: hotEnvelope.id) ?? persisted
    }

    /// Детерминированно восстанавливает RAM-плоскость сессии из дискового `handoffs.jsonl`.
    @discardableResult
    package func replaySession(_ sessionID: UUID) async throws -> [HandoffEnvelope] {
        let records = try await ledgerStore.loadRecords(sessionID: sessionID)
        hydrate(sessionID: sessionID, records: records)
        return records.map(\.envelope)
    }

    /// Возвращает полный конверт: из RAM без диска для горячих/инлайн записей или гидратируя блоб `SHA-256`.
    package func loadFullEnvelope(
        sessionID: UUID,
        handoffID: HandoffID
    ) async throws -> HandoffEnvelope? {
        if let cached = envelope(sessionID: sessionID, handoffID: handoffID) {
            if let blobReference = cached.bodyBlobReference,
               cached.summary.utf8.count < blobReference.byteCount {
                return try await ledgerStore.loadFullEnvelope(sessionID: sessionID, handoffID: handoffID)
            }
            return cached
        }
        return try await ledgerStore.loadFullEnvelope(sessionID: sessionID, handoffID: handoffID)
    }

    /// Усекает хэндоффы с `turnSequence > maxRetainedTurnSequence` синхронно в RAM и атомарно в `handoffs.jsonl`.
    @discardableResult
    package func truncate(
        sessionID: UUID,
        afterTurnSequence maxRetainedTurnSequence: Int
    ) async throws -> [HandoffEnvelope] {
        let clampedLimit = max(0, maxRetainedTurnSequence)
        let ramRemoved = sessionsState.withLock { map -> [HandoffEnvelope] in
            guard var ledger = map[sessionID] else {
                return []
            }
            var retainedIDs: [HandoffID] = []
            var removedEnvelopes: [HandoffEnvelope] = []
            for id in ledger.orderedIDs {
                guard let record = ledger.recordsByID[id] else { continue }
                if record.turnSequence <= clampedLimit {
                    retainedIDs.append(id)
                } else {
                    removedEnvelopes.append(record.envelope)
                    ledger.recordsByID.removeValue(forKey: id)
                }
            }
            ledger.orderedIDs = retainedIDs
            ledger.recalculateNextSequence()
            map[sessionID] = ledger
            return removedEnvelopes
        }
        let diskRemoved = try await ledgerStore.truncateEnvelopes(
            sessionID: sessionID,
            afterTurnSequence: clampedLimit
        )
        return diskRemoved.isEmpty ? ramRemoved : diskRemoved
    }

    /// Усекает указанные `HandoffID` синхронно в RAM и атомарно в `handoffs.jsonl` при откате `Undo`.
    @discardableResult
    package func truncate(
        sessionID: UUID,
        removingHandoffIDs: Set<HandoffID>
    ) async throws -> [HandoffEnvelope] {
        guard !removingHandoffIDs.isEmpty else {
            return []
        }
        let ramRemoved = sessionsState.withLock { map -> [HandoffEnvelope] in
            guard var ledger = map[sessionID] else {
                return []
            }
            var retainedIDs: [HandoffID] = []
            var removedEnvelopes: [HandoffEnvelope] = []
            for id in ledger.orderedIDs {
                guard let record = ledger.recordsByID[id] else { continue }
                if removingHandoffIDs.contains(id) {
                    removedEnvelopes.append(record.envelope)
                    ledger.recordsByID.removeValue(forKey: id)
                } else {
                    retainedIDs.append(id)
                }
            }
            ledger.orderedIDs = retainedIDs
            ledger.recalculateNextSequence()
            map[sessionID] = ledger
            return removedEnvelopes
        }
        let diskRemoved = try await ledgerStore.truncateEnvelopes(
            sessionID: sessionID,
            removingHandoffIDs: removingHandoffIDs
        )
        return diskRemoved.isEmpty ? ramRemoved : diskRemoved
    }

    // MARK: - Приватные помощники

    private func removeRAMEntry(sessionID: UUID, handoffID: HandoffID) {
        sessionsState.withLock { map in
            guard var ledger = map[sessionID] else {
                return
            }
            ledger.recordsByID.removeValue(forKey: handoffID)
            ledger.orderedIDs.removeAll { $0 == handoffID }
            ledger.recalculateNextSequence()
            map[sessionID] = ledger
        }
    }
}
