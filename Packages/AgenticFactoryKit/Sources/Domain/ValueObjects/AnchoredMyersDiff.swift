// ABOUTME: Domain/ValueObjects/AnchoredMyersDiff.swift
// ROLE: Чистый алгоритм диффа Майерса с якорным разбиением (Patience Anchoring) для больших файлов.
// BOUNDARIES: Запрещены файловые I/O операции и зависимости от UI/STTextView.
// CONTEXT: Высокопроизводительный алгоритм вычисления минимального диффа с якорным разделением на блоки.

import Foundation

/// Чистый детерминированный алгоритм вычисления диффа строк на базе алгоритма Майерса с якорным разбиением (Patience
/// Anchoring).
package enum AnchoredMyersDiff: Sendable {
    /// Максимальный размер окна для точного прогона алгоритма разностей.
    package static let maxMyersWindowLineCount: Int = 2000

    private struct DiffSliceRange {
        let oldLines: [String]
        let oldStart: Int
        let oldEnd: Int
        let newLines: [String]
        let newStart: Int
        let newEnd: Int
    }

    private struct LineAnchor {
        let oldIdx: Int
        let newIdx: Int
    }

    /// Вычисляет множества 1-based номеров изменённых строк (удалённых из старой версии и добавленных в новую).
    package static func computeModifiedLineNumberSets(
        oldLines: [String],
        newLines: [String]
    ) -> (removedOld: Set<Int>, insertedNew: Set<Int>) {
        var removedOld = Set<Int>()
        var insertedNew = Set<Int>()
        let fullRange = DiffSliceRange(
            oldLines: oldLines,
            oldStart: 0,
            oldEnd: oldLines.count,
            newLines: newLines,
            newStart: 0,
            newEnd: newLines.count
        )
        diffSlice(fullRange, removedOld: &removedOld, insertedNew: &insertedNew)
        return (removedOld, insertedNew)
    }

    private static func diffSlice(
        _ range: DiffSliceRange,
        removedOld: inout Set<Int>,
        insertedNew: inout Set<Int>
    ) {
        let trimmed = trimCommonPrefixAndSuffix(in: range)
        if trimmed.oldStart == trimmed.oldEnd {
            for idx in trimmed.newStart ..< trimmed.newEnd {
                insertedNew.insert(idx + 1)
            }
            return
        }
        if trimmed.newStart == trimmed.newEnd {
            for idx in trimmed.oldStart ..< trimmed.oldEnd {
                removedOld.insert(idx + 1)
            }
            return
        }

        let oldCount = trimmed.oldEnd - trimmed.oldStart
        let newCount = trimmed.newEnd - trimmed.newStart
        if oldCount + newCount <= maxMyersWindowLineCount {
            applyWindowMyersDiff(trimmed, removedOld: &removedOld, insertedNew: &insertedNew)
            return
        }

        let anchors = findPatienceAnchors(in: trimmed)
        guard !anchors.isEmpty else {
            applyWindowMyersDiff(trimmed, removedOld: &removedOld, insertedNew: &insertedNew)
            return
        }
        applyAnchors(anchors, in: trimmed, removedOld: &removedOld, insertedNew: &insertedNew)
    }

    private static func trimCommonPrefixAndSuffix(in range: DiffSliceRange) -> DiffSliceRange {
        var oStart = range.oldStart
        var nStart = range.newStart
        while oStart < range.oldEnd, nStart < range.newEnd, range.oldLines[oStart] == range.newLines[nStart] {
            oStart += 1
            nStart += 1
        }

        var oEnd = range.oldEnd
        var nEnd = range.newEnd
        while oEnd > oStart, nEnd > nStart, range.oldLines[oEnd - 1] == range.newLines[nEnd - 1] {
            oEnd -= 1
            nEnd -= 1
        }

        return DiffSliceRange(
            oldLines: range.oldLines,
            oldStart: oStart,
            oldEnd: oEnd,
            newLines: range.newLines,
            newStart: nStart,
            newEnd: nEnd
        )
    }

    private static func findPatienceAnchors(in range: DiffSliceRange) -> [LineAnchor] {
        let oldUniqueIndex = uniqueLineIndices(in: range.oldLines, start: range.oldStart, end: range.oldEnd) { line in
            !line.trimmingCharacters(in: .whitespaces).isEmpty
        }
        let newUniqueIndex = uniqueLineIndices(in: range.newLines, start: range.newStart, end: range.newEnd) { line in
            oldUniqueIndex[line] != nil
        }

        var anchors: [LineAnchor] = []
        var lastNewIdx = range.newStart - 1
        for oIdx in range.oldStart ..< range.oldEnd {
            let line = range.oldLines[oIdx]
            if let nIdx = newUniqueIndex[line], nIdx > lastNewIdx {
                anchors.append(LineAnchor(oldIdx: oIdx, newIdx: nIdx))
                lastNewIdx = nIdx
            }
        }
        return anchors
    }

    private static func uniqueLineIndices(
        in lines: [String],
        start: Int,
        end: Int,
        predicate: (String) -> Bool
    ) -> [String: Int] {
        var uniqueIndex: [String: Int] = [:]
        var duplicate: Set<String> = []
        for idx in start ..< end {
            let line = lines[idx]
            guard predicate(line), !duplicate.contains(line) else { continue }
            if uniqueIndex[line] != nil {
                uniqueIndex.removeValue(forKey: line)
                duplicate.insert(line)
            } else {
                uniqueIndex[line] = idx
            }
        }
        return uniqueIndex
    }

    private static func applyAnchors(
        _ anchors: [LineAnchor],
        in range: DiffSliceRange,
        removedOld: inout Set<Int>,
        insertedNew: inout Set<Int>
    ) {
        var cursorOld = range.oldStart
        var cursorNew = range.newStart
        for anchor in anchors {
            guard anchor.oldIdx >= cursorOld, anchor.newIdx >= cursorNew else { continue }
            if anchor.oldIdx > cursorOld || anchor.newIdx > cursorNew {
                let subRange = DiffSliceRange(
                    oldLines: range.oldLines,
                    oldStart: cursorOld,
                    oldEnd: anchor.oldIdx,
                    newLines: range.newLines,
                    newStart: cursorNew,
                    newEnd: anchor.newIdx
                )
                diffSlice(subRange, removedOld: &removedOld, insertedNew: &insertedNew)
            }
            cursorOld = anchor.oldIdx + 1
            cursorNew = anchor.newIdx + 1
            while cursorOld < range.oldEnd, cursorNew < range.newEnd,
                  range.oldLines[cursorOld] == range.newLines[cursorNew] {
                cursorOld += 1
                cursorNew += 1
            }
        }

        if cursorOld < range.oldEnd || cursorNew < range.newEnd {
            let tailRange = DiffSliceRange(
                oldLines: range.oldLines,
                oldStart: cursorOld,
                oldEnd: range.oldEnd,
                newLines: range.newLines,
                newStart: cursorNew,
                newEnd: range.newEnd
            )
            diffSlice(tailRange, removedOld: &removedOld, insertedNew: &insertedNew)
        }
    }

    private static func applyWindowMyersDiff(
        _ range: DiffSliceRange,
        removedOld: inout Set<Int>,
        insertedNew: inout Set<Int>
    ) {
        let oldWindow = Array(range.oldLines[range.oldStart ..< range.oldEnd])
        let newWindow = Array(range.newLines[range.newStart ..< range.newEnd])
        let diff = newWindow.difference(from: oldWindow)
        for change in diff {
            switch change {
            case let .remove(offset, _, _):
                removedOld.insert(range.oldStart + offset + 1)
            case let .insert(offset, _, _):
                insertedNew.insert(range.newStart + offset + 1)
            }
        }
    }
}
