// ABOUTME: DomainTests/ChatConveyorModelsTests.swift
// ROLE: Юнит-тесты доменных моделей конвейерного чата, сериализации JSONL и событий ошибок хода.
// BOUNDARIES: Без UI-зависимостей и файлового ввода-вывода; только Swift Testing и Foundation.
// CONTEXT: Модуль DomainTests пакета AgenticFactoryKit.

@testable import Domain
import Foundation
import Testing

@Suite("ChatConveyorModels & JSONL Serialization")
struct ChatConveyorModelsTests {
    @Test
    func `ConversationMessage with systemStatus and turnError round-trips via Codable`() throws {
        let sourceID = UUID()
        let errorInfo = ConversationTurnErrorInfo(
            title: "Request timed out",
            detail: "HTTP 504",
            isCancellation: false,
            sourceUserMessageID: sourceID,
            actorTag: .defaultRoot
        )
        let message = ConversationMessage(
            role: .systemStatus,
            text: errorInfo.title,
            deliveryStatus: .failed,
            turnError: errorInfo,
            reasoningSummary: "Checked workspace first."
        )

        let data = try JSONEncoder().encode(message)
        let decoded = try JSONDecoder().decode(ConversationMessage.self, from: data)
        #expect(decoded.role == .systemStatus)
        #expect(decoded.deliveryStatus == .failed)
        #expect(decoded.turnError == errorInfo)
        #expect(decoded.reasoningSummary == "Checked workspace first.")
    }

    @Test
    func `AgentSessionEventPayload.turnFailedOrCancelled round-trips with and without userEventID`() throws {
        let sessionID = UUID()
        let userID = UUID()
        let errorInfo = ConversationTurnErrorInfo(
            title: "Stopped by user",
            isCancellation: true,
            sourceUserMessageID: userID,
            actorTag: .defaultRoot
        )
        let eventWithUser = AgentSessionEvent(
            sessionID: sessionID,
            actorTag: .defaultRoot,
            payload: .turnFailedOrCancelled(userEventID: userID, error: errorInfo)
        )
        let eventWithoutUser = AgentSessionEvent(
            sessionID: sessionID,
            actorTag: .defaultRoot,
            payload: .turnFailedOrCancelled(userEventID: nil, error: errorInfo)
        )

        let encoded1 = try JSONEncoder().encode(eventWithUser)
        let decoded1 = try JSONDecoder().decode(AgentSessionEvent.self, from: encoded1)
        #expect(decoded1 == eventWithUser)

        let encoded2 = try JSONEncoder().encode(eventWithoutUser)
        let decoded2 = try JSONDecoder().decode(AgentSessionEvent.self, from: encoded2)
        #expect(decoded2 == eventWithoutUser)
    }

    @Test
    func `ConversationTurnErrorInfo and PromptTurnDeliveryStatus round-trip cleanly`() throws {
        let errorInfo = ConversationTurnErrorInfo(
            title: "Execution failed",
            detail: "Exit code 1",
            isCancellation: false,
            sourceUserMessageID: nil,
            actorTag: AgentInstanceID(roleSlug: "implementer", ordinal: 1)
        )
        let encodedError = try JSONEncoder().encode(errorInfo)
        let decodedError = try JSONDecoder().decode(ConversationTurnErrorInfo.self, from: encodedError)
        #expect(decodedError == errorInfo)

        for status in PromptTurnDeliveryStatus.allCases {
            let encoded = try JSONEncoder().encode(status)
            let decoded = try JSONDecoder().decode(PromptTurnDeliveryStatus.self, from: encoded)
            #expect(decoded == status)
        }
    }

    @Test
    func `AgentSessionEventPayload.stickyModeChanged round-trips both active and cleared modes`() throws {
        let sessionID = UUID()
        let activeMode = SessionStickySlashMode(
            commandKind: .grillMe,
            slug: "grill-me",
            activatedAtTurnMessageID: UUID(),
            blocksMutatingTools: true
        )
        let activeEvent = AgentSessionEvent(
            sessionID: sessionID,
            actorTag: .defaultRoot,
            payload: .stickyModeChanged(mode: activeMode)
        )
        let clearedEvent = AgentSessionEvent(
            sessionID: sessionID,
            actorTag: .defaultRoot,
            payload: .stickyModeChanged(mode: nil)
        )

        let decodedActive = try JSONDecoder().decode(
            AgentSessionEvent.self,
            from: JSONEncoder().encode(activeEvent)
        )
        let decodedCleared = try JSONDecoder().decode(
            AgentSessionEvent.self,
            from: JSONEncoder().encode(clearedEvent)
        )
        #expect(decodedActive == activeEvent)
        #expect(decodedCleared == clearedEvent)
    }
}
