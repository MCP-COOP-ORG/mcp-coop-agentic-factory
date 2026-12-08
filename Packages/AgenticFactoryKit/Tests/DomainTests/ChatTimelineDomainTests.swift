// ABOUTME: DomainTests/ChatTimelineDomainTests.swift
// ROLE: Модульные тесты доменных моделей группового чата, телеметрии шагов, отката и оценок ходов.
// BOUNDARIES: Проверяет только чистую доменную логику без UI и файлового ввода-вывода.
// CONTEXT: Покрывает Codable round-trip, безопасный дефолт отката и метаданные экземпляров агентов.

@testable import Domain
import Foundation
import Testing

@Suite("Chat Timeline Domain Models & Anchor Rail")
struct ChatTimelineDomainTests {
    @Test
    func `ConversationMessage round-trips agent metadata and interactiveOutcome`() throws {
        let reviewerID = AgentInstanceID(roleSlug: "reviewer", ordinal: 1)
        let outcome = ConversationInteractiveOutcome.grillSummary(rows: [
            ConversationGrillAnswerRow(question: "Target scope?", selectedAnswer: "FeatureChat")
        ])
        let original = ConversationMessage(
            role: .agent,
            text: "Done",
            actorTag: reviewerID,
            actorRoleTitle: "Reviewer",
            interactiveOutcome: outcome
        )

        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(ConversationMessage.self, from: data)

        #expect(decoded.actorTag == reviewerID)
        #expect(decoded.actorRoleTitle == "Reviewer")
        #expect(decoded.interactiveOutcome == outcome)
    }

    @Test
    func `ConversationAgentStepItem round-trips telemetry timestamps and agent identity`() throws {
        let explorerID = AgentInstanceID(roleSlug: "explorer", ordinal: 1)
        let start = Date(timeIntervalSince1970: 1_700_000_100)
        let end = Date(timeIntervalSince1970: 1_700_000_102)
        let telemetryStep = ConversationAgentStepItem(
            kind: .tool(.editFile),
            title: "Edit File",
            targetLabel: "Chat.swift",
            diffStat: AgentDiffLineStat(addedLines: 12, deletedLines: 3),
            durationMilliseconds: 2000,
            status: .succeeded,
            actorTag: explorerID,
            startedAt: start,
            completedAt: end
        )
        let encoded = try JSONEncoder().encode(telemetryStep)
        let decoded = try JSONDecoder().decode(ConversationAgentStepItem.self, from: encoded)
        #expect(decoded.actorTag == explorerID)
        #expect(decoded.startedAt == start)
        #expect(decoded.completedAt == end)
        #expect(decoded.diffStat == AgentDiffLineStat(addedLines: 12, deletedLines: 3))
    }

    @Test
    func `Undo confirmation always defaults revertFileChanges to false even with file changes`() {
        let state = ConversationUndoConfirmationState(
            messageID: UUID(),
            promptText: "Fix bug",
            hasFileChangesFromTurnOnward: true
        )
        #expect(state.hasFileChangesFromTurnOnward == true)
        #expect(state.revertFileChanges == false)
    }

    @Test
    func `AgentTurnTaskRating and agentTurnRated event encode and decode cleanly`() throws {
        let implementerID = AgentInstanceID(roleSlug: "implementer", ordinal: 2)
        let targetID = UUID()
        let event = AgentSessionEvent(
            sessionID: UUID(),
            actorTag: implementerID,
            payload: .agentTurnRated(targetMessageID: targetID, rating: .positive)
        )
        let data = try JSONEncoder().encode(event)
        let decoded = try JSONDecoder().decode(AgentSessionEvent.self, from: data)
        #expect(decoded.actorTag == implementerID)
        #expect(decoded.payload == .agentTurnRated(targetMessageID: targetID, rating: .positive))

        let clearedEvent = AgentSessionEvent(
            sessionID: event.sessionID,
            actorTag: implementerID,
            payload: .agentTurnRated(targetMessageID: targetID, rating: nil)
        )
        let clearedData = try JSONEncoder().encode(clearedEvent)
        let decodedCleared = try JSONDecoder().decode(AgentSessionEvent.self, from: clearedData)
        #expect(decodedCleared.payload == .agentTurnRated(targetMessageID: targetID, rating: nil))
    }
}
