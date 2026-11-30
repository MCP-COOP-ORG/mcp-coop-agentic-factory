// ABOUTME: Domain/ValueObjects/AgentActorTag.swift
// ROLE: Единая доменная модель роли и идентификатора агента (MA, SA-1..N) с парсингом и бейджами.
// BOUNDARIES: Запрещены сервисные реестры рантайма и UI-зависимости.
// CONTEXT: Типизированный идентификатор роли агента (главный агент или саб-агент) для маршрутизации событий.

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

    private enum SampleIndex {
        static let first = 1
        static let second = 2
        static let third = 3
    }

    /// Образцовый отряд агентов для тестов и спавна ([MA], [SA-1], [SA-2], [SA-3]).
    package static let sampleMultiAgentSquad: [AgentActorTag] = [
        .mainAgent,
        .subAgent(index: SampleIndex.first),
        .subAgent(index: SampleIndex.second),
        .subAgent(index: SampleIndex.third)
    ]

    package var id: String {
        code
    }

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
            Self.mainAgentCode
        case let .subAgent(index):
            "\(Self.subAgentCodePrefix)\(Self.subAgentCodeSeparator)\(max(1, index))"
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
            .pinnedLocked
        case .subAgent:
            .configurable(isPinned: false)
        }
    }

    /// Название роли по умолчанию без привязки к локализации.
    package var defaultRoleTitle: String {
        switch self {
        case .mainAgent:
            Self.defaultMainAgentRoleTitle
        case let .subAgent(index):
            "\(Self.defaultSubAgentFallbackRolePrefix) \(max(1, index))"
        }
    }
}
