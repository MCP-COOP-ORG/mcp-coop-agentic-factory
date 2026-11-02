//
//  JSONLSessionEventStoreTests.swift
//  agentic-factoryTests
//  Core/Persistence
//  Модульные SDD-тесты персистентного Append-Only JSONL хранилища сессий с разделением файлов по агентам (events-MA.jsonl, events-SA-1.jsonl), выносом блобов > 64 KB, детекцией повреждения блоба (digestMismatch) и шиной AgentEventBus (AC-7, AC-8)
//

import Foundation
import Synchronization
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("JSONLSessionEventStore & AgentEventBus SDD Tests (AC-7, AC-8)")
struct JSONLSessionEventStoreTests {
    private static let testSessionsPrefix = "mcpcoop-jsonl-tests-"
    private static let sessionTitle = "Architecture Review"
    private static let mainPromptPreview = "Design the Seatbelt sandbox"
    private static let subagentGoal = "Implement PathCanonicalizer"
    private static let largePayloadRepeatingChar = "A"
    private static let corruptedPayloadText = "CORRUPTED_ON_DISK_PAYLOAD"
    private static let sinkIdentifier = "test.knowledge.base.sink"
    private static let indexedLogMessage = "Indexed event"
    private static let largeBlobExtraBytes = 1_024
    private static let tamperBlobExtraBytes = 512
    private static let expectedSingleCount = 1

    @Test("AC-7: Persists per-agent append-only JSONL files (events-MA.jsonl vs events-SA-1.jsonl) and offloads blobs > 64 KB")
    func perAgentJSONLIsolationAndLargeBlobOffloading() async throws {
        let sessionsRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testSessionsPrefix)
        defer { try? FileManager.default.removeItem(at: sessionsRootURL) }

        let store = JSONLSessionEventStore(sessionsRootURL: sessionsRootURL)
        let sessionID = UUID()
        let authority = WorkspaceAuthority(
            sessionID: sessionID,
            mode: .scratch(sessionID: sessionID),
            rootDirectoryURL: sessionsRootURL
        )

        let manifest = AgentSessionManifest(
            sessionID: sessionID,
            title: Self.sessionTitle,
            authority: authority
        )
        try await store.saveManifest(manifest)
        let loadedManifest = try await store.loadManifest(sessionID: sessionID)
        #expect(loadedManifest?.title == Self.sessionTitle)

        // Создаём крупный текст > 64 KB (SandboxTokens.inlineBlobThresholdBytes + largeBlobExtraBytes)
        let largePrompt = String(
            repeating: Self.largePayloadRepeatingChar,
            count: SandboxTokens.inlineBlobThresholdBytes + Self.largeBlobExtraBytes
        )
        let blobRef = try await store.offloadBlobIfNeeded(text: largePrompt, sessionID: sessionID)
        #expect(blobRef != nil)
        #expect(blobRef?.byteCount == largePrompt.utf8.count)

        if let blobRef {
            let sessionDir = store.sessionDirectoryURL(for: sessionID)
            let restoredText = try store.blobStore.loadBlobText(
                reference: blobRef,
                sessionDirectoryURL: sessionDir
            )
            #expect(restoredText == largePrompt)
        }

        // Записываем событие для [MA] и отдельное событие для [SA-1]
        let mainEvent = AgentSessionEvent(
            sessionID: sessionID,
            actorTag: .mainAgent,
            payload: .userPromptSubmitted(promptPreview: Self.mainPromptPreview, blobReference: blobRef)
        )
        let firstSubagent = AgentActorTag.subAgent(index: SandboxTestSupport.firstSubagentIndex)
        let secondSubagent = AgentActorTag.subAgent(index: SandboxTestSupport.secondSubagentIndex)
        let slice = SubagentContextSlice(
            parentSessionID: sessionID,
            parentEventID: mainEvent.id,
            targetSubagentTag: firstSubagent,
            taskGoal: Self.subagentGoal
        )
        let subagentEvent = AgentSessionEvent(
            sessionID: sessionID,
            actorTag: firstSubagent,
            payload: .subagentSpawned(contextSlice: slice)
        )

        try await store.appendEvent(mainEvent)
        try await store.appendEvent(subagentEvent)

        let mainEvents = try await store.loadEvents(sessionID: sessionID, actorTag: .mainAgent)
        let subAgent1Events = try await store.loadEvents(sessionID: sessionID, actorTag: firstSubagent)
        let subAgent2Events = try await store.loadEvents(sessionID: sessionID, actorTag: secondSubagent)

        #expect(mainEvents.count == Self.expectedSingleCount)
        #expect(mainEvents.first?.id == mainEvent.id)
        #expect(subAgent1Events.count == Self.expectedSingleCount)
        #expect(subAgent1Events.first?.id == subagentEvent.id)
        #expect(subAgent2Events.isEmpty)
    }

    @Test("AC-7: Detects tampered .blob file on disk and throws SessionBlobStoreError.digestMismatch")
    func detectsTamperedBlobFileViaSHA256Verification() throws {
        let sessionDirURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testSessionsPrefix)
        defer { try? FileManager.default.removeItem(at: sessionDirURL) }

        let blobStore = SessionBlobStore()
        let largeText = String(
            repeating: Self.largePayloadRepeatingChar,
            count: SandboxTokens.inlineBlobThresholdBytes + Self.tamperBlobExtraBytes
        )
        guard let reference = try blobStore.offloadIfNeeded(text: largeText, sessionDirectoryURL: sessionDirURL) else {
            Issue.record("Expected blob reference for payload > 64 KB")
            return
        }

        // Подменяем содержимое .blob-файла на диске
        let blobFileURL = blobStore.blobFileURL(for: reference.sha256Hex, sessionDirectoryURL: sessionDirURL)
        try Data(Self.corruptedPayloadText.utf8).write(to: blobFileURL, options: .atomic)

        do {
            _ = try blobStore.loadBlobText(reference: reference, sessionDirectoryURL: sessionDirURL)
            Issue.record("Expected SessionBlobStoreError.digestMismatch when blob file is tampered")
        } catch let error as SessionBlobStoreError {
            if case let .digestMismatch(expected, actual) = error {
                #expect(expected == reference.sha256Hex)
                #expect(actual != expected)
            } else {
                Issue.record("Unexpected SessionBlobStoreError: \(error)")
            }
        }
    }

    @Test("AC-8: AgentEventBus delivers published events to both AsyncStream subscribers and KnowledgeBaseIndexingSink")
    func eventBusDeliversToSubscribersAndKnowledgeBaseIndexingSink() async {
        let bus = AgentEventBus()
        let capturedSinkIDs = Mutex<[UUID]>([])

        let sink = KnowledgeBaseIndexingSink(id: Self.sinkIdentifier) { event in
            capturedSinkIDs.withLock { $0.append(event.id) }
        }
        bus.registerKnowledgeBaseSink(sink)
        #expect(bus.registeredSinkIDs.contains(Self.sinkIdentifier))

        let stream = bus.subscribe()
        #expect(bus.activeSubscriberCount == Self.expectedSingleCount)

        let sampleRecord = AgentRuntimeLogRecord(
            level: .info,
            actorTag: .mainAgent,
            message: Self.indexedLogMessage
        )
        let event = AgentSessionEvent(
            sessionID: UUID(),
            actorTag: .mainAgent,
            payload: .logEmitted(record: sampleRecord)
        )
        await bus.publish(event)

        var iterator = stream.makeAsyncIterator()
        let streamedEvent = await iterator.next()
        #expect(streamedEvent?.id == event.id)

        let recorded = capturedSinkIDs.withLock { $0 }
        #expect(recorded == [event.id])

        bus.unregisterKnowledgeBaseSink(id: Self.sinkIdentifier)
        #expect(!bus.registeredSinkIDs.contains(Self.sinkIdentifier))
    }
}
