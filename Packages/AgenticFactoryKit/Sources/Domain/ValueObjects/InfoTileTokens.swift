// ABOUTME: Domain/ValueObjects/InfoTileTokens.swift
// ROLE: Синтаксические токены, типы сущностей, режимы закрепления и категории тегов информационной плитки.
// BOUNDARIES: Запрещены зависимости от SwiftUI/AppKit и реализация списков/коллекций InfoTileListState.
// CONTEXT: .context/entities/modules/mod-domain.md

import Foundation

/// Единые синтаксические токены форматирования кода сущности, текстовых тегов и списков в тултипе.
package enum InfoTileSyntaxTokens: Sendable {
    package static let codeOpeningBracket = "["
    package static let codeClosingBracket = "]"
    package static let tagValueColon = ":"
    package static let tooltipBulletPrefix = "• "
    // periphery:ignore
    package static let tooltipLineSeparator = "\n"

    /// Нормализует короткий код сущности в формат `[CODE]` (`MA` -> `[MA]`, `[MCP]` -> `[MCP]`).
    package static func formatBracketedCode(_ rawCode: String) -> String {
        let trimmed = rawCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return ""
        }
        let withoutLeading = trimmed.hasPrefix(codeOpeningBracket)
            ? String(trimmed.dropFirst(codeOpeningBracket.count))
            : trimmed
        let core = withoutLeading.hasSuffix(codeClosingBracket)
            ? String(withoutLeading.dropLast(codeClosingBracket.count))
            : withoutLeading
        let cleanCore = core.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanCore.isEmpty else {
            return ""
        }
        return "\(codeOpeningBracket)\(cleanCore)\(codeClosingBracket)"
    }
}

/// Тип сущности, определяющий иконку и акцентный цвет плитки.
package enum InfoTileKind: String, Sendable, Equatable, Hashable, CaseIterable {
    case agent
    case hook
    case mcp
    case model
    case skill
    case context
    case telemetry
    case generic
}

/// Режим управления булавкой закрепления (`Pin`) в левой рельсе плитки.
package enum InfoTilePinMode: Sendable, Equatable, Hashable {
    /// Плитка не использует булавку.
    // periphery:ignore
    case none
    /// Жёстко закреплённая наверху плитка с заблокированной булавкой.
    case pinnedLocked
    /// Пользовательская булавка, которую можно переключать кликом.
    case configurable(isPinned: Bool)

    /// Признак того, что плитка закреплена в верхней зоне списка.
    // periphery:ignore
    package var isPinned: Bool {
        switch self {
        case .none:
            false
        case .pinnedLocked:
            true
        case let .configurable(isPinned):
            isPinned
        }
    }

    /// Признак жёсткой блокировки позиции.
    // periphery:ignore
    package var isLocked: Bool {
        if case .pinnedLocked = self {
            return true
        }
        return false
    }

    /// Признак интерактивности булавки.
    // periphery:ignore
    package var isInteractive: Bool {
        if case .configurable = self {
            return true
        }
        return false
    }

    /// Переключает состояние булавки для `.configurable`.
    // periphery:ignore
    package func toggled() -> InfoTilePinMode {
        switch self {
        case .none, .pinnedLocked:
            self
        case let .configurable(isPinned):
            .configurable(isPinned: !isPinned)
        }
    }
}

/// Статус выполнения плитки (кольцо с иконкой в правом верхнем слоте).
package enum InfoTileStatus: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case warning
    case error
}

/// Категория чипа-тега второй строки плитки.
package enum InfoTileTagCategory: String, Sendable, Equatable, Hashable, CaseIterable {
    case scopeLocal
    case scopeGlobal
    case skills
    case hooks
    case mcp
    case scripts
    case events
    case commands
    case resources
    case tokens
    case inputTokens
    case cachedTokens
    case outputTokens
    case duration
    case rules
    case suites
    case files
    case modules
    case models
    case relations
    case symbols
}
