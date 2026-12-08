// ABOUTME: PresentationStateTests/OrchestrationStoreTelemetryTests.swift
// ROLE: Юнит-тесты реактивного состояния 3-зонной обсерватории телеметрии в OrchestrationStore.
// BOUNDARIES: Тестирует PresentationState (@MainActor) в изоляции от SwiftUI и Engine*.
// CONTEXT: Верифицирует переключение группировки, выбор хода/модели, live rate-limits, applyTelemetry, Undo и сброс сессии.

import CommonFoundation
@testable import Domain
import Foundation
import Observation
@testable import PresentationState
import Testing

@MainActor
@Suite("OrchestrationStore Telemetry Observatory")
struct OrchestrationStoreTelemetryTests {
    @Test
    func `Toggles grouping mode, turn selection, model filter, and resets on session clear`() {
        let store = OrchestrationStore.previewMock()
        let initial = store.telemetryObservatory
        #expect(initial.turns.count == 3)
        #expect(initial.groupingMode == .byAgent)

        store.setTelemetryGroupingMode(.byModel)
        #expect(store.telemetryObservatory.groupingMode == .byModel)

        let firstTurnID = initial.turns[0].turnID
        store.toggleTelemetryTurnSelection(firstTurnID)
        #expect(store.selectedTelemetryTurnID == firstTurnID)
        #expect(store.telemetryObservatory.selectedTurnSteps.count == 1)

        store.toggleTelemetryTurnSelection(firstTurnID)
        #expect(store.selectedTelemetryTurnID == nil)

        store.toggleTelemetryModelFilter("openrouter::openai/gpt-4.1")
        #expect(store.selectedTelemetryModelKey == "openrouter::openai/gpt-4.1")
        store.toggleTelemetryModelFilter("openrouter::openai/gpt-4.1")
        #expect(store.selectedTelemetryModelKey == nil)

        store.recordUndoRollback()
        #expect(store.telemetryObservatory.performanceAndReliability.undoRollbacksCount == 1)

        let firstRateLimit = LLMProviderRateLimitSnapshot(
            modelKey: "openrouter::openai/gpt-4.1",
            requestsLimit: 20,
            requestsRemaining: 5,
            failoverCount: 2,
            source: .providerHTTPHeaders
        )
        store.applyModelRateLimit(firstRateLimit)

        // Следующий снимок с failoverCount == 0 не должен сбрасывать накопленный максимум
        let secondRateLimit = LLMProviderRateLimitSnapshot(
            modelKey: "openrouter::openai/gpt-4.1",
            requestsLimit: 20,
            requestsRemaining: 4,
            failoverCount: 0,
            source: .providerHTTPHeaders
        )
        store.applyModelRateLimit(secondRateLimit)
        #expect(store.modelRateLimitsByKey["openrouter::openai/gpt-4.1"]?.requestsRemaining == 4)
        #expect(store.modelRateLimitsByKey["openrouter::openai/gpt-4.1"]?.failoverCount == 2)

        store.clearActiveSession()
        #expect(store.selectedTelemetryTurnID == nil)
        #expect(store.selectedTelemetryModelKey == nil)
        #expect(store.modelRateLimitsByKey.isEmpty)
        #expect(store.sessionUndoRollbacksCount == 0)
    }

    @Test
    func `Recomputes telemetryObservatory when applyTelemetry receives live updates`() {
        let store = OrchestrationStore()
        #expect(store.telemetryObservatory.isEmptySession == true)

        let sessionID = UUID()
        let step = AgentTelemetryStepRecord(
            projectName: "live",
            sessionID: sessionID,
            turnID: UUID(),
            turnIndex: 1,
            promptPreview: "Live prompt",
            stepIndex: 1,
            agentActor: .defaultRoot,
            engineeringMode: .loop,
            moduleKind: .thinking,
            providerKind: "OpenAI",
            modelID: "gpt-4o",
            modelDisplayName: "GPT-4o",
            usage: LLMTokenUsage(inputTokens: 400, outputTokens: 100),
            systemPromptTokens: 80,
            declaredToolCount: 2,
            toolCallsEmittedCount: 0,
            ttftMilliseconds: 100,
            durationMilliseconds: 600,
            finishStatus: .completed
        )
        let snapshot = AgentSessionTelemetrySnapshot.rebuilding(
            sessionID: sessionID,
            agentActor: .defaultRoot,
            from: [step]
        )

        store.applyTelemetry(snapshot)
        let observatory = store.telemetryObservatory
        #expect(observatory.isEmptySession == false)
        #expect(observatory.turns.count == 1)
        #expect(observatory.summary.totalTokens == 500)
    }

    @Test
    func `Pins and reorders telemetry model cards within Pinned and Unpinned groups`() {
        let store = OrchestrationStore.previewMock()
        let initialKeys = store.telemetryObservatory.modelRings.map(\.modelKey)
        #expect(initialKeys.count >= 2)

        let lastKey = initialKeys[initialKeys.count - 1]
        store.toggleTelemetryModelPin(lastKey)
        #expect(store.telemetryObservatory.modelRings.first?.modelKey == lastKey)
        #expect(store.telemetryObservatory.modelRings.first?.isPinned == true)

        if initialKeys.count >= 3 {
            let unpinnedA = initialKeys[0]
            let unpinnedB = initialKeys[1]
            store.moveTelemetryModel(unpinnedB, before: unpinnedA)
            let updatedKeys = store.telemetryObservatory.modelRings.map(\.modelKey)
            let idxA = updatedKeys.firstIndex(of: unpinnedA) ?? 0
            let idxB = updatedKeys.firstIndex(of: unpinnedB) ?? 0
            #expect(idxB < idxA)
        }
    }

    @Test
    func `memoizedObservatory preserves Observation invalidation across cache hits`() {
        let store = OrchestrationStore.previewMock()
        _ = store.telemetryObservatory

        let didInvalidate = MutexBox(false)
        withObservationTracking {
            _ = store.telemetryObservatory
        } onChange: {
            didInvalidate.withLock { $0 = true }
        }

        store.setTelemetryGroupingMode(.byModel)
        #expect(didInvalidate.read { $0 } == true)
    }
}
