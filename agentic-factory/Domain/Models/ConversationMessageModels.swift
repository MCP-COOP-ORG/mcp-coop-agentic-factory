//
//  ConversationMessageModels.swift
//  MCP Coop: Agentic Factory
//  Domain/Models
//  Чистые доменные модели сообщений потока диалога между пользователем и агентом (Clean Architecture / Sendable)
//

import Foundation

/// Роль автора сообщения в потоке диалога рабочей области.
public enum ConversationMessageRole: String, Sendable, Equatable, Codable, CaseIterable {
    /// Сообщение (промпт), отправленное пользователем из `PromptComposer`.
    case user
    /// Ответ или потоковый вывод агента в `AgentOutput`.
    case agent
}

/// Неизменяемая доменная сущность одного сообщения в потоке вывода диалога (`Features.AgentOutput`).
public struct ConversationMessage: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let role: ConversationMessageRole
    public var text: String
    public var isStreaming: Bool

    public init(
        id: UUID = UUID(),
        role: ConversationMessageRole,
        text: String,
        isStreaming: Bool = false
    ) {
        self.id = id
        self.role = role
        self.text = text
        self.isStreaming = isStreaming
    }
}

public extension String {
    /// Возвращает текст без крайних пробелов и переносов строк (`DRY` для `Domain`, `Core` и `Features`).
    nonisolated var trimmedNonEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
