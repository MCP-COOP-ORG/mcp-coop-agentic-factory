//
//  JSONLTelemetryStoreTests.swift
//  agentic-factoryTests
//  Core/Persistence
//  Модульные тесты Swift Testing для акторного хранилища телеметрии JSONLTelemetryStore: двойная запись, схема OTel GenAI, восстановление сессии и Undo-обрезка (AC-5, AC-6 / Swift Testing / Sendable / Zero Magic)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("JSONLTelemetryStore & OTel GenAI Storage Tests (AC-5, AC-6)")
struct JSONLTelemetryStoreTests {
    private enum TestTokens {
        static let tempDirectoryPrefix = "mcpcoop-telemetry-tests-"
        static let testProjectName = "Agentic Factory"
        static let testPromptPreview = "Build telemetry storage"
        static let testModelID = "claude-3-5-sonnet-20241022"
        static let testModelDisplayName = "Claude 3.5 Sonnet"
        static let testProviderKind = "Anthropic"
    }

    private static func makeStepRecord(
        sessionID: UUID,
        turnID: UUID,
        turnIndex: Int = 1,
        stepIndex: Int = 1,
        agentActor: AgentActorTag = .mainAgent,
        moduleKind: AgentModelModuleKind = .thinking,
        inputTokens: Int = 1200,
        outputTokens: Int = 300,
        cacheReadInputTokens: Int = 800,
        cacheCreationInputTokens: Int = 100,
        reasoningOutputTokens: Int = 0,
        ttftMs: Int = 240,
        durationMs: Int = 1250,
        finishStatus: AgentTelemetryStepFinishStatus = .completed
    ) -> AgentTelemetryStepRecord {
        AgentTelemetryStepRecord(
            projectName: TestTokens.testProjectName,
            sessionID: sessionID,
            turnID: turnID,
            turnIndex: turnIndex,
            promptPreview: TestTokens.testPromptPreview,
            stepIndex: stepIndex,
            agentActor: agentActor,
            engineeringMode: .graph,
            moduleKind: moduleKind,
            providerKind: TestTokens.testProviderKind,
            modelID: TestTokens.testModelID,
            modelDisplayName: TestTokens.testModelDisplayName,
            usage: LLMTokenUsage(
                inputTokens: inputTokens,
                outputTokens: outputTokens,
                cacheReadInputTokens: cacheReadInputTokens,
                cacheCreationInputTokens: cacheCreationInputTokens,
                reasoningOutputTokens: reasoningOutputTokens
            ),
            systemPromptTokens: 600,
            declaredToolCount: 4,
            toolCallsEmittedCount: 1,
            ttftMilliseconds: ttftMs,
            durationMilliseconds: durationMs,
            finishStatus: finishStatus
        )
    }

    // MARK: - 1. Dual-Write & OTel GenAI Schema

    @Test("AC-5: appendStepRecord performs dual-write to session file and global ledger with OTel GenAI snake_case schema")
    func dualWriteAndOTelGenAISchema() async throws {
        let tempRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: TestTokens.tempDirectoryPrefix)
        defer { try? FileManager.default.removeItem(at: tempRootURL) }

        let sessionsURL = tempRootURL.appendingPathComponent("sessions", isDirectory: true)
        let telemetryURL = tempRootURL.appendingPathComponent("telemetry", isDirectory: true)
        let store = JSONLTelemetryStore(sessionsRootURL: sessionsURL, telemetryRootURL: telemetryURL)

        let sessionID = UUID()
        let turnID = UUID()
        let record = Self.makeStepRecord(
            sessionID: sessionID,
            turnID: turnID,
            turnIndex: 1,
            stepIndex: 1,
            agentActor: .mainAgent
        )

        try await store.appendStepRecord(record)

        // 1. Проверка существования сессионного файла и глобального журнала
        let sessionFileURL = store.sessionTelemetryFileURL(for: sessionID, agentActor: .mainAgent)
        let ledgerFileURL = store.globalTelemetryLedgerFileURL()

        #expect(FileManager.default.fileExists(atPath: sessionFileURL.path))
        #expect(FileManager.default.fileExists(atPath: ledgerFileURL.path))

        // 2. Проверка соответствия ключей snake_case конвенциям OpenTelemetry GenAI
        let sessionData = try Data(contentsOf: sessionFileURL)
        let sessionJSONText = String(decoding: sessionData, as: UTF8.self)

        #expect(sessionJSONText.contains("\"schema_version\""))
        #expect(sessionJSONText.contains("\"session_id\""))
        #expect(sessionJSONText.contains("\"turn_id\""))
        #expect(sessionJSONText.contains("\"agent_actor\""))
        #expect(sessionJSONText.contains("\"engineering_mode\""))
        #expect(sessionJSONText.contains("\"module_kind\""))
        #expect(sessionJSONText.contains("\"input_tokens\""))
        #expect(sessionJSONText.contains("\"cache_read_input_tokens\""))
        #expect(sessionJSONText.contains("\"output_tokens\""))
        #expect(sessionJSONText.contains("\"ttft_ms\""))
        #expect(sessionJSONText.contains("\"duration_ms\""))

        // 3. Проверка глобального журнала: содержит ID этой же записи
        let ledgerData = try Data(contentsOf: ledgerFileURL)
        let ledgerJSONText = String(decoding: ledgerData, as: UTF8.self)
        #expect(ledgerJSONText.contains(record.id.uuidString))
        #expect(ledgerJSONText.contains(sessionID.uuidString))
    }

    // MARK: - 2. Load & Snapshot Rebuilding

    @Test("AC-6: loadStepRecords loads stored records and AgentSessionTelemetrySnapshot rebuilds turn aggregates")
    func loadStepRecordsAndRebuildSnapshot() async throws {
        let tempRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: TestTokens.tempDirectoryPrefix)
        defer { try? FileManager.default.removeItem(at: tempRootURL) }

        let sessionsURL = tempRootURL.appendingPathComponent("sessions", isDirectory: true)
        let telemetryURL = tempRootURL.appendingPathComponent("telemetry", isDirectory: true)
        let store = JSONLTelemetryStore(sessionsRootURL: sessionsURL, telemetryRootURL: telemetryURL)

        let sessionID = UUID()
        let turn1ID = UUID()
        let turn2ID = UUID()

        // Turn 1, Step 1: [THK]
        let step1 = Self.makeStepRecord(
            sessionID: sessionID,
            turnID: turn1ID,
            turnIndex: 1,
            stepIndex: 1,
            moduleKind: .thinking,
            inputTokens: 1000,
            outputTokens: 200,
            durationMs: 800
        )
        // Turn 1, Step 2: [DEC]
        let step2 = Self.makeStepRecord(
            sessionID: sessionID,
            turnID: turn1ID,
            turnIndex: 1,
            stepIndex: 2,
            moduleKind: .decision,
            inputTokens: 1200,
            outputTokens: 150,
            durationMs: 600
        )
        // Turn 2, Step 1: [THK]
        let step3 = Self.makeStepRecord(
            sessionID: sessionID,
            turnID: turn2ID,
            turnIndex: 2,
            stepIndex: 1,
            moduleKind: .thinking,
            inputTokens: 1500,
            outputTokens: 400,
            durationMs: 1100
        )

        try await store.appendStepRecord(step1)
        try await store.appendStepRecord(step2)
        try await store.appendStepRecord(step3)

        // Загрузка сохранённых записей
        let loaded = try await store.loadStepRecords(sessionID: sessionID, agentActor: .mainAgent)
        #expect(loaded.count == 3)

        // Реконструкция слепка сессии
        let snapshot = AgentSessionTelemetrySnapshot.rebuilding(
            sessionID: sessionID,
            agentActor: .mainAgent,
            from: loaded
        )

        #expect(snapshot.turns.count == 2)
        #expect(snapshot.totalStepsCount == 3)
        #expect(snapshot.totalDurationMilliseconds == 800 + 600 + 1100)
        #expect(snapshot.totalUsage.inputTokens == 1000 + 1200 + 1500)
        #expect(snapshot.totalUsage.outputTokens == 200 + 150 + 400)

        // Проверка вложенности шагов первого хода
        let turn1 = try #require(snapshot.turns.first(where: { $0.id == turn1ID }))
        #expect(turn1.steps.count == 2)
        #expect(turn1.steps[0].moduleKind == .thinking)
        #expect(turn1.steps[1].moduleKind == .decision)
    }

    // MARK: - 3. Undo Truncation (truncateStepRecords)

    @Test("AC-6: truncateStepRecords removes undone turn records from both session file and global ledger while preserving other turns and sessions")
    func undoTruncationRemovesUndoneTurnsFromBothStores() async throws {
        let tempRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: TestTokens.tempDirectoryPrefix)
        defer { try? FileManager.default.removeItem(at: tempRootURL) }

        let sessionsURL = tempRootURL.appendingPathComponent("sessions", isDirectory: true)
        let telemetryURL = tempRootURL.appendingPathComponent("telemetry", isDirectory: true)
        let store = JSONLTelemetryStore(sessionsRootURL: sessionsURL, telemetryRootURL: telemetryURL)

        let sessionID = UUID()
        let otherSessionID = UUID()

        let turn1ID = UUID()
        let turn2ID = UUID()
        let otherTurnID = UUID()

        let recordTurn1 = Self.makeStepRecord(sessionID: sessionID, turnID: turn1ID, turnIndex: 1, stepIndex: 1)
        let recordTurn2 = Self.makeStepRecord(sessionID: sessionID, turnID: turn2ID, turnIndex: 2, stepIndex: 1)
        let recordOtherSession = Self.makeStepRecord(sessionID: otherSessionID, turnID: otherTurnID, turnIndex: 1, stepIndex: 1)

        try await store.appendStepRecord(recordTurn1)
        try await store.appendStepRecord(recordTurn2)
        try await store.appendStepRecord(recordOtherSession)

        // Проверяем исходное состояние
        let initialSessionRecords = try await store.loadStepRecords(sessionID: sessionID, agentActor: .mainAgent)
        #expect(initialSessionRecords.count == 2)

        // Выполняем Undo для второго хода (removingTurnIDs = [turn2ID])
        try await store.truncateStepRecords(
            sessionID: sessionID,
            agentActor: .mainAgent,
            removingTurnIDs: [turn2ID]
        )

        // 1. В сессионном файле sessionID должен остаться только turn1ID
        let retainedSessionRecords = try await store.loadStepRecords(sessionID: sessionID, agentActor: .mainAgent)
        #expect(retainedSessionRecords.count == 1)
        #expect(retainedSessionRecords.first?.turnID == turn1ID)

        // 2. В глобальном журнале должны остаться turn1ID и otherTurnID, а turn2ID удалён
        let ledgerFileURL = store.globalTelemetryLedgerFileURL()
        let ledgerData = try Data(contentsOf: ledgerFileURL)
        let ledgerJSONText = String(decoding: ledgerData, as: UTF8.self)

        #expect(ledgerJSONText.contains(recordTurn1.id.uuidString))
        #expect(!ledgerJSONText.contains(recordTurn2.id.uuidString))
        #expect(ledgerJSONText.contains(recordOtherSession.id.uuidString))

        // 3. Другая сессия остаётся нетронутой
        let otherSessionRecords = try await store.loadStepRecords(sessionID: otherSessionID, agentActor: .mainAgent)
        #expect(otherSessionRecords.count == 1)
        #expect(otherSessionRecords.first?.id == recordOtherSession.id)
    }
}
