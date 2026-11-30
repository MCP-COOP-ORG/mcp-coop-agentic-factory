// ABOUTME: Domain/ValueObjects/ConversationContentParser+LineDiff.swift
// ROLE: Чистый подсчёт изменённых строк diff в контенте ответа LLM без создания тяжелых документов.
// BOUNDARIES: Чистая доменная функция; запрещены UI-зависимости, внешние пакеты и аллокации промежуточных массивов.
// CONTEXT: Вспомогательный алгоритм быстрого подсчёта дельт строк для компактного отображения в чате.

import Foundation

private enum LineDiffTokens: Sendable {
    static let maxLCSMatrixCells: Int = 2_500_000
}

package extension ConversationContentParser {
    /// Быстро и детерминированно считает количество добавленных и удалённых строк.
    static func computeLineDiffStat(oldText: String?, newText: String) -> AgentDiffLineStat {
        guard let oldText else {
            return AgentDiffLineStat(addedLines: countLines(in: newText), deletedLines: 0)
        }
        if oldText == newText {
            return AgentDiffLineStat(addedLines: 0, deletedLines: 0)
        }
        if newText.isEmpty {
            return AgentDiffLineStat(addedLines: 0, deletedLines: countLines(in: oldText))
        }
        if oldText.isEmpty {
            return AgentDiffLineStat(addedLines: countLines(in: newText), deletedLines: 0)
        }

        let oldLines = splitLines(oldText)
        let newLines = splitLines(newText)

        var prefix = 0
        while prefix < oldLines.count, prefix < newLines.count, oldLines[prefix] == newLines[prefix] {
            prefix += 1
        }

        var oldSuffix = oldLines.count - 1
        var newSuffix = newLines.count - 1
        while oldSuffix >= prefix, newSuffix >= prefix, oldLines[oldSuffix] == newLines[newSuffix] {
            oldSuffix -= 1
            newSuffix -= 1
        }

        let oldMiddleCount = oldSuffix - prefix + 1
        let newMiddleCount = newSuffix - prefix + 1

        if oldMiddleCount <= 0 {
            return AgentDiffLineStat(addedLines: max(0, newMiddleCount), deletedLines: 0)
        }
        if newMiddleCount <= 0 {
            return AgentDiffLineStat(addedLines: 0, deletedLines: max(0, oldMiddleCount))
        }

        let oldSlice = Array(oldLines[prefix ... oldSuffix])
        let newSlice = Array(newLines[prefix ... newSuffix])
        let lcs = computeLCSLength(oldSlice: oldSlice, newSlice: newSlice)
        return AgentDiffLineStat(
            addedLines: max(0, newSlice.count - lcs),
            deletedLines: max(0, oldSlice.count - lcs)
        )
    }

    private static func countLines(in text: String) -> Int {
        guard !text.isEmpty else { return 0 }
        var count = 0
        text.enumerateLines { _, _ in
            count += 1
        }
        return count
    }

    private static func splitLines(_ text: String) -> [String] {
        guard !text.isEmpty else { return [] }
        var lines: [String] = []
        text.enumerateLines { line, _ in
            lines.append(line)
        }
        return lines
    }

    private static func computeLCSLength(oldSlice: [String], newSlice: [String]) -> Int {
        if oldSlice.count * newSlice.count > LineDiffTokens.maxLCSMatrixCells {
            var oldFrequencies: [String: Int] = [:]
            for line in oldSlice {
                oldFrequencies[line, default: 0] += 1
            }
            var matchingLines = 0
            for line in newSlice {
                if let count = oldFrequencies[line], count > 0 {
                    matchingLines += 1
                    oldFrequencies[line] = count - 1
                }
            }
            return matchingLines
        }

        var prevRow = [Int](repeating: 0, count: newSlice.count + 1)
        var currRow = [Int](repeating: 0, count: newSlice.count + 1)

        for oldLine in oldSlice {
            for j in 1 ... newSlice.count {
                if oldLine == newSlice[j - 1] {
                    currRow[j] = prevRow[j - 1] + 1
                } else {
                    currRow[j] = max(prevRow[j], currRow[j - 1])
                }
            }
            prevRow = currRow
        }
        return prevRow[newSlice.count]
    }
}
