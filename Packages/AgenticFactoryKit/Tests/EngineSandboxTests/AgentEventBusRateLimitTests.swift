// ABOUTME: EngineSandboxTests/AgentEventBusRateLimitTests.swift
// ROLE: Юнит-тесты эфемерного канала rate-limit квот в AgentEventBus.
// BOUNDARIES: Тестирует исключительно AgentEventBus без дискового JSONL и сетевых запросов.
// CONTEXT: Верифицирует доставку снимков нескольким подписчикам и очистку при отмене Task.

@testable import Domain
@testable import EngineSandbox
import Foundation
import Testing

@Suite("AgentEventBus Model Rate-Limit Stream")
struct AgentEventBusRateLimitTests {
    @Test("Delivers ephemeral rate-limit snapshots to multiple subscribers and cleans up on cancellation")
    func multiSubscriberDeliveryAndCancellation() async throws {
        let bus = AgentEventBus()
        let streamA = bus.subscribeModelRateLimits()
        let streamB = bus.subscribeModelRateLimits()

        let expected = LLMProviderRateLimitSnapshot(
            modelKey: "openai::gpt-4o",
            requestsLimit: 60,
            requestsRemaining: 42,
            source: .providerHTTPHeaders
        )

        let taskA = Task<LLMProviderRateLimitSnapshot?, Never> {
            for await item in streamA {
                return item
            }
            return nil
        }

        let taskB = Task<LLMProviderRateLimitSnapshot?, Never> {
            for await item in streamB {
                return item
            }
            return nil
        }

        // Даём обоим задачам войти в цикл ожидания потока
        await Task.yield()
        bus.publishModelRateLimit(expected)

        let receivedA = await taskA.value
        let receivedB = await taskB.value
        #expect(receivedA == expected)
        #expect(receivedB == expected)

        // Отмена задачи-подписчика не должна вызывать утечек или падений при последующей публикации
        let cancelledStream = bus.subscribeModelRateLimits()
        let cancelTask = Task {
            for await _ in cancelledStream {}
        }
        cancelTask.cancel()
        await cancelTask.value

        bus.publishModelRateLimit(expected)
    }
}
