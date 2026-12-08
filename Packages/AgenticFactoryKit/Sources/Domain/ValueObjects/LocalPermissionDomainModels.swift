// ABOUTME: Domain/ValueObjects/LocalPermissionDomainModels.swift
// ROLE: Доменные модели локальных разрешений macOS (микрофон, файловая система, доступность, нотификации).
// BOUNDARIES: Запрещены прямые вызовы системных API (AVCaptureDevice, TCC) и привязка к UI.
// CONTEXT: Доменные модели локальных разрешений доступа к системным ресурсам macOS и файловой системе.

import Foundation

/// Канонические константы и утилиты нормализации для подсистемы локальных разрешений.
package enum LocalPermissionTokens: Sendable {
    package static let shellEscalationServerID = "local.shell.permission"
    package static let shellEscalationTitle = "Terminal Command Approval"

    package static let classifierDefaultTimeoutMilliseconds = 8000
    package static let classifierMaxGoalCharacters = 1200
    package static let classifierMaxCommandCharacters = 4000
    package static let legacyAutoApproveRawValue = "autoApprove"
    package static let unsupportedPermissionModePrefix = "Unsupported AgentLocalPermissionMode raw value: "

    private static let ipv6OpenBracket = "["
    private static let ipv6CloseBracket = "]"
    private static let trailingDot: Character = "."
    private static let wildcardDomainPrefix = "*."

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

    /// Проверяет соответствие домена шаблону (точное совпадение или `*.example.com`).
    package static func matchesDomainPattern(_ rawPattern: String, candidateDomain: String) -> Bool {
        let normalized = normalizeDomain(candidateDomain)
        let cleanPattern = normalizeDomain(rawPattern)
        guard !normalized.isEmpty, !cleanPattern.isEmpty else { return false }
        if cleanPattern == normalized {
            return true
        }
        if cleanPattern.hasPrefix(wildcardDomainPrefix) {
            let suffix = String(cleanPattern.dropFirst())
            return normalized.hasSuffix(suffix) && normalized.count > suffix.count
        }
        return false
    }

    /// Проверяет, разрешён ли домен хотя бы одним шаблоном из списка `allowedDomains`.
    package static func isDomainAllowed(_ rawDomain: String, by allowedDomains: [String]) -> Bool {
        allowedDomains.contains { matchesDomainPattern($0, candidateDomain: rawDomain) }
    }
}

/// Режим автономности и подтверждения локальных терминальных команд в рамках сессии.
package enum AgentLocalPermissionMode: String, CaseIterable, Identifiable, Sendable, Equatable, Hashable {
    case requestReview
    case defaultMode
    case turbo

    package static let defaultValue: Self = .defaultMode

    package var id: String {
        rawValue
    }

    /// Короткий заголовок режима для переключателя.
    package var displayTitle: String {
        switch self {
        case .requestReview:
            "Request Review"
        case .defaultMode:
            "Default"
        case .turbo:
            "Turbo"
        }
    }

    /// Краткое пояснение политики безопасности режима.
    package var shortSubtitle: String {
        switch self {
        case .requestReview:
            "Confirm every command"
        case .defaultMode:
            "Auto-read, verify edits"
        case .turbo:
            "Auto-run inside sandbox"
        }
    }

    /// Имя системного SF Symbol для визуальной индикации.
    package var symbolName: String {
        switch self {
        case .requestReview:
            "eye.fill"
        case .defaultMode:
            "shield.lefthalf.filled"
        case .turbo:
            "bolt.shield.fill"
        }
    }
}

extension AgentLocalPermissionMode: Codable {
    package init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        if let exact = Self(rawValue: raw) {
            self = exact
        } else if raw == LocalPermissionTokens.legacyAutoApproveRawValue {
            self = .defaultMode
        } else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "\(LocalPermissionTokens.unsupportedPermissionModePrefix)\(raw)"
            )
        }
    }

    package func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// Типизированный вердикт изолированного аудитора безопасности команд Decide.
package enum CommandSafetyClassifierVerdict: Sendable, Equatable, Hashable {
    case allow(reason: String)
    case ask(reason: String)
    case block(reason: String)

    package var reason: String {
        switch self {
        case let .allow(reason), let .ask(reason), let .block(reason):
            reason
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
    case allowForSession
    case allowForProject

    package var isApproved: Bool {
        self != .deny
    }
}
