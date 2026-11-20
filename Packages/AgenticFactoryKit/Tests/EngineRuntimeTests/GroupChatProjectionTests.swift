// ABOUTME: EngineRuntimeTests/GroupChatProjectionTests.swift
// ROLE: Тесты единой хронологической проекции группового чата и персистентной телеметрии операций.
// BOUNDARIES: Использует временную директорию песочницы для JSONLSessionEventStore без сети и UI.
// CONTEXT: Проверяет объединение событий [MA] и [SA-1], сохранность телеметрии шагов и итогов интерактивов.

import Domain
import EngineSandbox
import Foundation
import Testing
@testable import EngineRuntime

@Suite("Group Chat Projection & Step Telemetry")
struct GroupChatProjectionTests {
    @Test("loadUnifiedGroupConversationHistory merges [MA] and [SA-1] chronologically with telemetry")
    func unifiedGroupHistoryAndTelemetryRoundTrip() async throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("group-chat-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let store = JSONLSessionEventStore(sessionsRootURL: tempRoot)
        let catalog = SessionCatalogService(sessionStore: store)
        let sessionID = UUID()
        let t0 = Date(timeIntervalSince1970: 1_700_001_000)
        let t1 = t0.addingTimeInterval(2)
        let t2 = t0.addingTimeInterval(5)

        let userEvent = AgentSessionEvent(
            sessionID: sessionID,
            actorTag: .mainAgent,
            timestamp: t0,
            payload: .userPromptSubmitted(promptPreview: "Review architecture", blobReference: nil)
        )
        let saStepStart = t0.addingTimeInterval(1)
        let saStepEnd = t1
        let saStep = ConversationAgentStepItem(
            kind: .tool(.readFile),
            title: "Read File",
            targetLabel: "Chat.swift",
            filePath: "Sources/Chat.swift",
            diffStat: AgentDiffLineStat(addedLines: 4, deletedLines: 1),
            durationMilliseconds: 1000,
            status: .succeeded,
            actorTag: .subAgent(index: 1),
            startedAt: saStepStart,
            completedAt: saStepEnd
        )
        let subagentEvent = AgentSessionEvent(
            sessionID: sessionID,
            actorTag: .subAgent(index: 1),
            timestamp: t1,
            payload: .agentResponseEmitted(
                responsePreview: "Subagent findings",
                blobReference: nil,
                steps: [saStep],
                totalDurationMilliseconds: 1000,
                actorRoleTitle: "Reviewer"
            )
        )
        let mainResponseID = UUID()
        let mainEvent = AgentSessionEvent(
            id: mainResponseID,
            sessionID: sessionID,
            actorTag: .mainAgent,
            timestamp: t2,
            payload: .agentResponseEmitted(
                responsePreview: "Consolidated plan",
                blobReference: nil,
                hasActionablePlan: true,
                actorRoleTitle: "Orchestrator"
            )
        )

        try await store.appendEvent(userEvent)
        try await store.appendEvent(subagentEvent)
        try await store.appendEvent(mainEvent)
        try await catalog.recordInteractiveOutcome(
            sessionID: sessionID,
            actorTag: .mainAgent,
            messageID: mainResponseID,
            outcome: .planConfirmed
        )

        let unified = try await catalog.loadUnifiedGroupConversationHistory(
            sessionID: sessionID,
            agents: [.mainAgent, .subAgent(index: 1)]
        )

        #expect(unified.count == 3)
        #expect(unified[0].role == .user)
        #expect(unified[1].actorTag == .subAgent(index: 1))
        #expect(unified[1].actorRoleTitle == "Reviewer")
        #expect(unified[1].executionSteps.count == 1)
        #expect(unified[1].executionSteps[0].actorTag == .subAgent(index: 1))
        #expect(unified[1].executionSteps[0].startedAt == saStepStart)
        #expect(unified[1].executionSteps[0].completedAt == saStepEnd)
        #expect(unified[1].executionSteps[0].diffStat == AgentDiffLineStat(addedLines: 4, deletedLines: 1))
        #expect(unified[2].actorTag == .mainAgent)
        #expect(unified[2].interactiveOutcome == .planConfirmed)
    }
}
