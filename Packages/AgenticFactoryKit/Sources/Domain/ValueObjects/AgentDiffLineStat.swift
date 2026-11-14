// ABOUTME: Domain/ValueObjects/AgentDiffLineStat.swift
// ROLE: Метрики строк диффа (добавленные/удалённые) и контракт AgentDiffLineMetricsItem.
// BOUNDARIES: Запрещены зависимости от UI, SwiftUI-вьюх и сущностей изменённых файлов (AgentChangedFileItem).
// CONTEXT: .context/entities/modules/mod-domain.md

import Foundation

/// Тип счётчика строк диффа (добавленные или удалённые строки).
package enum AgentDiffLineStatKind: String, Sendable, Equatable, Hashable, Codable, CaseIterable {
    case added
    case deleted

    package var prefix: String {
        switch self {
        case .added: return AgentChangeSyntaxTokens.addedLinesPrefix
        case .deleted: return AgentChangeSyntaxTokens.deletedLinesPrefix
        }
    }
}

/// Синтаксические токены форматирования счётчиков диффа.
package enum AgentChangeSyntaxTokens: Sendable {
    package static let addedLinesPrefix = "+"
    package static let deletedLinesPrefix = "-"
    package static let diffCountSeparator = "/"
    package static let commitShortHashMaxLength: Int = 7
    package static let commitTooltipSeparator = " — "
    package static let singleChildCompactionCount: Int = 1
}

/// Единый доменный контракт сущности со счётчиками строк диффа.
package protocol AgentDiffLineMetricsItem: Sendable {
    var addedLines: Int { get }
    var deletedLines: Int { get }
}

package extension AgentDiffLineMetricsItem {
    var addedStat: AgentDiffLineStat {
        .added(addedLines)
    }

    var deletedStat: AgentDiffLineStat {
        .deleted(deletedLines)
    }
}

/// Модель счётчика строк диффа (+N или -M) либо пары (+N / -M).
package struct AgentDiffLineStat: AgentDiffLineMetricsItem, Sendable, Equatable, Hashable, Codable {
    package let kind: AgentDiffLineStatKind
    package let count: Int
    package let addedLines: Int
    package let deletedLines: Int

    package init(kind: AgentDiffLineStatKind, count: Int) {
        self.kind = kind
        let clamped = max(0, count)
        self.count = clamped
        self.addedLines = kind == .added ? clamped : 0
        self.deletedLines = kind == .deleted ? clamped : 0
    }

    package init(addedLines: Int = 0, deletedLines: Int = 0) {
        let clampedAdded = max(0, addedLines)
        let clampedDeleted = max(0, deletedLines)
        self.addedLines = clampedAdded
        self.deletedLines = clampedDeleted
        if clampedDeleted > 0 && clampedAdded == 0 {
            self.kind = .deleted
            self.count = clampedDeleted
        } else {
            self.kind = .added
            self.count = clampedAdded
        }
    }

    package static func added(_ count: Int) -> AgentDiffLineStat {
        AgentDiffLineStat(kind: .added, count: count)
    }

    package static func deleted(_ count: Int) -> AgentDiffLineStat {
        AgentDiffLineStat(kind: .deleted, count: count)
    }

    package var isVisible: Bool {
        count > 0
    }

    package var formattedText: String? {
        guard isVisible else {
            return nil
        }
        return "\(kind.prefix)\(count)"
    }
}
