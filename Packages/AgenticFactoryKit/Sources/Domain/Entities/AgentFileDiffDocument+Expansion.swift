// ABOUTME: Domain/Entities/AgentFileDiffDocument+Expansion.swift
// ROLE: Построение и слияние строк при раскрытии свёрнутых диапазонов в документе диффа файла.
// BOUNDARIES: Чистая доменная логика трансформации сегментов AgentDiffSegment без файлового I/O и UI.
// CONTEXT: Выделяет алгоритмы построчного раскрытия и слияния ханков из основного документа AgentFileDiffDocument.

import Foundation

extension AgentFileDiffDocument {
    func buildExpandedLines(for range: AgentDiffCollapsedRange, linesToExpand: Int) -> [AgentDiffLine] {
        var expandedLines: [AgentDiffLine] = []
        expandedLines.reserveCapacity(linesToExpand)

        for offset in 0 ..< linesToExpand {
            let oldNum = range.startOldLine + offset
            let newNum = range.startNewLine + offset
            let lineText: String = if newNum - 1 >= 0, newNum - 1 < newLines.count {
                newLines[newNum - 1]
            } else if oldNum - 1 >= 0, oldNum - 1 < oldLines.count {
                oldLines[oldNum - 1]
            } else {
                ""
            }

            let lineKind: AgentDiffLineKind
            let resolvedOldNum: Int?
            let resolvedNewNum: Int?
            if fileItem.kind == .added || oldLines.isEmpty {
                lineKind = .added
                resolvedOldNum = nil
                resolvedNewNum = newNum
            } else if fileItem.kind == .deleted || newLines.isEmpty {
                lineKind = .deleted
                resolvedOldNum = oldNum
                resolvedNewNum = nil
            } else {
                lineKind = .context
                resolvedOldNum = oldNum
                resolvedNewNum = newNum
            }
            expandedLines.append(
                AgentDiffLine(
                    kind: lineKind,
                    oldLineNumber: resolvedOldNum,
                    newLineNumber: resolvedNewNum,
                    text: lineText
                )
            )
        }
        return expandedLines
    }

    func mergeFullyExpandedRange(
        into segments: inout [AgentDiffSegment],
        at idx: Int,
        expandedLines: [AgentDiffLine],
        prevIsHunk: Bool,
        nextIsHunk: Bool
    ) {
        if prevIsHunk, nextIsHunk {
            if case let .hunk(prevID, prevLines) = segments[idx - 1],
               case let .hunk(_, nextLines) = segments[idx + 1] {
                let mergedLines = prevLines + expandedLines + nextLines
                segments[idx - 1] = .hunk(id: prevID, lines: mergedLines)
                segments.remove(at: idx + 1)
                segments.remove(at: idx)
            }
        } else if prevIsHunk {
            if case let .hunk(prevID, prevLines) = segments[idx - 1] {
                segments[idx - 1] = .hunk(id: prevID, lines: prevLines + expandedLines)
                segments.remove(at: idx)
            }
        } else if nextIsHunk {
            if case let .hunk(nextID, nextLines) = segments[idx + 1] {
                segments[idx + 1] = .hunk(id: nextID, lines: expandedLines + nextLines)
                segments.remove(at: idx)
            }
        } else {
            segments[idx] = .hunk(id: UUID(), lines: expandedLines)
        }
    }

    func mergePartiallyExpandedRange(
        into segments: inout [AgentDiffSegment],
        at idx: Int,
        range: AgentDiffCollapsedRange,
        linesToExpand: Int,
        expandedLines: [AgentDiffLine],
        prevIsHunk: Bool
    ) {
        let remainder = AgentDiffCollapsedRange(
            id: UUID(),
            startOldLine: range.startOldLine + linesToExpand,
            endOldLine: range.endOldLine,
            startNewLine: range.startNewLine + linesToExpand,
            endNewLine: range.endNewLine
        )
        if prevIsHunk {
            if case let .hunk(prevID, prevLines) = segments[idx - 1] {
                segments[idx - 1] = .hunk(id: prevID, lines: prevLines + expandedLines)
                segments[idx] = .collapsed(remainder)
            }
        } else {
            segments[idx] = .collapsed(remainder)
            segments.insert(.hunk(id: UUID(), lines: expandedLines), at: idx)
        }
    }
}
