// ABOUTME: Domain/Entities/AgentLogModels.swift
// ROLE: Доменные модели потока логов работы ИИ-агента (AgentLogLevel, AgentLogEntry).
// BOUNDARIES: Запрещены платформенные зависимости AppKit/SwiftUI и форматирование дат для UI.
// CONTEXT: .context/entities/modules/mod-domain.md

package import Foundation

/// Категории (уровни важности) записей в потоке диагностических логов агента.
package enum AgentLogLevel: String, Sendable, Equatable, Hashable, Codable, CaseIterable, Identifiable {
    case success
    case info
    case warning
    case error

    package var id: String { rawValue }
}

/// Доменная модель отдельной записи в потоке логов работы ИИ-агента.
package struct AgentLogEntry: InspectorCriterionAssociable, Sendable, Equatable {
    package let id: UUID
    package let level: AgentLogLevel
    package let actorTag: AgentActorTag
    package let message: String

    package var criterion: AgentLogLevel { level }

    package init(
        id: UUID = UUID(),
        level: AgentLogLevel,
        actorTag: AgentActorTag,
        message: String
    ) {
        self.id = id
        self.level = level
        self.actorTag = actorTag
        self.message = message
    }

    /// Создаёт запись лога из сериализуемой записи лога рантайма.
    package init(runtimeRecord: AgentRuntimeLogRecord) {
        self.init(
            id: runtimeRecord.id,
            level: runtimeRecord.level,
            actorTag: runtimeRecord.actorTag,
            message: runtimeRecord.message
        )
    }
}
