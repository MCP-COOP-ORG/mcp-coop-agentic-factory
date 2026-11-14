// ABOUTME: Domain/ValueObjects/InfoTileTokens.swift
// ROLE: Синтаксические токены, типы сущностей, режимы закрепления и категории тегов информационной плитки.
// BOUNDARIES: Запрещены зависимости от SwiftUI/AppKit и реализация списков/коллекций InfoTileListState.
// CONTEXT: .context/entities/modules/mod-domain.md

import Foundation

/// Единые синтаксические токены форматирования кода сущности, текстовых тегов и списков в тултипе.
package enum InfoTileSyntaxTokens: Sendable {
    package static let codeOpeningBracket = "["
    package static let codeClosingBracket = "]"
    package static let tagCountOpeningParenthesis = "("
    package static let tagCountClosingParenthesis = ")"
    package static let tagValueColon = ":"
    package static let metadataBulletSeparator = " • "
    package static let tooltipBulletPrefix = "• "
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

    /// Форматирует счётчик элементов колонки в скобках: `3` -> `"(3)"`.
    package static func formatCountSuffix(_ count: Int) -> String {
        "\(tagCountOpeningParenthesis)\(max(0, count))\(tagCountClosingParenthesis)"
    }

    /// Форматирует текстовый тег второй строки: `"Skills (3)"`, `"Tokens: 128K"` или `"Flutter"`.
    package static func formatTagText(
        label: String,
        count: Int? = nil,
        valueText: String? = nil
    ) -> String {
        let cleanLabel = label.trimmingCharacters(in: .whitespacesAndNewlines)
        if let valueText {
            let cleanValue = valueText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleanValue.isEmpty {
                return "\(cleanLabel)\(tagValueColon) \(cleanValue)"
            }
        }
        if let count {
            return "\(cleanLabel) \(tagCountOpeningParenthesis)\(max(0, count))\(tagCountClosingParenthesis)"
        }
        return cleanLabel
    }

    /// Формирует многострочный текст нативного тултипа из списка элементов тега.
    package static func formatTooltipList(_ items: [String]) -> String? {
        let nonEmpty = items
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !nonEmpty.isEmpty else {
            return nil
        }
        return nonEmpty
            .map { "\(tooltipBulletPrefix)\($0)" }
            .joined(separator: tooltipLineSeparator)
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
    case none
    /// Жёстко закреплённая наверху плитка с заблокированной булавкой.
    case pinnedLocked
    /// Пользовательская булавка, которую можно переключать кликом.
    case configurable(isPinned: Bool)

    /// Признак того, что плитка закреплена в верхней зоне списка.
    package var isPinned: Bool {
        switch self {
        case .none:
            return false
        case .pinnedLocked:
            return true
        case let .configurable(isPinned):
            return isPinned
        }
    }

    /// Признак жёсткой блокировки позиции.
    package var isLocked: Bool {
        if case .pinnedLocked = self {
            return true
        }
        return false
    }

    /// Признак интерактивности булавки.
    package var isInteractive: Bool {
        if case .configurable = self {
            return true
        }
        return false
    }

    /// Отображается ли иконка булавки.
    package var showsPinControl: Bool {
        switch self {
        case .none:
            return false
        case .pinnedLocked, .configurable:
            return true
        }
    }

    /// Переключает состояние булавки для `.configurable`.
    package func toggled() -> InfoTilePinMode {
        switch self {
        case .none, .pinnedLocked:
            return self
        case let .configurable(isPinned):
            return .configurable(isPinned: !isPinned)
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
