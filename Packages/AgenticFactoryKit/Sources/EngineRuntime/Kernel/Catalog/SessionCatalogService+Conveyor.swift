// ABOUTME: EngineRuntime/Kernel/Catalog/SessionCatalogService+Conveyor.swift
// ROLE: Проекция финальных статусов доставки пользовательских промптов (completed/failed/cancelled) в групповой ленте.
// BOUNDARIES: Запрещены UI/AppStrings и мутации JSONL; чистая функция поверх отсортированной ленты ConversationMessage.
// CONTEXT: Выделенное расширение SessionCatalogService для удержания размера файлов в пределах лимита.

import Domain
import Foundation

extension SessionCatalogService {
    static func applyTurnFailureEvent(
        _ event: AgentSessionEvent,
        userEventID: UUID?,
        error: ConversationTurnErrorInfo,
        into messages: inout [ConversationMessage]
    ) {
        let failureStatus: PromptTurnDeliveryStatus = error.isCancellation ? .cancelled : .failed
        if let userEventID,
           let userIndex = messages.lastIndex(where: { $0.id == userEventID && $0.role == .user }) {
            messages[userIndex].deliveryStatus = failureStatus
        }
        messages.append(ConversationMessage(
            id: event.id,
            role: .systemStatus,
            text: error.title,
            timestamp: event.timestamp,
            actorTag: error.actorTag,
            turnError: error
        ))
    }

    static func projectUserDeliveryStatuses(in messages: inout [ConversationMessage]) {
        let userIndices = messages.indices.filter { messages[$0].role == .user }
        for (offset, userIndex) in userIndices.enumerated() {
            guard messages[userIndex].deliveryStatus == nil else { continue }
            let nextUserIndex = (offset + 1 < userIndices.count) ? userIndices[offset + 1] : messages.endIndex
            let userID = messages[userIndex].id
            let turnSlice = messages[userIndex ..< nextUserIndex]

            if let errorMessage = turnSlice.last(where: {
                $0.role == .systemStatus && $0.turnError != nil
                    && ($0.turnError?.sourceUserMessageID == nil || $0.turnError?.sourceUserMessageID == userID)
            }), let turnError = errorMessage.turnError {
                messages[userIndex].deliveryStatus = turnError.isCancellation ? .cancelled : .failed
            } else if turnSlice.contains(where: { $0.role == .agent && $0.actorTag.isDefaultRoot }) {
                messages[userIndex].deliveryStatus = .completed
            } else if turnSlice.contains(where: { $0.role == .agent }) {
                messages[userIndex].deliveryStatus = .completed
            }
        }
    }
}
