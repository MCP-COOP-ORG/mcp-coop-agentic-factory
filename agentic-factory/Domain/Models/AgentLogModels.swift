//
//  AgentLogModels.swift
//  MCP Coop: Agentic Factory
//  Domain/Models
//  Чистые доменные модели потока логов работы ИИ-агента: уровни важности и записи логов (Clean Architecture / SRP / Sendable)
//

import Foundation

/// Категории (уровни важности) записей в потоке логов агента (`Logs`).
/// Чистая доменная модель без привязки к UI-фреймворкам (`SwiftUI` / `AppKit`).
nonisolated public enum AgentLogLevel: String, Sendable, Equatable, Hashable, Codable, CaseIterable, Identifiable {
    /// Успешно завершённый шаг пайплайна или инструментальная проверка.
    case success
    /// Информационное событие выполнения задачи.
    case info
    /// Некритичное предупреждение, требующее внимания.
    case warning
    /// Ошибка выполнения инструмента, сборки или теста.
    case error

    public var id: String { rawValue }
}

/// Доменная модель отдельной записи в потоке логов работы ИИ-агента (`AgentLogs`).
public struct AgentLogEntry: InspectorCriterionAssociable, Sendable, Equatable {
    public let id: UUID
    public let level: AgentLogLevel
    public let actorTag: AgentActorTag
    public let message: String

    public var criterion: AgentLogLevel { level }

    public init(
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
}
