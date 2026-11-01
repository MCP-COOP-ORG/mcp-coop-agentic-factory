//
//  AgentActorModels.swift
//  MCP Coop: Agentic Factory
//  Domain/Models
//  Единая доменная модель роли и идентификации ИИ-агента (`[MA]`, `[SA-1]`, `[SA-2]`), переиспользуемая в Workspace и Inspector (Clean Architecture / SRP / DRY / Sendable)
//

import Foundation

/// Роль и идентификатор ИИ-агента в фабрике:
/// главный агент-оркестратор (`[MA]`) или выделенный саб-агент (`[SA-N]`).
/// Переиспользуется как в сессиях `Workspace`, так и в общем потоке `AgentLogs` (100% DRY).
public enum AgentActorTag: Sendable, Equatable, Hashable, Identifiable {
    /// Главный агент-оркестратор (`Main Agent` -> `[MA]`).
    case mainAgent
    /// Выделенный саб-агент с порядковым индексом (`Sub-Agent` -> `[SA-1]`, `[SA-2]` и т.д.).
    case subAgent(index: Int)

    /// Префикс главного агента (`MA`).
    nonisolated public static let mainAgentCode = "MA"
    /// Префикс саб-агента (`SA`).
    nonisolated public static let subAgentCodePrefix = "SA"

    /// Стандартный набор агентов рабочей области по умолчанию (`[MA]`, `[SA-1]`, `[SA-2]`).
    nonisolated public static let defaultWorkspaceAgents: [AgentActorTag] = [
        .mainAgent,
        .subAgent(index: 1),
        .subAgent(index: 2)
    ]

    nonisolated public var id: String { code }

    /// Короткий код агента без скобок (`MA` или `SA-1`).
    nonisolated public var code: String {
        switch self {
        case .mainAgent:
            return Self.mainAgentCode
        case let .subAgent(index):
            return "\(Self.subAgentCodePrefix)-\(max(1, index))"
        }
    }

    /// Бейдж агента в квадратных скобках без двоеточия (`[MA]` или `[SA-1]`) — для списка агентов и разделителя секций `Workspace`.
    nonisolated public var bracketedBadge: String {
        "[\(code)]"
    }

    /// Отформатированный бейдж агента в квадратных скобках с двоеточием (`[MA]:` или `[SA-1]:`) — для префикса карточек в `AgentLogs`.
    nonisolated public var formattedBadge: String {
        "\(bracketedBadge):"
    }
}
