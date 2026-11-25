// ABOUTME: DomainTests/ChatConveyorModelsTests.swift
// ROLE: Юнит-тесты доменных моделей конвейерного чата, обратной совместимости JSONL и событий ошибок хода.
// BOUNDARIES: Без UI-зависимостей и файлового ввода-вывода; только Swift Testing и Foundation.
// CONTEXT: Модуль DomainTests пакета AgenticFactoryKit.

@testable import Domain
import Foundation
import Testing

@Suite("ChatConveyorModels & JSONL Compatibility")
struct ChatConveyorModelsTests {
    @Test
    func `Legacy ConversationMessage JSON decodes with nil conveyor fields`() throws {
        let id = UUID()
        let timestamp = Date(timeIntervalSince1970: 1_763_200_000)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let legacyPayload: [String: Any] = [
            "id": id.uuidString,
            "role": "user",
            "text": "Legacy prompt",
            "timestamp": ISO8601DateFormatter().string(from: timestamp)
        ]
        let data = try JSONSerialization.data(withJSONObject: legacyPayload)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let decoded = try decoder.decode(ConversationMessage.self, from: data)
        #expect(decoded.id == id)
        #expect(decoded.role == .user)
        #expect(decoded.text == "Legacy prompt")
        #expect(decoded.deliveryStatus == nil)
        #expect(decoded.turnError == nil)
        #expect(decoded.reasoningSummary == nil)
    }

    @Test
    func `ConversationMessage with systemStatus and turnError round-trips via Codable`() throws {
        let sourceID = UUID()
        let errorInfo = ConversationTurnErrorInfo(
            title: "Request timed out",
            detail: "HTTP 504",
            isCancellation: false,
            sourceUserMessageID: sourceID,
            actorTag: .mainAgent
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
            actorTag: .mainAgent
        )
        let eventWithUser = AgentSessionEvent(
            sessionID: sessionID,
            actorTag: .mainAgent,
            payload: .turnFailedOrCancelled(userEventID: userID, error: errorInfo)
        )
        let eventWithoutUser = AgentSessionEvent(
            sessionID: sessionID,
            actorTag: .mainAgent,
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
    func `ConversationTurnErrorInfo decodes minimal JSON with safe defaults and all PromptTurnDeliveryStatus cases round-trip`(
    ) throws {
        let minimalJSON = #"{"title":"Legacy error"}"#
        let minimalData = try #require(minimalJSON.data(using: .utf8))
        let decodedError = try JSONDecoder().decode(ConversationTurnErrorInfo.self, from: minimalData)
        #expect(decodedError.title == "Legacy error")
        #expect(decodedError.detail == nil)
        #expect(decodedError.isCancellation == false)
        #expect(decodedError.sourceUserMessageID == nil)
        #expect(decodedError.actorTag == .mainAgent)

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
            actorTag: .mainAgent,
            payload: .stickyModeChanged(mode: activeMode)
        )
        let clearedEvent = AgentSessionEvent(
            sessionID: sessionID,
            actorTag: .mainAgent,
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
