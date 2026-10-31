//
//  AgentLogModels.swift
//  MCP Coop: Agentic Factory
//  Domain/Models
//  Чистые доменные модели потока логов работы ИИ-агента: уровни важности, теги ролей агентов и записи логов (Clean Architecture / Sendable)
//

import Foundation

/// Категории (уровни важности) записей в потоке логов агента (`Logs`).
/// Чистая доменная модель без привязки к UI-фреймворкам (`SwiftUI` / `AppKit`).
public enum AgentLogLevel: String, Sendable, Equatable, CaseIterable, Identifiable {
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

/// Роль (источник) ИИ-агента, породившего запись в потоке логов: главный агент-оркестратор (`[MA]`) или саб-агент (`[SA-N]`).
public enum AgentActorTag: Sendable, Equatable, Hashable {
    /// Главный агент-оркестратор (`Main Agent` -> `[MA]`).
    case mainAgent
    /// Выделенный саб-агент с порядковым индексом (`Sub-Agent` -> `[SA-1]`, `[SA-2]` и т.д.).
    case subAgent(index: Int)

    /// Префикс главного агента (`MA`).
    public static let mainAgentCode = "MA"
    /// Префикс саб-агента (`SA`).
    public static let subAgentCodePrefix = "SA"

    /// Короткий код агента без скобок (`MA` или `SA-1`).
    public var code: String {
        switch self {
        case .mainAgent:
            return Self.mainAgentCode
        case let .subAgent(index):
            return "\(Self.subAgentCodePrefix)-\(max(1, index))"
        }
    }

    /// Отформатированный бейдж агента в квадратных скобках с двоеточием (`[MA]:` или `[SA-1]:`).
    public var formattedBadge: String {
        "[\(code)]:"
    }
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
