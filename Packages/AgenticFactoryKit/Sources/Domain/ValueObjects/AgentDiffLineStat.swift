// ABOUTME: Domain/ValueObjects/AgentDiffLineStat.swift
// ROLE: Метрики строк диффа (добавленные/удалённые) и контракт AgentDiffLineMetricsItem.
// BOUNDARIES: Запрещены зависимости от UI, SwiftUI-вьюх и сущностей изменённых файлов (AgentChangedFileItem).
// CONTEXT: Счётчики добавленных и удалённых строк диффа для компактного отображения статистики изменений.

import Foundation

/// Тип счётчика строк диффа (добавленные или удалённые строки).
package enum AgentDiffLineStatKind: String, Sendable, Equatable, Hashable, Codable, CaseIterable {
    case added
    case deleted

    package var prefix: String {
        switch self {
        case .added: AgentChangeSyntaxTokens.addedLinesPrefix
        case .deleted: AgentChangeSyntaxTokens.deletedLinesPrefix
        }
    }
}

/// Синтаксические токены форматирования счётчиков диффа.
package enum AgentChangeSyntaxTokens: Sendable {
    package static let addedLinesPrefix = "+"
    package static let deletedLinesPrefix = "-"
    package static let commitShortHashMaxLength: Int = 7
    package static let commitTooltipSeparator = " — "
    package static let singleChildCompactionCount: Int = 1
}

/// Модель счётчика строк диффа (+N или -M) либо пары (+N / -M).
package struct AgentDiffLineStat: Sendable, Equatable, Hashable, Codable {
    package let kind: AgentDiffLineStatKind
    package let count: Int
    package let addedLines: Int
    package let deletedLines: Int

    package init(addedLines: Int = 0, deletedLines: Int = 0) {
        let clampedAdded = max(0, addedLines)
        let clampedDeleted = max(0, deletedLines)
        self.addedLines = clampedAdded
        self.deletedLines = clampedDeleted
        if clampedDeleted > 0, clampedAdded == 0 {
            self.kind = .deleted
            self.count = clampedDeleted
        } else {
            self.kind = .added
            self.count = clampedAdded
        }
    }

    package var isVisible: Bool {
        addedLines > 0 || deletedLines > 0
    }

    package var formattedText: String? {
        guard isVisible else {
            return nil
        }
        return "\(kind.prefix)\(count)"
    }
}
