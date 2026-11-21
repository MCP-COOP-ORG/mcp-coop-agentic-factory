// ABOUTME: Domain/Entities/AgentFileDiffDocument.swift
// ROLE: Доменный документ диффа файла рабочей области с сегментами ханков и свёрнутых диапазонов.
// BOUNDARIES: Запрещены вычисление diff-алгоритма Майерса (делегируется в AnchoredMyersDiff) и UI-рендеры.
// CONTEXT: .context/entities/modules/mod-domain.md

package import Foundation

/// Неизменяемый документ представления диффа файла рабочей области для модального просмотрщика.
package struct AgentFileDiffDocument: Identifiable, Sendable, Equatable, Hashable, Codable {
    package static let defaultContextLineCount: Int = 3
    package static let defaultExpandStepLineCount: Int = 20
    package static let maxInitialFullFileHunkLines: Int = 80

    package var id: UUID {
        fileItem.id
    }

    package let fileItem: AgentChangedFileItem
    package let segments: [AgentDiffSegment]
    package let oldLines: [String]
    package let newLines: [String]
    package let isBinary: Bool

    package init(
        fileItem: AgentChangedFileItem,
        segments: [AgentDiffSegment],
        oldLines: [String] = [],
        newLines: [String] = [],
        isBinary: Bool = false
    ) {
        self.fileItem = fileItem
        self.segments = segments
        self.oldLines = oldLines
        self.newLines = newLines
        self.isBinary = isBinary
    }

    /// Вычисляет точное количество добавленных и удалённых строк между двумя версиями текстового файла.
    package static func computeLineDiffCounts(
        oldLines: [String],
        newLines: [String]
    ) -> (added: Int, deleted: Int) {
        let (removedOld, insertedNew) = AnchoredMyersDiff.computeModifiedLineNumberSets(
            oldLines: oldLines,
            newLines: newLines
        )
        return (added: insertedNew.count, deleted: removedOld.count)
    }

    /// Чистый статический фабричный метод построения документа унифицированного диффа.
    package static func build(
        for fileItem: AgentChangedFileItem,
        oldLines: [String],
        newLines: [String],
        knownRemovedOldLineNumbers: Set<Int>? = nil,
        knownInsertedNewLineNumbers: Set<Int>? = nil,
        isBinary: Bool = false,
        contextLines: Int = defaultContextLineCount
    ) -> AgentFileDiffDocument {
        guard !isBinary else {
            return AgentFileDiffDocument(
                fileItem: fileItem,
                segments: [],
                oldLines: oldLines,
                newLines: newLines,
                isBinary: true
            )
        }

        if fileItem.kind == .added || oldLines.isEmpty {
            return buildAddedFileDocument(
                fileItem: fileItem,
                oldLines: oldLines,
                newLines: newLines
            )
        }

        if fileItem.kind == .deleted || newLines.isEmpty {
            return buildDeletedFileDocument(
                fileItem: fileItem,
                oldLines: oldLines,
                newLines: newLines
            )
        }

        return buildModifiedFileDocument(
            for: fileItem,
            oldLines: oldLines,
            newLines: newLines,
            knownRemovedOldLineNumbers: knownRemovedOldLineNumbers,
            knownInsertedNewLineNumbers: knownInsertedNewLineNumbers,
            contextLines: contextLines
        )
    }

    // swiftlint:disable:next function_parameter_count
    private static func buildModifiedFileDocument(
        for fileItem: AgentChangedFileItem,
        oldLines: [String],
        newLines: [String],
        knownRemovedOldLineNumbers: Set<Int>?,
        knownInsertedNewLineNumbers: Set<Int>?,
        contextLines: Int
    ) -> AgentFileDiffDocument {
        let removedOldLineNumbers: Set<Int>
        let insertedNewLineNumbers: Set<Int>
        if let knownRemoved = knownRemovedOldLineNumbers,
           let knownInserted = knownInsertedNewLineNumbers {
            removedOldLineNumbers = knownRemoved
            insertedNewLineNumbers = knownInserted
        } else {
            let computed = AnchoredMyersDiff.computeModifiedLineNumberSets(oldLines: oldLines, newLines: newLines)
            removedOldLineNumbers = computed.removedOld
            insertedNewLineNumbers = computed.insertedNew
        }

        let rawLines = buildRawDiffLines(
            oldLines: oldLines,
            newLines: newLines,
            removedOldLineNumbers: removedOldLineNumbers,
            insertedNewLineNumbers: insertedNewLineNumbers
        )

        let changedIndices = rawLines.indices.filter { rawLines[$0].kind != .context }
        guard !changedIndices.isEmpty else {
            let fallbackSegments: [AgentDiffSegment] = rawLines.isEmpty ? [] : [.hunk(id: UUID(), lines: rawLines)]
            return AgentFileDiffDocument(
                fileItem: fileItem,
                segments: fallbackSegments,
                oldLines: oldLines,
                newLines: newLines,
                isBinary: false
            )
        }

        let segments = buildContextSegments(
            rawLines: rawLines,
            changedIndices: changedIndices,
            contextLines: contextLines
        )

        return AgentFileDiffDocument(
            fileItem: fileItem,
            segments: segments,
            oldLines: oldLines,
            newLines: newLines,
            isBinary: false
        )
    }

    /// Раскрывает скрытые строки контекста в указанном свёрнутом диапазоне.
    package func expandingCollapsedRange(
        id rangeID: UUID,
        maxExpandLines: Int = defaultExpandStepLineCount
    ) -> AgentFileDiffDocument {
        guard let idx = segments.firstIndex(where: {
            if case let .collapsed(r) = $0, r.id == rangeID {
                return true
            }
            return false
        }), case let .collapsed(range) = segments[idx] else {
            return self
        }

        let hiddenCount = range.hiddenLineCount
        guard hiddenCount > 0 else {
            var updatedSegments = segments
            updatedSegments.remove(at: idx)
            return AgentFileDiffDocument(
                fileItem: fileItem,
                segments: updatedSegments,
                oldLines: oldLines,
                newLines: newLines,
                isBinary: isBinary
            )
        }

        let linesToExpand = min(hiddenCount, max(1, maxExpandLines))
        let expandedLines = buildExpandedLines(for: range, linesToExpand: linesToExpand)

        var updatedSegments = segments
        let prevIsHunk = (idx > 0) && updatedSegments[idx - 1].isHunk
        let nextIsHunk = (idx + 1 < updatedSegments.count) && updatedSegments[idx + 1].isHunk

        if linesToExpand == hiddenCount {
            mergeFullyExpandedRange(
                into: &updatedSegments,
                at: idx,
                expandedLines: expandedLines,
                prevIsHunk: prevIsHunk,
                nextIsHunk: nextIsHunk
            )
        } else {
            mergePartiallyExpandedRange(
                into: &updatedSegments,
                at: idx,
                range: range,
                linesToExpand: linesToExpand,
                expandedLines: expandedLines,
                prevIsHunk: prevIsHunk
            )
        }

        return AgentFileDiffDocument(
            fileItem: fileItem,
            segments: updatedSegments,
            oldLines: oldLines,
            newLines: newLines,
            isBinary: isBinary
        )
    }

    // MARK: - Вспомогательные методы декомпозиции

    private static func buildAddedFileDocument(
        fileItem: AgentChangedFileItem,
        oldLines: [String],
        newLines: [String]
    ) -> AgentFileDiffDocument {
        guard !newLines.isEmpty else {
            return AgentFileDiffDocument(
                fileItem: fileItem,
                segments: [],
                oldLines: oldLines,
                newLines: newLines,
                isBinary: false
            )
        }
        let visibleCount = min(newLines.count, maxInitialFullFileHunkLines)
        let lines = newLines.prefix(visibleCount).enumerated().map { index, text in
            AgentDiffLine(kind: .added, oldLineNumber: nil, newLineNumber: index + 1, text: text)
        }
        var segments: [AgentDiffSegment] = [.hunk(id: UUID(), lines: lines)]
        if newLines.count > visibleCount {
            segments.append(
                .collapsed(
                    AgentDiffCollapsedRange(
                        startOldLine: 1,
                        endOldLine: 1,
                        startNewLine: visibleCount + 1,
                        endNewLine: newLines.count
                    )
                )
            )
        }
        return AgentFileDiffDocument(
            fileItem: fileItem,
            segments: segments,
            oldLines: oldLines,
            newLines: newLines,
            isBinary: false
        )
    }

    private static func buildDeletedFileDocument(
        fileItem: AgentChangedFileItem,
        oldLines: [String],
        newLines: [String]
    ) -> AgentFileDiffDocument {
        guard !oldLines.isEmpty else {
            return AgentFileDiffDocument(
                fileItem: fileItem,
                segments: [],
                oldLines: oldLines,
                newLines: newLines,
                isBinary: false
            )
        }
        let visibleCount = min(oldLines.count, maxInitialFullFileHunkLines)
        let lines = oldLines.prefix(visibleCount).enumerated().map { index, text in
            AgentDiffLine(kind: .deleted, oldLineNumber: index + 1, newLineNumber: nil, text: text)
        }
        var segments: [AgentDiffSegment] = [.hunk(id: UUID(), lines: lines)]
        if oldLines.count > visibleCount {
            segments.append(
                .collapsed(
                    AgentDiffCollapsedRange(
                        startOldLine: visibleCount + 1,
                        endOldLine: oldLines.count,
                        startNewLine: visibleCount + 1,
                        endNewLine: oldLines.count
                    )
                )
            )
        }
        return AgentFileDiffDocument(
            fileItem: fileItem,
            segments: segments,
            oldLines: oldLines,
            newLines: newLines,
            isBinary: false
        )
    }

    private static func buildRawDiffLines(
        oldLines: [String],
        newLines: [String],
        removedOldLineNumbers: Set<Int>,
        insertedNewLineNumbers: Set<Int>
    ) -> [AgentDiffLine] {
        var rawLines: [AgentDiffLine] = []
        rawLines.reserveCapacity(max(oldLines.count, newLines.count) + insertedNewLineNumbers.count)
        var oldIdx = 0
        var newIdx = 0

        while oldIdx < oldLines.count || newIdx < newLines.count {
            let oldLineNum = oldIdx + 1
            let newLineNum = newIdx + 1
            if oldIdx < oldLines.count, removedOldLineNumbers.contains(oldLineNum) {
                rawLines.append(AgentDiffLine(
                    kind: .deleted,
                    oldLineNumber: oldLineNum,
                    newLineNumber: nil,
                    text: oldLines[oldIdx]
                ))
                oldIdx += 1
            } else if newIdx < newLines.count, insertedNewLineNumbers.contains(newLineNum) {
                rawLines.append(AgentDiffLine(
                    kind: .added,
                    oldLineNumber: nil,
                    newLineNumber: newLineNum,
                    text: newLines[newIdx]
                ))
                newIdx += 1
            } else {
                let text = oldIdx < oldLines
                    .count ? oldLines[oldIdx] : (newIdx < newLines.count ? newLines[newIdx] : "")
                rawLines.append(AgentDiffLine(
                    kind: .context,
                    oldLineNumber: oldLineNum,
                    newLineNumber: newLineNum,
                    text: text
                ))
                oldIdx += 1
                newIdx += 1
            }
        }
        return rawLines
    }

    private static func buildContextSegments(
        rawLines: [AgentDiffLine],
        changedIndices: [Int],
        contextLines: Int
    ) -> [AgentDiffSegment] {
        var isKept = Array(repeating: false, count: rawLines.count)
        for idx in changedIndices {
            let lower = max(0, idx - contextLines)
            let upper = min(rawLines.count - 1, idx + contextLines)
            for k in lower ... upper {
                isKept[k] = true
            }
        }

        var scanIdx = 0
        while scanIdx < isKept.count {
            if !isKept[scanIdx] {
                let start = scanIdx
                while scanIdx < isKept.count, !isKept[scanIdx] {
                    scanIdx += 1
                }
                let length = scanIdx - start
                if length <= contextLines {
                    for j in start ..< scanIdx {
                        isKept[j] = true
                    }
                }
            } else {
                scanIdx += 1
            }
        }

        var segments: [AgentDiffSegment] = []
        var cursor = 0
        while cursor < isKept.count {
            let start = cursor
            let kept = isKept[cursor]
            while cursor < isKept.count, isKept[cursor] == kept {
                cursor += 1
            }
            if kept {
                let hunkLines = Array(rawLines[start ..< cursor])
                segments.append(.hunk(id: UUID(), lines: hunkLines))
            } else {
                let startOld = rawLines[start].oldLineNumber ?? 1
                let endOld = rawLines[cursor - 1].oldLineNumber ?? startOld
                let startNew = rawLines[start].newLineNumber ?? 1
                let endNew = rawLines[cursor - 1].newLineNumber ?? startNew
                let collapsedRange = AgentDiffCollapsedRange(
                    startOldLine: startOld,
                    endOldLine: endOld,
                    startNewLine: startNew,
                    endNewLine: endNew
                )
                segments.append(.collapsed(collapsedRange))
            }
        }
        return segments
    }

    private func buildExpandedLines(for range: AgentDiffCollapsedRange, linesToExpand: Int) -> [AgentDiffLine] {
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

    private func mergeFullyExpandedRange(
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

    private func mergePartiallyExpandedRange(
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
