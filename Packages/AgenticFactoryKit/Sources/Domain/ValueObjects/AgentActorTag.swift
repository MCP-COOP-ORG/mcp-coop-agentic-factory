// ABOUTME: Domain/ValueObjects/AgentActorTag.swift
// ROLE: Единый доменный идентификатор экземпляра агента (AgentInstanceID) без аббревиатур MA/SA-N.
// BOUNDARIES: Запрещены сервисные реестры рантайма, legacy-фолбэки и UI-зависимости.
// CONTEXT: Типизированный идентификатор экземпляра агента в дереве отчётности и маршрутизации событий сессии.

import Foundation

/// Единый обезличенный идентификатор экземпляра агента в сессии (например, `coordinator-1`, `implementer-2`).
package struct AgentInstanceID: Sendable, Equatable, Hashable, Identifiable, Codable, CustomStringConvertible {
    package static let separator = "-"
    package static let eventFilePrefix = "events-"
    package static let eventFileExtension = ".jsonl"
    package static let defaultRootRoleSlug = "coordinator"
    package static let defaultOrdinal = 1
    package static let ordinalHashPrefix = "#"

    /// Корневой экземпляр агента по умолчанию для новой сессии (`coordinator-1`).
    package static let defaultRoot = AgentInstanceID(
        roleSlug: defaultRootRoleSlug,
        ordinal: defaultOrdinal
    )

    package let rawValue: String
    package let roleSlug: String
    package let ordinal: Int

    package var id: String {
        rawValue
    }

    /// Канонический машиночитаемый код экземпляра (`coordinator-1`, `implementer-1`).
    package var code: String {
        rawValue
    }

    package var description: String {
        rawValue
    }

    /// Имя файла журнала событий данного экземпляра (`events-implementer-1.jsonl`).
    package var eventFileName: String {
        "\(Self.eventFilePrefix)\(rawValue)\(Self.eventFileExtension)"
    }

    /// Признак того, что идентификатор соответствует дефолтному корневому экземпляру (`coordinator-1`).
    package var isDefaultRoot: Bool {
        self == Self.defaultRoot
    }

    /// Человекочитаемое название роли без порядкового номера (например, `Business Analyst`, `QA`, `Coordinator`).
    package var defaultRoleTitle: String {
        Self.formatRoleTitle(from: roleSlug)
    }

    /// Отображаемая подпись экземпляра (`Coordinator`, `Implementer #1`, `Business Analyst #2`).
    package var displayLabel: String {
        if roleSlug == Self.defaultRootRoleSlug, ordinal == Self.defaultOrdinal {
            return defaultRoleTitle
        }
        return "\(defaultRoleTitle) \(Self.ordinalHashPrefix)\(ordinal)"
    }

    /// Режим закрепления по умолчанию в списках агентов.
    package var defaultPinMode: InfoTilePinMode {
        isDefaultRoot ? .pinnedLocked : .configurable(isPinned: false)
    }

    package init(roleSlug: String, ordinal: Int = defaultOrdinal) {
        let normalizedSlug = Self.normalizeRoleSlug(roleSlug)
        let clampedOrdinal = max(Self.defaultOrdinal, ordinal)
        self.roleSlug = normalizedSlug
        self.ordinal = clampedOrdinal
        self.rawValue = "\(normalizedSlug)\(Self.separator)\(clampedOrdinal)"
    }

    /// Парсит канонический идентификатор формата `<roleSlug>-<ordinal>` (например, `implementer-1`).
    package init?(rawValue: String) {
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let separatorRange = trimmed.range(of: Self.separator, options: .backwards) else {
            return nil
        }
        let slugPart = String(trimmed[..<separatorRange.lowerBound])
        let ordinalPart = String(trimmed[separatorRange.upperBound...])
        guard Self.isValidRoleSlug(slugPart),
              let parsedOrdinal = Int(ordinalPart),
              parsedOrdinal >= Self.defaultOrdinal,
              String(parsedOrdinal) == ordinalPart else {
            return nil
        }
        self.roleSlug = slugPart
        self.ordinal = parsedOrdinal
        self.rawValue = "\(slugPart)\(Self.separator)\(parsedOrdinal)"
    }

    package init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        guard let parsed = AgentInstanceID(rawValue: raw) else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Invalid AgentInstanceID rawValue: \(raw)"
            )
        }
        self = parsed
    }

    package func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    /// Явный парсер канонической строки экземпляра агента.
    package static func parse(_ raw: String) -> AgentInstanceID? {
        AgentInstanceID(rawValue: raw)
    }

    /// Форматирует отображаемое имя роли из её `roleSlug`.
    package static func formatRoleTitle(from roleSlug: String) -> String {
        switch roleSlug.lowercased() {
        case "qa":
            "QA"
        case "devops":
            "DevOps"
        case "perf":
            "Perf"
        default:
            roleSlug
                .split(separator: "_")
                .map { segment in
                    let lower = segment.lowercased()
                    guard let first = lower.first else { return "" }
                    return first.uppercased() + lower.dropFirst()
                }
                .joined(separator: " ")
        }
    }

    private static func normalizeRoleSlug(_ rawSlug: String) -> String {
        let lowered = rawSlug
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        let filtered = String(lowered.filter { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_") })
        return filtered.isEmpty ? defaultRootRoleSlug : filtered
    }

    private static func isValidRoleSlug(_ candidate: String) -> Bool {
        guard !candidate.isEmpty else { return false }
        return candidate.allSatisfy { char in
            char.isASCII && (char.isLowercase || char.isNumber || char == "_")
        }
    }
}

/// Канонический псевдоним единого идентификатора экземпляра агента.
package typealias AgentActorTag = AgentInstanceID
