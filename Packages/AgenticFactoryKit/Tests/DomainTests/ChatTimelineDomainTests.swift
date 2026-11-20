// ABOUTME: DomainTests/ChatTimelineDomainTests.swift
// ROLE: Модульные тесты доменных моделей группового чата, телеметрии шагов, отката и якорной шкалы.
// BOUNDARIES: Проверяет только чистую доменную логику без UI и файлового ввода-вывода.
// CONTEXT: Покрывает обратную совместимость Codable, безопасный дефолт отката и скользящее окно якорей.

import Foundation
import Testing
@testable import Domain

@Suite("Chat Timeline Domain Models & Anchor Rail")
struct ChatTimelineDomainTests {
    @Test("ConversationMessage decodes legacy JSON without actorTag, actorRoleTitle, interactiveOutcome")
    func legacyMessageDecoding() throws {
        let legacyID = UUID()
        let timestamp = Date(timeIntervalSince1970: 1_700_000_000)
        let encoder = JSONEncoder()
        let legacyJSON = """
        {
          "id": "\(legacyID.uuidString)",
          "role": "agent",
          "text": "Legacy response",
          "timestamp": \(timestamp.timeIntervalSinceReferenceDate)
        }
        """
        _ = encoder
        let data = try #require(legacyJSON.data(using: .utf8))
        let decoded = try JSONDecoder().decode(ConversationMessage.self, from: data)

        #expect(decoded.id == legacyID)
        #expect(decoded.role == .agent)
        #expect(decoded.text == "Legacy response")
        #expect(decoded.actorTag == .mainAgent)
        #expect(decoded.actorRoleTitle == nil)
        #expect(decoded.interactiveOutcome == nil)
    }

    @Test("ConversationMessage round-trips subagent metadata and interactiveOutcome")
    func messageRoundTripWithOutcome() throws {
        let outcome = ConversationInteractiveOutcome.grillSummary(rows: [
            ConversationGrillAnswerRow(question: "Target scope?", selectedAnswer: "FeatureChat")
        ])
        let original = ConversationMessage(
            role: .agent,
            text: "Done",
            actorTag: .subAgent(index: 2),
            actorRoleTitle: "Reviewer",
            interactiveOutcome: outcome
        )

        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(ConversationMessage.self, from: data)

        #expect(decoded.actorTag == .subAgent(index: 2))
        #expect(decoded.actorRoleTitle == "Reviewer")
        #expect(decoded.interactiveOutcome == outcome)
    }

    @Test("ConversationAgentStepItem decodes legacy JSON and round-trips telemetry timestamps")
    func stepItemBackwardCompatibilityAndTelemetry() throws {
        let stepID = UUID()
        let legacyJSON = """
        {
          "id": "\(stepID.uuidString)",
          "kind": { "thinking": {} },
          "title": "Reasoning",
          "status": "succeeded"
        }
        """
        let legacyData = try #require(legacyJSON.data(using: .utf8))
        let decodedLegacy = try JSONDecoder().decode(ConversationAgentStepItem.self, from: legacyData)
        #expect(decodedLegacy.actorTag == .mainAgent)
        #expect(decodedLegacy.startedAt == nil)
        #expect(decodedLegacy.completedAt == nil)

        let start = Date(timeIntervalSince1970: 1_700_000_100)
        let end = Date(timeIntervalSince1970: 1_700_000_102)
        let telemetryStep = ConversationAgentStepItem(
            kind: .tool(.editFile),
            title: "Edit File",
            targetLabel: "Chat.swift",
            diffStat: AgentDiffLineStat(addedLines: 12, deletedLines: 3),
            durationMilliseconds: 2000,
            status: .succeeded,
            actorTag: .subAgent(index: 1),
            startedAt: start,
            completedAt: end
        )
        let encoded = try JSONEncoder().encode(telemetryStep)
        let decoded = try JSONDecoder().decode(ConversationAgentStepItem.self, from: encoded)
        #expect(decoded.actorTag == .subAgent(index: 1))
        #expect(decoded.startedAt == start)
        #expect(decoded.completedAt == end)
        #expect(decoded.diffStat == AgentDiffLineStat(addedLines: 12, deletedLines: 3))
    }

    @Test("Undo confirmation always defaults revertFileChanges to false even with file changes")
    func undoConfirmationSafeDefault() {
        let state = ConversationUndoConfirmationState(
            messageID: UUID(),
            promptText: "Fix bug",
            hasFileChangesFromTurnOnward: true
        )
        #expect(state.hasFileChangesFromTurnOnward == true)
        #expect(state.revertFileChanges == false)
    }

    @Test("AgentTurnTaskRating and agentTurnRated event encode and decode cleanly")
    func agentTurnTaskRatingRoundTrip() throws {
        let targetID = UUID()
        let event = AgentSessionEvent(
            sessionID: UUID(),
            actorTag: .subAgent(index: 2),
            payload: .agentTurnRated(targetMessageID: targetID, rating: .positive)
        )
        let data = try JSONEncoder().encode(event)
        let decoded = try JSONDecoder().decode(AgentSessionEvent.self, from: data)
        #expect(decoded.actorTag == .subAgent(index: 2))
        #expect(decoded.payload == .agentTurnRated(targetMessageID: targetID, rating: .positive))

        let clearedEvent = AgentSessionEvent(
            sessionID: event.sessionID,
            actorTag: .subAgent(index: 2),
            payload: .agentTurnRated(targetMessageID: targetID, rating: nil)
        )
        let clearedData = try JSONEncoder().encode(clearedEvent)
        let decodedCleared = try JSONDecoder().decode(AgentSessionEvent.self, from: clearedData)
        #expect(decodedCleared.payload == .agentTurnRated(targetMessageID: targetID, rating: nil))
    }

    @Test("ChatAnchorRailFoldEngine handles empty, small, and folded prompt lists", arguments: [0, 1, 7, 15, 25, 55])
    func anchorRailCounts(promptCount: Int) {
        let prompts = (0..<promptCount).map { index in
            ChatAnchorRailInput(id: UUID(), preview: "Prompt \(index + 1)")
        }

        let segments = ChatAnchorRailFoldEngine.buildSegments(
            prompts: prompts,
            activeMessageID: prompts.first?.id,
            configuration: .standard
        )

        if promptCount == 0 {
            #expect(segments.isEmpty)
        } else if promptCount <= ChatAnchorRailConfiguration.defaultVisibleWindowSize {
            #expect(segments.count == promptCount)
            #expect(segments.allSatisfy {
                if case .dot = $0 { return true }
                return false
            })
        } else {
            let dotCount = segments.filter {
                if case .dot = $0 { return true }
                return false
            }.count
            #expect(dotCount == ChatAnchorRailConfiguration.defaultVisibleWindowSize)

            let totalRepresented = segments.reduce(0) { sum, segment in
                switch segment {
                case .dot:
                    return sum + 1
                case let .foldedGroup(_, _, count, _):
                    return sum + count
                }
            }
            #expect(totalRepresented == promptCount)
        }
    }

    @Test("ChatAnchorRailFoldEngine centers sliding window around active prompt in middle")
    func anchorRailSlidingWindowMiddle() {
        let prompts = (0..<35).map { index in
            ChatAnchorRailInput(id: UUID(), preview: "Prompt \(index + 1)")
        }
        let middleIndex = 17
        let segments = ChatAnchorRailFoldEngine.buildSegments(
            prompts: prompts,
            activeMessageID: prompts[middleIndex].id
        )

        let activeDots = segments.filter {
            if case .dot(_, _, let isActive) = $0 { return isActive }
            return false
        }
        #expect(activeDots.count == 1)
        if case let .dot(messageID, _, _) = activeDots.first {
            #expect(messageID == prompts[middleIndex].id)
        }

        let foldedGroups = segments.compactMap { segment -> (Int, String)? in
            if case let .foldedGroup(_, _, count, label) = segment {
                return (count, label)
            }
            return nil
        }
        #expect(!foldedGroups.isEmpty)
        #expect(foldedGroups.allSatisfy { $0.0 <= ChatAnchorRailConfiguration.defaultGroupBucketSize })
    }
}
