// ABOUTME: Domain/ValueObjects/LocalPermissionDomainModels.swift
// ROLE: Модели 4 режимов локальных разрешений, вердиктов классификатора [DEC] и резолюций эскалации.
// BOUNDARIES: Запрещены сервисные гейты исполнения команд и эмиттеры UI-баннеров.
// CONTEXT: .context/entities/modules/mod-domain.md

import Foundation

/// Канонические константы и утилиты нормализации для подсистемы локальных разрешений.
package enum LocalPermissionTokens: Sendable {
    package static let shellEscalationServerID = "local.shell.permission"
    package static let shellEscalationTitle = "Terminal Command Approval"
    package static let networkEscalationServerID = "local.network.proxy"
    package static let networkEscalationTitle = "Outbound Domain Access"

    package static let classifierDefaultTimeoutMilliseconds = 8_000
    package static let classifierMaxGoalCharacters = 1_200
    package static let classifierMaxCommandCharacters = 4_000

    package static let jsonKeyVerdict = "verdict"
    package static let jsonKeyReason = "reason"
    package static let verdictAllow = "allow"
    package static let verdictAsk = "ask"
    package static let verdictBlock = "block"

    private static let ipv6OpenBracket = "["
    private static let ipv6CloseBracket = "]"
    private static let trailingDot: Character = "."

    /// Нормализует одиночное доменное имя.
    package static func normalizeDomain(_ rawDomain: String) -> String {
        var value = rawDomain.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if value.hasPrefix(ipv6OpenBracket), value.hasSuffix(ipv6CloseBracket), value.count >= 2 {
            value = String(value.dropFirst().dropLast())
        }
        while value.last == trailingDot {
            value.removeLast()
        }
        return value
    }

    /// Нормализует и дедуплицирует список доменов.
    package static func normalizeDomainList(_ rawDomains: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        result.reserveCapacity(rawDomains.count)
        for item in rawDomains {
            let normalized = normalizeDomain(item)
            guard !normalized.isEmpty, seen.insert(normalized).inserted else { continue }
            result.append(normalized)
        }
        return result
    }
}

/// Режим автономности и подтверждения локальных терминальных команд в рамках сессии.
package enum AgentLocalPermissionMode: String, Codable, CaseIterable, Identifiable, Sendable, Equatable, Hashable {
    case requestReview
    case defaultMode
    case autoApprove
    case turbo

    package static let defaultValue: Self = .defaultMode

    package var id: String { rawValue }

    /// Короткий заголовок режима для переключателя.
    package var displayTitle: String {
        switch self {
        case .requestReview:
            return "Request Review"
        case .defaultMode:
            return "Default"
        case .autoApprove:
            return "Auto-Approve"
        case .turbo:
            return "Turbo"
        }
    }

    /// Краткое пояснение политики безопасности режима.
    package var shortSubtitle: String {
        switch self {
        case .requestReview:
            return "Confirm every terminal command before execution"
        case .defaultMode:
            return "Allow safe reads; confirm mutations & network"
        case .autoApprove:
            return "Verify mutations via stateless [DEC] safety audit"
        case .turbo:
            return "Auto-run workspace builds; guard destructive ops"
        }
    }

    /// Имя системного SF Symbol для визуальной индикации.
    package var symbolName: String {
        switch self {
        case .requestReview:
            return "eye.fill"
        case .defaultMode:
            return "shield.lefthalf.filled"
        case .autoApprove:
            return "sparkles"
        case .turbo:
            return "bolt.shield.fill"
        }
    }
}

/// Типизированный вердикт изолированного аудитора безопасности команд [DEC].
package enum CommandSafetyClassifierVerdict: Sendable, Equatable, Hashable {
    case allow(reason: String)
    case ask(reason: String)
    case block(reason: String)

    package var reason: String {
        switch self {
        case let .allow(reason), let .ask(reason), let .block(reason):
            return reason
        }
    }
}

/// Финальное решение локального гейта команд перед исполнением.
package enum CommandPermissionGateDecision: Sendable, Equatable, Hashable {
    case allow
    case deny(reason: String)
}

/// Выбор пользователя в баннере контролируемой эскалации.
package enum AgentEscalationResolution: String, Codable, CaseIterable, Sendable, Equatable, Hashable {
    case deny
    case approveOnce
    case allowForProject

    package var isApproved: Bool {
        self != .deny
    }

    package static func fromLegacyApproval(_ approved: Bool) -> Self {
        approved ? .approveOnce : .deny
    }
}
