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
    package static let scopeTagLabel = "Scope"
    package static let skillsTagLabel = "Skills"
    package static let rulesTagLabel = "Rules"
    package static let hooksTagLabel = "Hooks"
    package static let mcpTagLabel = "MCP"
    package static let scriptsTagLabel = "Scripts"
    package static let eventsTagLabel = "Events"
    package static let commandsTagLabel = "Commands"
    package static let resourcesTagLabel = "Resources"
    package static let filesTagLabel = "Files"
    package static let tokensTagLabel = "Tokens"

    package static let stdioTransportLabel = "Stdio"
    package static let httpTransportLabel = "HTTP"
    package static let idComponentSeparator = ":"
    package static let pluginTitleSeparator = " · "
    package static let spaceSeparator = " "
    package static let commaSeparator = ", "

    package static let charsPerTokenEstimate: Int = 4
    package static let minEstimatedTokens: Int = 1
    package static let tokenThousandDivisor: Int = 1_000
    package static let subThousandTokensText = "<1K"
    package static let tokenThousandSuffix = "K"

    package static let tooltipSourcePrefix = "Source: "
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

    /// Форматирует оценку токенов в компактную строку (<1K, 2K, 18K).
    package static func formatTokenEstimate(_ tokenCount: Int) -> String {
        let clamped = max(minEstimatedTokens, tokenCount)
        if clamped < tokenThousandDivisor {
            return subThousandTokensText
        }
        let thousands = max(1, (clamped + (tokenThousandDivisor / 2)) / tokenThousandDivisor)
        return "\(thousands)\(tokenThousandSuffix)"
    }
}

/// Источник обнаружения сущности харнеса: локальная папка проекта или глобальный профиль.
package enum HarnessScope: String, Codable, Sendable, Equatable, Hashable, CaseIterable, Identifiable {
    case local = "local"
    case global = "global"

    package var id: String { rawValue }

    package var displayBadgeText: String {
        switch self {
        case .local:
            return HarnessTokens.localScopeBadgeText
        case .global:
            return HarnessTokens.globalScopeBadgeText
        }
    }

    package var tagCategory: InfoTileTagCategory {
        switch self {
        case .local:
            return .scopeLocal
        case .global:
            return .scopeGlobal
        }
    }

    package var sortPriority: Int {
        switch self {
        case .local:
            return 0
        case .global:
            return 1
        }
    }

    /// Создаёт ведущий чип-тег источника с тултипом пути.
    package func makeScopeTagItem(
        sourceDisplayPath: String,
        pluginName: String? = nil
    ) -> InfoTileTagItem {
        var details: [String] = []
        if let pluginName, !pluginName.isEmpty {
            details.append("\(HarnessTokens.tooltipPluginPrefix)\(pluginName)")
        }
        if !sourceDisplayPath.isEmpty {
            details.append(sourceDisplayPath)
        }
        return InfoTileTagItem(
            category: tagCategory,
            label: HarnessTokens.scopeTagLabel,
            valueText: displayBadgeText,
            detailItems: details
        )
    }
}

/// Канонический тип сущности харнеса.
package enum HarnessEntityKind: String, Codable, Sendable, Equatable, Hashable, CaseIterable, Identifiable {
    case rule = "rule"
    case skill = "skill"
    case hookEvent = "hook"
    case mcpServer = "mcp"

    package var id: String { rawValue }

    package var tileKind: InfoTileKind {
        switch self {
        case .rule, .skill:
            return .skill
        case .hookEvent:
            return .hook
        case .mcpServer:
            return .mcp
        }
    }

    package var codeBadge: String? {
        switch self {
        case .rule:
            return HarnessTokens.ruleCodeBadge
        case .skill:
            return HarnessTokens.skillCodeBadge
        case .hookEvent, .mcpServer:
            return nil
        }
    }

    package var sortPriority: Int {
        switch self {
        case .rule:
            return 0
        case .skill:
            return 1
        case .hookEvent:
            return 2
        case .mcpServer:
            return 3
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

    package var id: String { rawValue }

    package var lifecycleSortOrder: Int {
        switch self {
        case .sessionStart:
            return 0
        case .userPromptSubmit:
            return 1
        case .preInvocation:
            return 2
        case .preToolUse:
            return 3
        case .postToolUse:
            return 4
        case .postInvocation:
            return 5
        case .stop:
            return 6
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
            return HarnessTokens.stdioTransportLabel
        case .streamableHTTP:
            return HarnessTokens.httpTransportLabel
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
