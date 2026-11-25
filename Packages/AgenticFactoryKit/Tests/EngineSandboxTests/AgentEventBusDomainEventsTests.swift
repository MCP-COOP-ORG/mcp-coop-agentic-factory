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
        DomainEventFixtures(
            sessionEvent: AgentSessionEvent(
                sessionID: sessionID,
                actorTag: .mainAgent,
                payload: .stickyModeChanged(mode: nil)
            ),
            turnDelta: .chunkEmitted(actorTag: .mainAgent, text: "delta-chunk"),
            pulse: ContextGraphQueryPulseEvent(sessionID: sessionID, actorTag: .mainAgent, nodeID: "mod-domain"),
            rateLimit: LLMProviderRateLimitSnapshot(
                modelKey: "openai::gpt-4o",
                requestsLimit: 100,
                requestsRemaining: 99,
                source: .providerHTTPHeaders
            ),
            auditEvent: SecurityAuditEvent(
                sessionID: sessionID,
                kind: .pathBoundaryBlocked,
                summary: "Blocked traversal",
                target: "../secret",
                tier: .seatbeltProcess
            )
        )
    }
}

private struct DomainEventFixtures {
    let sessionEvent: AgentSessionEvent
    let turnDelta: TurnLiveDeltaEvent
    let pulse: ContextGraphQueryPulseEvent
    let rateLimit: LLMProviderRateLimitSnapshot
    let auditEvent: SecurityAuditEvent
}
