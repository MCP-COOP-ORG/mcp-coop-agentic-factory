// ABOUTME: Domain/Entities/HarnessTokensAndScope.swift
// ROLE: Токены, области видимости (Scope), типы сущностей, события хуков и транспорты MCP харнеса.
// BOUNDARIES: Запрещены парсинг Markdown, сетевые сокеты и файловые сканеры.
// CONTEXT: .context/entities/modules/mod-domain.md

import Foundation

/// Централизованный реестр синтаксических констант, бейджей и метрик домена харнеса.
package enum HarnessTokens: Sendable {
    package static let ruleCodeBadge = "RULE"
    package static let skillCodeBadge = "SKILL"
    package static let localScopeBadgeText = "Local"
    package static let globalScopeBadgeText = "Global"

    package static let stdioTransportLabel = "Stdio"
    package static let httpTransportLabel = "HTTP"
    package static let idComponentSeparator = ":"
    package static let spaceSeparator = " "
    package static let commaSeparator = ", "

    package static let charsPerTokenEstimate: Int = 4
    package static let minEstimatedTokens: Int = 1

    // periphery:ignore
    package static let tooltipSourcePrefix = "Source: "
    // periphery:ignore
    package static let tooltipPluginPrefix = "Plugin: "
    package static let tooltipCompatibilityPrefix = "Compatibility: "
    package static let tooltipAllowedToolsPrefix = "Allowed Tools: "
    package static let tooltipGroupPrefix = "Group: "
    package static let tooltipMatchersPrefix = "Matchers: "
    package static let tooltipTimeoutsPrefix = "Timeouts (s): "
    package static let tooltipTransportPrefix = "Transport: "
    package static let tooltipEndpointPrefix = "Endpoint: "
    package static let tooltipEnvironmentKeysPrefix = "Env Keys: "
    package static let tooltipSectionsHeader = "Sections:"
    package static let tooltipCommandsHeader = "Commands:"

    package static let xmlAmpersandRaw = "&"
    package static let xmlAmpersandEscaped = "&amp;"
    package static let xmlLessThanRaw = "<"
    package static let xmlLessThanEscaped = "&lt;"
    package static let xmlGreaterThanRaw = ">"
    package static let xmlGreaterThanEscaped = "&gt;"
    package static let xmlDoubleQuoteRaw = "\""
    package static let xmlDoubleQuoteEscaped = "&quot;"
    package static let xmlSingleQuoteRaw = "'"
    package static let xmlSingleQuoteEscaped = "&apos;"

    /// Оценивает вес произвольного UTF-8 текста в токенах.
    package static func estimateTokens(for text: String) -> Int {
        guard !text.isEmpty else { return 0 }
        return max(
            minEstimatedTokens,
            (text.utf8.count + charsPerTokenEstimate - 1) / charsPerTokenEstimate
        )
    }

    /// Экранирует спецсимволы XML для безопасной вставки в разметку.
    package static func escapeXML(_ text: String) -> String {
        text
            .replacingOccurrences(of: xmlAmpersandRaw, with: xmlAmpersandEscaped)
            .replacingOccurrences(of: xmlLessThanRaw, with: xmlLessThanEscaped)
            .replacingOccurrences(of: xmlGreaterThanRaw, with: xmlGreaterThanEscaped)
            .replacingOccurrences(of: xmlDoubleQuoteRaw, with: xmlDoubleQuoteEscaped)
            .replacingOccurrences(of: xmlSingleQuoteRaw, with: xmlSingleQuoteEscaped)
    }
}

/// Источник обнаружения сущности харнеса: локальная папка проекта или глобальный профиль.
package enum HarnessScope: String, Codable, Sendable, Equatable, Hashable, CaseIterable, Identifiable {
    case local
    case global

    package var id: String {
        rawValue
    }

    package var displayBadgeText: String {
        switch self {
        case .local:
            HarnessTokens.localScopeBadgeText
        case .global:
            HarnessTokens.globalScopeBadgeText
        }
    }

    package var tagCategory: InfoTileTagCategory {
        switch self {
        case .local:
            .scopeLocal
        case .global:
            .scopeGlobal
        }
    }

    package var sortPriority: Int {
        switch self {
        case .local:
            0
        case .global:
            1
        }
    }
}

/// Канонический тип сущности харнеса.
package enum HarnessEntityKind: String, Codable, Sendable, Equatable, Hashable, CaseIterable, Identifiable {
    case rule
    case skill
    case hookEvent = "hook"
    case mcpServer = "mcp"

    package var id: String {
        rawValue
    }

    package var tileKind: InfoTileKind {
        switch self {
        case .rule, .skill:
            .skill
        case .hookEvent:
            .hook
        case .mcpServer:
            .mcp
        }
    }

    package var codeBadge: String? {
        switch self {
        case .rule:
            HarnessTokens.ruleCodeBadge
        case .skill:
            HarnessTokens.skillCodeBadge
        case .hookEvent, .mcpServer:
            nil
        }
    }

    private enum SortPriority {
        static let rule = 0
        static let skill = 1
        static let hookEvent = 2
        static let mcpServer = 3
    }

    package var sortPriority: Int {
        switch self {
        case .rule:
            SortPriority.rule
        case .skill:
            SortPriority.skill
        case .hookEvent:
            SortPriority.hookEvent
        case .mcpServer:
            SortPriority.mcpServer
        }
    }
}

/// Канонические события жизненного цикла агента, поддерживаемые в hooks.json.
package enum HarnessHookLifecycleEvent: String, Codable, Sendable, Equatable, Hashable, CaseIterable, Identifiable {
    case sessionStart = "SessionStart"
    case userPromptSubmit = "UserPromptSubmit"
    case preInvocation = "PreInvocation"
    case preToolUse = "PreToolUse"
    case postToolUse = "PostToolUse"
    case postInvocation = "PostInvocation"
    case stop = "Stop"

    package var id: String {
        rawValue
    }

    private enum SortOrder {
        static let sessionStart = 0
        static let userPromptSubmit = 1
        static let preInvocation = 2
        static let preToolUse = 3
        static let postToolUse = 4
        static let postInvocation = 5
        static let stop = 6
    }

    package var lifecycleSortOrder: Int {
        switch self {
        case .sessionStart:
            SortOrder.sessionStart
        case .userPromptSubmit:
            SortOrder.userPromptSubmit
        case .preInvocation:
            SortOrder.preInvocation
        case .preToolUse:
            SortOrder.preToolUse
        case .postToolUse:
            SortOrder.postToolUse
        case .postInvocation:
            SortOrder.postInvocation
        case .stop:
            SortOrder.stop
        }
    }
}

/// Конфигурация транспорта обнаруженного MCP-сервера.
package enum HarnessMCPTransportKind: Codable, Sendable, Equatable, Hashable {
    case stdio(command: String, args: [String])
    case streamableHTTP(url: String)

    package var shortLabel: String {
        switch self {
        case .stdio:
            HarnessTokens.stdioTransportLabel
        case .streamableHTTP:
            HarnessTokens.httpTransportLabel
        }
    }

    package var endpointDescription: String {
        switch self {
        case let .stdio(command, args):
            if args.isEmpty {
                return command
            }
            return ([command] + args).joined(separator: HarnessTokens.spaceSeparator)
        case let .streamableHTTP(url):
            return url
        }
    }
}
