// ABOUTME: EngineSandboxTests/AgentEventBusDomainEventsTests.swift
// ROLE: Юнит-тесты унифицированной шины RuntimeDomainEvent в AgentEventBus и пересылки из SecurityAuditLedgerStore.
// BOUNDARIES: Тестирует исключительно AgentEventBus и SecurityAuditLedgerStore во временном каталоге.
// CONTEXT: Верифицирует получение всех пяти вариантов RuntimeDomainEvent через subscribeDomainEvents().

@testable import Domain
@testable import EngineSandbox
import Foundation
import Testing

@Suite("AgentEventBus RuntimeDomainEvent Stream")
struct AgentEventBusDomainEventsTests {
    @Test
    func `subscribeDomainEvents receives all five RuntimeDomainEvent cases including SecurityAuditLedgerStore forwarding`(
    ) async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("AgentEventBusDomainEvents-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let bus = AgentEventBus()
        let auditStore = SecurityAuditLedgerStore(
            fileURL: tempDir.appendingPathComponent("security-audit.jsonl"),
            eventBus: bus
        )
        let sessionID = UUID()
        let fixtures = makeFixtures(sessionID: sessionID)

        let domainStream = bus.subscribeDomainEvents()
        let legacySessionStream = bus.subscribe()

        let collectorTask = collectDomainEvents(from: domainStream, count: 5)
        let legacySessionTask = Task<AgentSessionEvent?, Never> {
            for await event in legacySessionStream {
                return event
            }
            return nil
        }

        await Task.yield()

        await bus.publish(fixtures.sessionEvent)
        bus.publishTurnDelta(sessionID: sessionID, delta: fixtures.turnDelta)
        bus.publishContextQueryPulse(fixtures.pulse)
        bus.publishModelRateLimit(fixtures.rateLimit)
        await auditStore.record(fixtures.auditEvent)

        let received = await collectorTask.value
        let legacyReceived = await legacySessionTask.value

        #expect(legacyReceived == fixtures.sessionEvent)
        #expect(received.count == 5)
        #expect(received.contains(.sessionEvent(fixtures.sessionEvent)))
        #expect(received.contains(.turnDelta(sessionID: sessionID, delta: fixtures.turnDelta)))
        #expect(received.contains(.contextQueryPulse(fixtures.pulse)))
        #expect(received.contains(.modelRateLimit(fixtures.rateLimit)))
        #expect(received.contains(.securityAudit(fixtures.auditEvent)))
    }

    private func collectDomainEvents(
        from stream: AsyncStream<RuntimeDomainEvent>,
        count: Int
    ) -> Task<[RuntimeDomainEvent], Never> {
        Task {
            var collected: [RuntimeDomainEvent] = []
            for await event in stream {
                collected.append(event)
                if collected.count == count {
                    break
                }
            }
            return collected
        }
    }

    private func makeFixtures(sessionID: UUID) -> DomainEventFixtures {
        let auditEvent = SecurityAuditEvent(
            sessionID: sessionID,
            kind: .pathBoundaryBlocked,
            summary: "Blocked traversal",
            target: "../secret",
            tier: .seatbeltProcess
        )
        return DomainEventFixtures(
            sessionEvent: AgentSessionEvent(
                sessionID: sessionID,
                actorTag: .defaultRoot,
                payload: .stickyModeChanged(mode: nil)
            ),
            turnDelta: .chunkEmitted(actorTag: .defaultRoot, text: "delta-chunk"),
            pulse: ContextGraphQueryPulseEvent(sessionID: sessionID, actorTag: .defaultRoot, nodeID: "mod-domain"),
            rateLimit: LLMProviderRateLimitSnapshot(
                modelKey: "openai::gpt-4o",
                requestsLimit: 100,
                requestsRemaining: 99,
                source: .providerHTTPHeaders
            ),
            auditEvent: auditEvent
        )
    }

    @Test
    func `Dual-channel stream preserves all control and security audit events across delta bursts`() async {
        let bus = AgentEventBus()
        let sessionID = UUID()
        let fixtures = makeFixtures(sessionID: sessionID)
        let stream = bus.subscribeDomainEvents(deltaBufferCapacity: 4)

        for idx in 0 ..< 60 {
            bus.publishTurnDelta(
                sessionID: sessionID,
                delta: .chunkEmitted(actorTag: .defaultRoot, text: "tok-\(idx)-")
            )
        }
        await bus.publish(fixtures.sessionEvent)
        bus.publishSecurityAudit(fixtures.auditEvent)

        for idx in 60 ..< 120 {
            bus.publishTurnDelta(
                sessionID: sessionID,
                delta: .chunkEmitted(actorTag: .defaultRoot, text: "tok-\(idx)-")
            )
        }
        let completionEvent = AgentSessionEvent(
            sessionID: sessionID,
            actorTag: .defaultRoot,
            payload: .stickyModeChanged(mode: SessionStickySlashMode(commandKind: .plan))
        )
        await bus.publish(completionEvent)

        var receivedSessionEvents: [UUID] = []
        var receivedAuditEvents: [UUID] = []
        var receivedDeltaCount = 0
        for await event in stream {
            switch event {
            case let .sessionEvent(ev):
                receivedSessionEvents.append(ev.id)
                if ev.id == completionEvent.id {
                    #expect(receivedSessionEvents == [fixtures.sessionEvent.id, completionEvent.id])
                    #expect(receivedAuditEvents == [fixtures.auditEvent.id])
                    #expect(receivedDeltaCount <= 8)
                    return
                }
            case let .securityAudit(audit):
                receivedAuditEvents.append(audit.id)
            case .turnDelta:
                receivedDeltaCount += 1
            default:
                break
            }
        }
    }

    @Test
    func `SecurityAuditLedgerStore isolates sessions, excludes nil sessionID, and avoids window starvation`(
    ) async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("SecurityAuditIsolation-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = SecurityAuditLedgerStore(fileURL: tempDir.appendingPathComponent("security-audit.jsonl"))
        let sessionA = UUID()
        let sessionB = UUID()

        // Записываем событие для Сессии B, затем событие без sessionID и 5 шумных событий для Сессии A.
        let oldEventB = SecurityAuditEvent(
            timestamp: Date(timeIntervalSince1970: 100),
            sessionID: sessionB,
            kind: .egressDomainBlocked,
            summary: "Session B old event"
        )
        let freshEventB = SecurityAuditEvent(
            timestamp: Date(timeIntervalSince1970: 200),
            sessionID: sessionB,
            kind: .ssrfBlocked,
            summary: "Session B fresh event"
        )
        await store.record(oldEventB)
        await store.record(freshEventB)
        await store.record(SecurityAuditEvent(
            timestamp: Date(timeIntervalSince1970: 250),
            sessionID: nil,
            kind: .egressDomainBlocked,
            summary: "Unscoped event"
        ))
        for index in 0 ..< 5 {
            await store.record(SecurityAuditEvent(
                timestamp: Date(timeIntervalSince1970: Double(300 + index)),
                sessionID: sessionA,
                kind: .pathBoundaryBlocked,
                summary: "Session A burst \(index)"
            ))
        }

        // При limit == 2 шум Сессии A не должен вытеснить события Сессии B, а nil-событие не должно попасть никому.
        let loadedB = await store.loadRecentEvents(forSessionID: sessionB, limit: 2)
        #expect(loadedB.map(\.id) == [oldEventB.id, freshEventB.id])

        // Watermark after отсекает старое событие Сессии B.
        let loadedBAfterWatermark = await store.loadRecentEvents(
            forSessionID: sessionB,
            after: Date(timeIntervalSince1970: 150),
            limit: 10
        )
        #expect(loadedBAfterWatermark.map(\.id) == [freshEventB.id])

        let loadedA = await store.loadRecentEvents(forSessionID: sessionA, limit: 2)
        #expect(loadedA.count == 2)
        #expect(loadedA.allSatisfy { $0.sessionID == sessionA })
    }
}

private struct DomainEventFixtures {
    let sessionEvent: AgentSessionEvent
    let turnDelta: TurnLiveDeltaEvent
    let pulse: ContextGraphQueryPulseEvent
    let rateLimit: LLMProviderRateLimitSnapshot
    let auditEvent: SecurityAuditEvent
}
