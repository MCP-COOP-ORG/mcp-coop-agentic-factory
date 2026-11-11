//
//  AgentActorModels.swift
//  MCP Coop: Agentic Factory
//  Domain/Models
//  Единая доменная модель роли и идентификации ИИ-агента (`[MA]`, `[SA-1]`, `[SA-2]`, `[SA-3]`), переиспользуемая в Workspace и Inspector (Clean Architecture / SRP / DRY / Sendable)
//

import Foundation

/// Роль и идентификатор ИИ-агента в фабрике:
/// главный агент-оркестратор (`[MA]`) или выделенный саб-агент (`[SA-N]`).
/// Переиспользуется как в сессиях `Workspace`, так и в общем потоке `AgentLogs` (100% DRY).
nonisolated public enum AgentActorTag: Sendable, Equatable, Hashable, Identifiable, Codable {
    /// Главный агент-оркестратор (`Main Agent` -> `[MA]`).
    case mainAgent
    /// Выделенный саб-агент с порядковым индексом (`Sub-Agent` -> `[SA-1]`, `[SA-2]` и т.д.).
    case subAgent(index: Int)

    /// Префикс главного агента (`MA`).
    nonisolated public static let mainAgentCode = "MA"
    /// Префикс саб-агента (`SA`).
    nonisolated public static let subAgentCodePrefix = "SA"
    /// Разделитель префикса и индекса саб-агента (`-` в `SA-1`).
    nonisolated public static let subAgentCodeSeparator = "-"

    /// Непереводимые технические названия ролей агентов по умолчанию в фабрике (Zero Magic Strings в Domain).
    nonisolated public static let defaultMainAgentRoleTitle = "Orchestrator"
    nonisolated public static let defaultSubAgent1RoleTitle = "Explorer"
    nonisolated public static let defaultSubAgent2RoleTitle = "Implementer"
    nonisolated public static let defaultSubAgent3RoleTitle = "Reviewer"
    nonisolated public static let defaultSubAgentFallbackRolePrefix = "Worker"

    /// Стандартный набор агентов рабочей области по умолчанию: только 1 реальный агент-оркестратор `[MA]` (AC-1).
    nonisolated public static let defaultWorkspaceAgents: [AgentActorTag] = [
        .mainAgent
    ]

    /// Образцовый отряд агентов (`[MA]`, `[SA-1]`, `[SA-2]`, `[SA-3]`) для мульти-агентных тестов и динамического спавна (AC-1, AC-7).
    nonisolated public static let sampleMultiAgentSquad: [AgentActorTag] = [
        .mainAgent,
        .subAgent(index: 1),
        .subAgent(index: 2),
        .subAgent(index: 3)
    ]

    nonisolated public var id: String { code }

    /// Признак того, что роль принадлежит выделенному саб-агенту (`[SA-N]`).
    nonisolated public var isSubAgent: Bool {
        if case .subAgent = self {
            return true
        }
        return false
    }

    /// Короткий код агента без скобок (`MA` или `SA-1`).
    nonisolated public var code: String {
        switch self {
        case .mainAgent:
            return Self.mainAgentCode
        case let .subAgent(index):
            return "\(Self.subAgentCodePrefix)\(Self.subAgentCodeSeparator)\(max(1, index))"
        }
    }

    /// Декодирует тег агента из строкового кода или бейджа (`"MA"`, `"[MA]"`, `"SA-1"`, `"[SA-1]:"`) без учёта регистра (`Zero Magic Parsing`).
    nonisolated public static func parse(code rawCode: String) -> AgentActorTag? {
        var trimmed = rawCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return nil
        }
        if trimmed.hasSuffix(InfoTileSyntaxTokens.tagValueColon) {
            trimmed = String(trimmed.dropLast(InfoTileSyntaxTokens.tagValueColon.count))
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if trimmed.hasPrefix(InfoTileSyntaxTokens.codeOpeningBracket) {
            trimmed = String(trimmed.dropFirst(InfoTileSyntaxTokens.codeOpeningBracket.count))
        }
        if trimmed.hasSuffix(InfoTileSyntaxTokens.codeClosingBracket) {
            trimmed = String(trimmed.dropLast(InfoTileSyntaxTokens.codeClosingBracket.count))
        }
        let normalized = trimmed.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !normalized.isEmpty else {
            return nil
        }
        if normalized == mainAgentCode {
            return .mainAgent
        }
        let prefixWithSeparator = "\(subAgentCodePrefix)\(subAgentCodeSeparator)"
        guard normalized.hasPrefix(prefixWithSeparator) else {
            return nil
        }
        let indexSubstring = normalized.dropFirst(prefixWithSeparator.count)
        guard let index = Int(indexSubstring),
              index >= 1,
              String(index) == String(indexSubstring) else {
            return nil
        }
        return .subAgent(index: index)
    }

    /// Бейдж агента в квадратных скобках без двоеточия (`[MA]` или `[SA-1]`) — для списка агентов и разделителя секций `Workspace`.
    nonisolated public var bracketedBadge: String {
        InfoTileSyntaxTokens.formatBracketedCode(code)
    }

    /// Отформатированный бейдж агента в квадратных скобках с двоеточием (`[MA]:` или `[SA-1]:`) — для префикса карточек в `AgentLogs`.
    nonisolated public var formattedBadge: String {
        "\(bracketedBadge)\(InfoTileSyntaxTokens.tagValueColon)"
    }

    /// Режим закрепления по умолчанию в колонке `Agents` (`[MA]` всегда жёстко закреплён наверху `.pinnedLocked`, саб-агенты — `.configurable(isPinned: false)`).
    nonisolated public var defaultPinMode: InfoTilePinMode {
        switch self {
        case .mainAgent:
            return .pinnedLocked
        case .subAgent:
            return .configurable(isPinned: false)
        }
    }

    /// Техническое имя роли агента по умолчанию (`Orchestrator`, `Explorer`, `Implementer`, `Reviewer`).
    nonisolated public var defaultRoleTitle: String {
        switch self {
        case .mainAgent:
            return Self.defaultMainAgentRoleTitle
        case let .subAgent(index):
            switch index {
            case 1:
                return Self.defaultSubAgent1RoleTitle
            case 2:
                return Self.defaultSubAgent2RoleTitle
            case 3:
                return Self.defaultSubAgent3RoleTitle
            default:
                return "\(Self.defaultSubAgentFallbackRolePrefix) \(max(1, index))"
            }
        }
    }
}
