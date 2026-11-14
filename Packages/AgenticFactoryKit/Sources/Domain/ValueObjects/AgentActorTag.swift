// ABOUTME: Domain/ValueObjects/AgentActorTag.swift
// ROLE: Единая доменная модель роли и идентификатора агента (MA, SA-1..N) с парсингом и бейджами.
// BOUNDARIES: Запрещены сервисные реестры рантайма и UI-зависимости.
// CONTEXT: .context/entities/modules/mod-domain.md

import Foundation

/// Роль и идентификатор ИИ-агента в фабрике: главный оркестратор ([MA]) или выделенный саб-агент ([SA-N]).
package enum AgentActorTag: Sendable, Equatable, Hashable, Identifiable, Codable {
    /// Главный агент-оркестратор (Main Agent -> [MA]).
    case mainAgent
    /// Выделенный саб-агент с порядковым индексом (Sub-Agent -> [SA-1], [SA-2]...).
    case subAgent(index: Int)

    package static let mainAgentCode = "MA"
    package static let subAgentCodePrefix = "SA"
    package static let subAgentCodeSeparator = "-"
    package static let defaultMainAgentRoleTitle = "Orchestrator"
    package static let defaultSubAgentFallbackRolePrefix = "Worker"

    /// Стандартный набор агентов рабочей области: 1 главный агент [MA].
    package static let defaultWorkspaceAgents: [AgentActorTag] = [
        .mainAgent
    ]

    /// Образцовый отряд агентов для тестов и спавна ([MA], [SA-1], [SA-2], [SA-3]).
    package static let sampleMultiAgentSquad: [AgentActorTag] = [
        .mainAgent,
        .subAgent(index: 1),
        .subAgent(index: 2),
        .subAgent(index: 3)
    ]

    package var id: String { code }

    /// Признак роли саб-агента.
    package var isSubAgent: Bool {
        if case .subAgent = self {
            return true
        }
        return false
    }

    /// Короткий код агента без скобок (MA или SA-1).
    package var code: String {
        switch self {
        case .mainAgent:
            return Self.mainAgentCode
        case let .subAgent(index):
            return "\(Self.subAgentCodePrefix)\(Self.subAgentCodeSeparator)\(max(1, index))"
        }
    }

    /// Декодирует тег агента из строкового кода или бейджа ("MA", "[MA]", "SA-1", "[SA-1]:").
    package static func parse(code rawCode: String) -> AgentActorTag? {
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

    /// Бейдж агента в квадратных скобках ([MA] или [SA-1]).
    package var bracketedBadge: String {
        InfoTileSyntaxTokens.formatBracketedCode(code)
    }

    /// Бейдж агента с двоеточием ([MA]: или [SA-1]:) для логов.
    package var formattedBadge: String {
        "\(bracketedBadge)\(InfoTileSyntaxTokens.tagValueColon)"
    }

    /// Режим закрепления по умолчанию в списке агентов.
    package var defaultPinMode: InfoTilePinMode {
        switch self {
        case .mainAgent:
            return .pinnedLocked
        case .subAgent:
            return .configurable(isPinned: false)
        }
    }

    /// Название роли по умолчанию без привязки к локализации.
    package var defaultRoleTitle: String {
        switch self {
        case .mainAgent:
            return Self.defaultMainAgentRoleTitle
        case let .subAgent(index):
            return "\(Self.defaultSubAgentFallbackRolePrefix) \(max(1, index))"
        }
    }
}
