// ABOUTME: Domain/ValueObjects/AgentDiffPrimitives.swift
// ROLE: Примитивы строк диффа, свёрнутых диапазонов и сегментов ханка (Unified Diff).
// BOUNDARIES: Запрещены зависимости от STTextView/TextKit и агрегата AgentFileDiffDocument.
// CONTEXT: .context/entities/modules/mod-domain.md

package import Foundation

/// Тип строки унифицированного диффа файла.
package enum AgentDiffLineKind: String, Sendable, Equatable, Hashable, Codable {
    case context
    case added
    case deleted

    package var prefixSymbol: String {
        switch self {
        case .context:
            return " "
        case .added:
            return "+"
        case .deleted:
            return "-"
        }
    }
}

/// Неизменяемая запись одной строки диффа файла.
package struct AgentDiffLine: Identifiable, Sendable, Equatable, Hashable, Codable {
    package let id: UUID
    package let kind: AgentDiffLineKind
    package let oldLineNumber: Int?
    package let newLineNumber: Int?
    package let text: String

    package init(
        id: UUID = UUID(),
        kind: AgentDiffLineKind,
        oldLineNumber: Int? = nil,
        newLineNumber: Int? = nil,
        text: String
    ) {
        self.id = id
        self.kind = kind
        self.oldLineNumber = oldLineNumber
        self.newLineNumber = newLineNumber
        self.text = text
    }
}

/// Диапазон скрытых неизменённых строк между ханками изменений.
package struct AgentDiffCollapsedRange: Identifiable, Sendable, Equatable, Hashable, Codable {
    package let id: UUID
    package let startOldLine: Int
    package let endOldLine: Int
    package let startNewLine: Int
    package let endNewLine: Int

    package var hiddenLineCount: Int {
        max(0, endNewLine - startNewLine + 1)
    }

    package init(
        id: UUID = UUID(),
        startOldLine: Int,
        endOldLine: Int,
        startNewLine: Int,
        endNewLine: Int
    ) {
        self.id = id
        self.startOldLine = startOldLine
        self.endOldLine = endOldLine
        self.startNewLine = startNewLine
        self.endNewLine = endNewLine
    }
}

/// Сегмент содержимого диффа: активный блок изменённых строк (hunk) либо свёрнутый блок контекста.
package enum AgentDiffSegment: Identifiable, Sendable, Equatable, Hashable, Codable {
    case hunk(id: UUID, lines: [AgentDiffLine])
    case collapsed(AgentDiffCollapsedRange)

    package var id: UUID {
        switch self {
        case let .hunk(id, _):
            return id
        case let .collapsed(range):
            return range.id
        }
    }

    package var isHunk: Bool {
        switch self {
        case .hunk:
            return true
        case .collapsed:
            return false
        }
    }

    package var lines: [AgentDiffLine] {
        switch self {
        case let .hunk(_, lines):
            return lines
        case .collapsed:
            return []
        }
    }
}
