// ABOUTME: EngineSandbox/Persistence/JSONLHandoffLedgerStore.swift
// ROLE: Персистентное append-only хранилище хэндоффов сессии (handoffs.jsonl) с выносом тел > 32 KB в SessionBlobStore.
// BOUNDARIES: nonisolated-актор; запрещены зависимости от UI, AgentEventBus и хранение полного тела > 32 KB в JSONL.
// CONTEXT: Обеспечивает надёжную дисковую плоскость для SessionHandoffBlackboard (запись, replay, гидратация блобов и Undo).

package import Domain
package import Foundation

/// Запись журнала `handoffs.jsonl`, связывающая `HandoffEnvelope` с порядковым номером хода для отката `Undo`.
package struct HandoffLedgerRecord: Codable, Sendable, Equatable, Hashable {
    package let turnSequence: Int
    package let envelope: HandoffEnvelope

    package init(turnSequence: Int = 0, envelope: HandoffEnvelope) {
        self.turnSequence = max(0, turnSequence)
        self.envelope = envelope
    }
}

/// Акторное append-only хранилище конвертов хэндоффов (`handoffs.jsonl`, права `0o600`) с выносом блобов `> 32 KB`.
package actor JSONLHandoffLedgerStore {
    package nonisolated let sessionsRootURL: URL
    package nonisolated let blobStore: SessionBlobStore

    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    package init(
        sessionsRootURL: URL? = nil,
        blobStore: SessionBlobStore = SessionBlobStore(thresholdBytes: SandboxTokens.handoffInlineBlobThresholdBytes)
    ) {
        self.sessionsRootURL = sessionsRootURL ?? SandboxTokens.sessionsRootURL()
        self.blobStore = blobStore

        let configuredEncoder = JSONEncoder()
        configuredEncoder.outputFormatting = []
        self.encoder = configuredEncoder
        self.decoder = JSONDecoder()
    }

    package nonisolated func sessionDirectoryURL(for sessionID: UUID) -> URL {
        sessionsRootURL.appendingPathComponent(sessionID.uuidString, isDirectory: true)
    }

    package nonisolated func handoffsFileURL(for sessionID: UUID) -> URL {
        sessionDirectoryURL(for: sessionID)
            .appendingPathComponent(SandboxTokens.handoffsLedgerFileName, isDirectory: false)
    }

    // MARK: - Запись и вынос крупных тел (> 32 KB)

    /// Дописывает конверт хэндоффа в `handoffs.jsonl` с правами `0o600`, вынося `summary > 32 KB` в `SessionBlobStore`.
    @discardableResult
    package func appendEnvelope(
        _ envelope: HandoffEnvelope,
        turnSequence: Int = 0
    ) throws -> HandoffEnvelope {
        let directoryURL = try ensureSessionDirectory(for: envelope.sessionID)
        let persistedEnvelope = try offloadSummaryIfNeeded(envelope, sessionDirectoryURL: directoryURL)
        let record = HandoffLedgerRecord(turnSequence: turnSequence, envelope: persistedEnvelope)
        let fileURL = handoffsFileURL(for: envelope.sessionID)

        var encodedLine = try encoder.encode(record)
        encodedLine.append(SandboxTokens.newlineByte)

        if !FileManager.default.fileExists(atPath: fileURL.path) {
            _ = FileManager.default.createFile(
                atPath: fileURL.path,
                contents: nil,
                attributes: [.posixPermissions: SandboxTokens.ownerOnlyFilePermissions]
            )
        }

        let fileHandle = try FileHandle(forWritingTo: fileURL)
        defer { try? fileHandle.close() }
        try fileHandle.seekToEnd()
        try fileHandle.write(contentsOf: encodedLine)
        return persistedEnvelope
    }

    // MARK: - Детерминированный Replay и ленивая гидратация блоба

    /// Считывает все записи `HandoffLedgerRecord` указанной сессии в порядке добавления.
    package func loadRecords(sessionID: UUID) throws -> [HandoffLedgerRecord] {
        let fileURL = handoffsFileURL(for: sessionID)
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return []
        }

        let fileData = try Data(contentsOf: fileURL)
        let lineSlices = fileData.split(separator: SandboxTokens.newlineByte, omittingEmptySubsequences: true)
        return try lineSlices.map { slice in
            try decoder.decode(HandoffLedgerRecord.self, from: Data(slice))
        }
    }

    /// Детерминированно восстанавливает все конверты `HandoffEnvelope` сессии из `handoffs.jsonl`.
    package func loadEnvelopes(sessionID: UUID) throws -> [HandoffEnvelope] {
        try loadRecords(sessionID: sessionID).map(\.envelope)
    }

    /// Загружает конкретный конверт по `handoffID`, гидратируя вынесенный блоб с верификацией `SHA-256`.
    package func loadFullEnvelope(
        sessionID: UUID,
        handoffID: HandoffID
    ) throws -> HandoffEnvelope? {
        let records = try loadRecords(sessionID: sessionID)
        guard let matched = records.last(where: { $0.envelope.id == handoffID })?.envelope else {
            return nil
        }
        guard let blobReference = matched.bodyBlobReference else {
            return matched
        }

        let directoryURL = sessionDirectoryURL(for: sessionID)
        let hydratedSummary = try blobStore.loadBlobText(
            reference: blobReference,
            sessionDirectoryURL: directoryURL
        )
        return makeEnvelope(from: matched, summary: hydratedSummary, bodyBlobReference: blobReference)
    }

    // MARK: - Усечение при откате Undo

    /// Атомарно усекает журнал `handoffs.jsonl`, удаляя конверты с `turnSequence > maxRetainedTurnSequence`.
    @discardableResult
    package func truncateEnvelopes(
        sessionID: UUID,
        afterTurnSequence maxRetainedTurnSequence: Int
    ) throws -> [HandoffEnvelope] {
        let clampedLimit = max(0, maxRetainedTurnSequence)
        let records = try loadRecords(sessionID: sessionID)
        guard !records.isEmpty else {
            return []
        }

        let retained = records.filter { $0.turnSequence <= clampedLimit }
        let removed = records.filter { $0.turnSequence > clampedLimit }.map(\.envelope)
        guard !removed.isEmpty else {
            return []
        }

        try writeRecordsAtomically(retained, to: handoffsFileURL(for: sessionID))
        return removed
    }

    /// Атомарно усекает журнал `handoffs.jsonl`, удаляя конверты с идентификаторами из `removingHandoffIDs`.
    @discardableResult
    package func truncateEnvelopes(
        sessionID: UUID,
        removingHandoffIDs: Set<HandoffID>
    ) throws -> [HandoffEnvelope] {
        guard !removingHandoffIDs.isEmpty else {
            return []
        }
        let records = try loadRecords(sessionID: sessionID)
        guard !records.isEmpty else {
            return []
        }

        let retained = records.filter { !removingHandoffIDs.contains($0.envelope.id) }
        let removed = records.filter { removingHandoffIDs.contains($0.envelope.id) }.map(\.envelope)
        guard !removed.isEmpty else {
            return []
        }

        try writeRecordsAtomically(retained, to: handoffsFileURL(for: sessionID))
        return removed
    }

    // MARK: - Приватные помощники

    private func offloadSummaryIfNeeded(
        _ envelope: HandoffEnvelope,
        sessionDirectoryURL: URL
    ) throws -> HandoffEnvelope {
        guard envelope.bodyBlobReference == nil,
              let blobReference = try blobStore.offloadIfNeeded(
                  text: envelope.summary,
                  sessionDirectoryURL: sessionDirectoryURL
              ) else {
            return envelope
        }
        return makeEnvelope(
            from: envelope,
            summary: blobReference.previewText,
            bodyBlobReference: blobReference
        )
    }

    private func makeEnvelope(
        from source: HandoffEnvelope,
        summary: String,
        bodyBlobReference: SessionBlobReference?
    ) -> HandoffEnvelope {
        HandoffEnvelope(
            id: source.id,
            sessionID: source.sessionID,
            authorAgentID: source.authorAgentID,
            authorRoleSlug: source.authorRoleSlug,
            recipientAgentID: source.recipientAgentID,
            status: source.status,
            headline: source.headline,
            summary: summary,
            bodyBlobReference: bodyBlobReference,
            exactAnchors: source.exactAnchors,
            openRisks: source.openRisks,
            modifiedRelativePaths: source.modifiedRelativePaths,
            createdAt: source.createdAt
        )
    }

    private func writeRecordsAtomically(_ records: [HandoffLedgerRecord], to fileURL: URL) throws {
        var buffer = Data()
        for record in records {
            var line = try encoder.encode(record)
            line.append(SandboxTokens.newlineByte)
            buffer.append(line)
        }
        try buffer.write(to: fileURL, options: .atomic)
        try SandboxTokens.ensureOwnerOnlyFilePermissions(at: fileURL)
    }

    private func ensureSessionDirectory(for sessionID: UUID) throws -> URL {
        let directoryURL = sessionDirectoryURL(for: sessionID)
        try SandboxTokens.ensureOwnerOnlyDirectory(at: directoryURL)
        return directoryURL
    }
}
