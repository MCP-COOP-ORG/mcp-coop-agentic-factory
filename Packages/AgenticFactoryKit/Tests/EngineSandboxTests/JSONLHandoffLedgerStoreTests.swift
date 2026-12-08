// ABOUTME: EngineSandboxTests/JSONLHandoffLedgerStoreTests.swift
// ROLE: Модульные тесты append-only хранилища handoffs.jsonl, выноса блобов > 32 KB, SHA-256 гидратации и Undo-усечения.
// BOUNDARIES: Изолированные временные директории на диске; запрещены мутации домашнего профиля ~/.mcp-coop.
// CONTEXT: Верифицирует дисковую плоскость split-plane SessionHandoffBlackboard в пакете EngineSandbox.

import Domain
import EngineSandbox
import Foundation
import Testing

@Suite("JSONLHandoffLedgerStore — Append-Only JSONL, >32KB Blob Offload & Undo")
struct JSONLHandoffLedgerStoreTests {
    private static func makeTempSessionsRoot() throws -> URL {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("mcp-coop-handoff-ledger-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
        return rootURL
    }

    private static func makeEnvelope(
        sequence: Int,
        sessionID: UUID,
        summary: String,
        author: AgentInstanceID = AgentInstanceID(roleSlug: "explorer", ordinal: 1)
    ) -> HandoffEnvelope {
        HandoffEnvelope(
            id: HandoffID(sequenceNumber: sequence),
            sessionID: sessionID,
            authorAgentID: author,
            authorRoleSlug: author.roleSlug,
            recipientAgentID: .defaultRoot,
            status: .completed,
            headline: "Handoff \(sequence)",
            summary: summary,
            exactAnchors: [HandoffExactAnchor(relativePath: "Sources/File.swift", startLine: 10, endLine: 25)],
            openRisks: ["Risk \(sequence)"],
            modifiedRelativePaths: ["Sources/File.swift"]
        )
    }

    @Test
    func `Append-only persistence writes 0o600 handoffs.jsonl and replays deterministically`() async throws {
        let rootURL = try Self.makeTempSessionsRoot()
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let store = JSONLHandoffLedgerStore(sessionsRootURL: rootURL)
        let sessionID = UUID()
        let first = Self.makeEnvelope(sequence: 1, sessionID: sessionID, summary: "Compact findings 1")
        let second = Self.makeEnvelope(
            sequence: 2,
            sessionID: sessionID,
            summary: "Compact findings 2",
            author: AgentInstanceID(roleSlug: "implementer", ordinal: 1)
        )

        let persistedFirst = try await store.appendEnvelope(first, turnSequence: 1)
        let persistedSecond = try await store.appendEnvelope(second, turnSequence: 2)

        #expect(persistedFirst.bodyBlobReference == nil)
        #expect(persistedSecond.bodyBlobReference == nil)

        let fileURL = store.handoffsFileURL(for: sessionID)
        let attrs = try FileManager.default.attributesOfItem(atPath: fileURL.path)
        let posixPerms = (attrs[.posixPermissions] as? NSNumber)?.intValue
        #expect(posixPerms == SandboxTokens.ownerOnlyFilePermissions)

        let replayed = try await store.loadEnvelopes(sessionID: sessionID)
        #expect(replayed.map(\.id) == [HandoffID(sequenceNumber: 1), HandoffID(sequenceNumber: 2)])
        #expect(replayed[0].summary == "Compact findings 1")
        #expect(replayed[1].summary == "Compact findings 2")
    }

    @Test
    func `Bodies over 32KB offload to SessionBlobStore and hydrate with SHA-256 verification`() async throws {
        let rootURL = try Self.makeTempSessionsRoot()
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let store = JSONLHandoffLedgerStore(sessionsRootURL: rootURL)
        let sessionID = UUID()
        let largeSummary = String(repeating: "A", count: SandboxTokens.handoffInlineBlobThresholdBytes + 1024)
        let envelope = Self.makeEnvelope(sequence: 1, sessionID: sessionID, summary: largeSummary)

        let persisted = try await store.appendEnvelope(envelope, turnSequence: 1)
        let blobRef = try #require(persisted.bodyBlobReference)
        #expect(blobRef.byteCount == Data(largeSummary.utf8).count)
        #expect(persisted.summary.count <= SandboxTokens.previewMaxCharacters)

        let jsonlSize = try Data(contentsOf: store.handoffsFileURL(for: sessionID)).count
        #expect(jsonlSize < SandboxTokens.handoffInlineBlobThresholdBytes)

        let hydrated = try #require(await store.loadFullEnvelope(sessionID: sessionID, handoffID: envelope.id))
        #expect(hydrated.summary == largeSummary)
        #expect(hydrated.bodyBlobReference == blobRef)

        // Повреждение блоба должно детектироваться по SHA-256.
        let blobURL = try store.blobStore.blobFileURL(
            for: blobRef.sha256Hex,
            sessionDirectoryURL: store.sessionDirectoryURL(for: sessionID)
        )
        try Data("tampered-payload".utf8).write(to: blobURL, options: .atomic)

        await #expect(throws: SessionBlobStoreError.self) {
            _ = try await store.loadFullEnvelope(sessionID: sessionID, handoffID: envelope.id)
        }
    }

    @Test
    func `Undo truncation removes only envelopes beyond retained turnSequence and preserves session isolation`(
    ) async throws {
        let rootURL = try Self.makeTempSessionsRoot()
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let store = JSONLHandoffLedgerStore(sessionsRootURL: rootURL)
        let sessionA = UUID()
        let sessionB = UUID()

        _ = try await store.appendEnvelope(
            Self.makeEnvelope(sequence: 1, sessionID: sessionA, summary: "A-T1"),
            turnSequence: 1
        )
        _ = try await store.appendEnvelope(
            Self.makeEnvelope(sequence: 2, sessionID: sessionA, summary: "A-T2"),
            turnSequence: 2
        )
        _ = try await store.appendEnvelope(
            Self.makeEnvelope(sequence: 3, sessionID: sessionA, summary: "A-T3"),
            turnSequence: 3
        )
        _ = try await store.appendEnvelope(
            Self.makeEnvelope(sequence: 1, sessionID: sessionB, summary: "B-T2"),
            turnSequence: 2
        )

        let removed = try await store.truncateEnvelopes(sessionID: sessionA, afterTurnSequence: 1)
        #expect(removed.map(\.id) == [HandoffID(sequenceNumber: 2), HandoffID(sequenceNumber: 3)])

        let remainingA = try await store.loadEnvelopes(sessionID: sessionA)
        #expect(remainingA.map(\.id) == [HandoffID(sequenceNumber: 1)])

        let remainingB = try await store.loadEnvelopes(sessionID: sessionB)
        #expect(remainingB.map(\.id) == [HandoffID(sequenceNumber: 1)])
        #expect(remainingB[0].summary == "B-T2")
    }
}
