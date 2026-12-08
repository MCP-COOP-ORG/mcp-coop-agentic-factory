// ABOUTME: EngineRuntimeTests/SessionHandoffBlackboardTests.swift
// ROLE: Модульные и конкурентные тесты SessionHandoffBlackboard (16-way MutexBox, hot-path RAM, cold replay, Undo, LRU).
// BOUNDARIES: Изолированные временные директории; запрещены глобальные синглтоны и сеть.
// CONTEXT: Верифицирует split-plane доску хэндоффов #H-N и её интеграцию с AgentKernel и SessionCatalogService.

import Domain
import EngineRuntime
import EngineSandbox
import Foundation
import Testing

@Suite("SessionHandoffBlackboard — Concurrency, Hot RAM, Replay, Undo & LRU")
struct SessionHandoffBlackboardTests {
    private static func makeTempRoot() throws -> URL {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("mcp-coop-blackboard-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
        return rootURL
    }

    private static func makeKernel(rootURL: URL, maxIdleLoadedSessions: Int = 2) -> AgentKernel {
        let sessionStore = JSONLSessionEventStore(
            sessionsRootURL: rootURL.appendingPathComponent("sessions", isDirectory: true)
        )
        let scratchProvider = ScratchWorkspaceProvider(
            baseSupportDirectoryURL: rootURL.appendingPathComponent("scratch", isDirectory: true)
        )
        let snapshotService = WorkspaceSnapshotService(
            worktreesRootURL: rootURL.appendingPathComponent("worktrees", isDirectory: true)
        )
        let telemetryStore = JSONLTelemetryStore(
            sessionsRootURL: sessionStore.sessionsRootURL,
            telemetryRootURL: rootURL.appendingPathComponent("telemetry", isDirectory: true)
        )
        return AgentKernel(
            scratchProvider: scratchProvider,
            snapshotService: snapshotService,
            sessionStore: sessionStore,
            telemetryStore: telemetryStore,
            maxIdleLoadedSessions: maxIdleLoadedSessions
        )
    }

    @Test
    func `16-way concurrent withTaskGroup writes produce strict monotonic #H-1..#H-16 without races`() async throws {
        let rootURL = try Self.makeTempRoot()
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let blackboard = SessionHandoffBlackboard(
            ledgerStore: JSONLHandoffLedgerStore(sessionsRootURL: rootURL)
        )
        let sessionID = UUID()
        let workerCount = 16

        let allocatedIDs = await withTaskGroup(of: HandoffID.self, returning: [HandoffID].self) { group in
            for workerIndex in 1 ... workerCount {
                group.addTask {
                    let author = AgentInstanceID(roleSlug: "implementer", ordinal: workerIndex)
                    let envelope = blackboard.publish(HandoffPublishRequest(
                        sessionID: sessionID,
                        authorAgentID: author,
                        recipientAgentID: .defaultRoot,
                        headline: "Worker \(workerIndex)",
                        summary: "Completed slice \(workerIndex)",
                        turnSequence: 1
                    ))
                    return envelope.id
                }
            }
            var collected: [HandoffID] = []
            for await id in group {
                collected.append(id)
            }
            return collected
        }

        let expectedIDs = (1 ... workerCount).map { HandoffID(sequenceNumber: $0) }
        #expect(Set(allocatedIDs).count == workerCount)
        #expect(allocatedIDs.sorted { $0.sequenceNumber < $1.sequenceNumber } == expectedIDs)
        #expect(blackboard.allEnvelopes(sessionID: sessionID).map(\.id) == expectedIDs)
        #expect(blackboard.chipProjections(sessionID: sessionID).count == workerCount)
    }

    @Test
    func `Hot-path synchronous reads require zero disk I/O`() throws {
        let rootURL = try Self.makeTempRoot()
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let ledgerStore = JSONLHandoffLedgerStore(sessionsRootURL: rootURL)
        let blackboard = SessionHandoffBlackboard(ledgerStore: ledgerStore)
        let sessionID = UUID()

        let published = blackboard.publish(HandoffPublishRequest(
            sessionID: sessionID,
            authorAgentID: AgentInstanceID(roleSlug: "explorer", ordinal: 1),
            headline: "Architecture map",
            summary: "Found 5 layers",
            turnSequence: 1
        ))

        #expect(!FileManager.default.fileExists(atPath: ledgerStore.handoffsFileURL(for: sessionID).path))
        #expect(blackboard.envelope(sessionID: sessionID, handoffID: published.id) == published)
        #expect(blackboard.envelopes(sessionID: sessionID, handoffIDs: [published.id]) == [published])
        #expect(blackboard.chipProjections(sessionID: sessionID).first?.id == published.id)
    }

    @Test
    func `Cold replay restores #H-N sequence, hydrates >32KB blobs, and prevents ID collisions`() async throws {
        let rootURL = try Self.makeTempRoot()
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let ledgerStore = JSONLHandoffLedgerStore(sessionsRootURL: rootURL)
        let writer = SessionHandoffBlackboard(ledgerStore: ledgerStore)
        let sessionID = UUID()
        let largeBody = String(repeating: "B", count: SandboxTokens.handoffInlineBlobThresholdBytes + 512)

        let first = try await writer.publishAndPersist(HandoffPublishRequest(
            sessionID: sessionID,
            authorAgentID: AgentInstanceID(roleSlug: "explorer", ordinal: 1),
            headline: "Compact summary",
            summary: "Short text",
            turnSequence: 1
        ))
        let second = try await writer.publishAndPersist(HandoffPublishRequest(
            sessionID: sessionID,
            authorAgentID: AgentInstanceID(roleSlug: "architect", ordinal: 1),
            headline: "Large RFC",
            summary: largeBody,
            turnSequence: 2
        ))
        #expect(first.id == HandoffID(sequenceNumber: 1))
        #expect(second.id == HandoffID(sequenceNumber: 2))

        // Новый экземпляр доски после перезапуска процесса.
        let reader = SessionHandoffBlackboard(ledgerStore: ledgerStore)
        let catalog = SessionCatalogService(
            sessionStore: JSONLSessionEventStore(sessionsRootURL: rootURL),
            handoffLedgerStore: ledgerStore
        )
        let replayed = try await catalog.replayHandoffBlackboard(sessionID: sessionID, into: reader)
        #expect(replayed.map(\.id) == [first.id, second.id])

        let hydratedLarge = try #require(await reader.loadFullEnvelope(sessionID: sessionID, handoffID: second.id))
        #expect(hydratedLarge.summary == largeBody)

        let third = reader.publish(HandoffPublishRequest(
            sessionID: sessionID,
            authorAgentID: AgentInstanceID(roleSlug: "qa", ordinal: 1),
            headline: "Post-replay check",
            summary: "Next monotonic ID",
            turnSequence: 3
        ))
        #expect(third.id == HandoffID(sequenceNumber: 3))
    }

    @Test
    func `AgentKernel Undo truncates rolled-back turn handoffs in both RAM and handoffs.jsonl`() async throws {
        let rootURL = try Self.makeTempRoot()
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let kernel = Self.makeKernel(rootURL: rootURL)
        let authority = try await kernel.bootstrapSession()
        let sessionID = authority.sessionID

        _ = try await kernel.submitUserPrompt(
            "Turn 1 prompt",
            sessionID: sessionID,
            emitOfflineAcknowledgementLog: false
        )
        let h1 = try await kernel.handoffBlackboard.publishAndPersist(HandoffPublishRequest(
            sessionID: sessionID,
            authorAgentID: AgentInstanceID(roleSlug: "explorer", ordinal: 1),
            headline: "Turn 1 handoff",
            summary: "Keep me",
            turnSequence: 1
        ))

        let turn2Outcome = try await kernel.submitUserPrompt(
            "Turn 2 prompt",
            sessionID: sessionID,
            emitOfflineAcknowledgementLog: false
        )
        let turn2EventID = try #require(turn2Outcome.eventID)
        let h2 = try await kernel.handoffBlackboard.publishAndPersist(HandoffPublishRequest(
            sessionID: sessionID,
            authorAgentID: AgentInstanceID(roleSlug: "implementer", ordinal: 1),
            headline: "Turn 2 handoff",
            summary: "Roll me back",
            turnSequence: 2
        ))
        #expect(kernel.handoffBlackboard.allEnvelopes(sessionID: sessionID).map(\.id) == [h1.id, h2.id])

        try await kernel.rollbackToUserPrompt(
            sessionID: sessionID,
            eventID: turn2EventID,
            revertFileChanges: false
        )

        #expect(kernel.handoffBlackboard.allEnvelopes(sessionID: sessionID).map(\.id) == [h1.id])
        let diskEnvelopes = try await kernel.catalogService.loadHandoffEnvelopes(sessionID: sessionID)
        #expect(diskEnvelopes.map(\.id) == [h1.id])
    }

    @Test
    func `AgentKernel LRU eviction drops idle session from blackboard RAM while preserving JSONL on disk`(
    ) async throws {
        let rootURL = try Self.makeTempRoot()
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let kernel = Self.makeKernel(rootURL: rootURL, maxIdleLoadedSessions: 1)
        let session1 = try await kernel.bootstrapSession(autoCleanPreviousEmptyScratch: false).sessionID
        let h1 = try await kernel.handoffBlackboard.publishAndPersist(HandoffPublishRequest(
            sessionID: session1,
            authorAgentID: AgentInstanceID(roleSlug: "explorer", ordinal: 1),
            headline: "Session 1 persisted",
            summary: "Survives LRU eviction on disk",
            turnSequence: 1
        ))
        #expect(kernel.handoffBlackboard.isSessionLoaded(session1))

        // Загружаем ещё 2 сессии -> session1 вытесняется из RAM по LRU (maxIdleLoadedSessions == 1).
        _ = try await kernel.bootstrapSession(autoCleanPreviousEmptyScratch: false)
        _ = try await kernel.bootstrapSession(autoCleanPreviousEmptyScratch: false)

        #expect(!kernel.handoffBlackboard.isSessionLoaded(session1))
        #expect(kernel.handoffBlackboard.allEnvelopes(sessionID: session1).isEmpty)

        // Дисковый журнал сохранён и восстанавливается при повторном открытии (bootstrapSession).
        let diskEnvelopes = try await kernel.catalogService.loadHandoffEnvelopes(sessionID: session1)
        #expect(diskEnvelopes.map(\.id) == [h1.id])

        _ = try await kernel.bootstrapSession(sessionID: session1, autoCleanPreviousEmptyScratch: false)
        #expect(kernel.handoffBlackboard.isSessionLoaded(session1))
        #expect(kernel.handoffBlackboard.allEnvelopes(sessionID: session1).map(\.id) == [h1.id])

        // shutdown очищает всю RAM-плоскость доски.
        await kernel.shutdown(autoCleanEmptyScratch: false)
        #expect(!kernel.handoffBlackboard.isSessionLoaded(session1))
    }

    @Test
    func `Direct hydrate(sessionID:envelopes:) restores envelopes and advances sequence counter`() throws {
        let rootURL = try Self.makeTempRoot()
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let blackboard = SessionHandoffBlackboard(
            ledgerStore: JSONLHandoffLedgerStore(sessionsRootURL: rootURL)
        )
        let sessionID = UUID()
        let seed = HandoffEnvelope(
            id: HandoffID(sequenceNumber: 2),
            sessionID: sessionID,
            authorAgentID: AgentInstanceID(roleSlug: "explorer", ordinal: 1),
            authorRoleSlug: "explorer",
            status: .completed,
            headline: "Hydrated seed",
            summary: "Preloaded from snapshot"
        )
        blackboard.hydrate(sessionID: sessionID, envelopes: [seed])
        #expect(blackboard.envelope(sessionID: sessionID, handoffID: seed.id) == seed)

        let next = blackboard.publish(HandoffPublishRequest(
            sessionID: sessionID,
            authorAgentID: AgentInstanceID(roleSlug: "implementer", ordinal: 1),
            headline: "After hydrate",
            summary: "Should be #H-3"
        ))
        #expect(next.id == HandoffID(sequenceNumber: 3))
    }
}
