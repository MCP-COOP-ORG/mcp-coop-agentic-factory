// ABOUTME: Domain/ValueObjects/AnchoredMyersDiff.swift
// ROLE: Чистый алгоритм диффа Майерса с якорным разбиением (Patience Anchoring) для больших файлов.
// BOUNDARIES: Запрещены файловые I/O операции и зависимости от UI/STTextView.
// CONTEXT: .context/entities/modules/mod-domain.md

import Foundation

/// Чистый детерминированный алгоритм вычисления диффа строк на базе алгоритма Майерса с якорным разбиением (Patience
/// Anchoring).
package enum AnchoredMyersDiff: Sendable {
    /// Максимальный размер окна для точного прогона алгоритма разностей.
    package static let maxMyersWindowLineCount: Int = 2000

    /// Вычисляет множества 1-based номеров изменённых строк (удалённых из старой версии и добавленных в новую).
    package static func computeModifiedLineNumberSets(
        oldLines: [String],
        newLines: [String]
    ) -> (removedOld: Set<Int>, insertedNew: Set<Int>) {
        var removedOld = Set<Int>()
        var insertedNew = Set<Int>()
        diffSlice(
            oldLines: oldLines,
            oldStart: 0,
            oldEnd: oldLines.count,
            newLines: newLines,
            newStart: 0,
            newEnd: newLines.count,
            removedOld: &removedOld,
            insertedNew: &insertedNew
        )
        return (removedOld, insertedNew)
    }

    private static func diffSlice(
        oldLines: [String],
        oldStart: Int,
        oldEnd: Int,
        newLines: [String],
        newStart: Int,
        newEnd: Int,
        removedOld: inout Set<Int>,
        insertedNew: inout Set<Int>
    ) {
        var oStart = oldStart
        var nStart = newStart
        while oStart < oldEnd, nStart < newEnd, oldLines[oStart] == newLines[nStart] {
            oStart += 1
            nStart += 1
        }

        var oEnd = oldEnd
        var nEnd = newEnd
        while oEnd > oStart, nEnd > nStart, oldLines[oEnd - 1] == newLines[nEnd - 1] {
            oEnd -= 1
            nEnd -= 1
        }

        if oStart == oEnd {
            for idx in nStart ..< nEnd {
                insertedNew.insert(idx + 1)
            }
            return
        }
        if nStart == nEnd {
            for idx in oStart ..< oEnd {
                removedOld.insert(idx + 1)
            }
            return
        }

        let oldCount = oEnd - oStart
        let newCount = nEnd - nStart
        if oldCount + newCount <= maxMyersWindowLineCount {
            applyWindowMyersDiff(
                oldLines: oldLines,
                oldStart: oStart,
                oldEnd: oEnd,
                newLines: newLines,
                newStart: nStart,
                newEnd: nEnd,
                removedOld: &removedOld,
                insertedNew: &insertedNew
            )
            return
        }

        // Разбиение большого среза по уникальным опорным строкам (Patience Anchoring)
        var oldUniqueIndex: [String: Int] = [:]
        var oldDuplicate: Set<String> = []
        for idx in oStart ..< oEnd {
            let line = oldLines[idx]
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }
            if oldDuplicate.contains(line) {
                continue
            }
            if oldUniqueIndex[line] != nil {
                oldUniqueIndex.removeValue(forKey: line)
                oldDuplicate.insert(line)
            } else {
                oldUniqueIndex[line] = idx
            }
        }

        var newUniqueIndex: [String: Int] = [:]
        var newDuplicate: Set<String> = []
        for idx in nStart ..< nEnd {
            let line = newLines[idx]
            guard oldUniqueIndex[line] != nil else { continue }
            if newDuplicate.contains(line) {
                continue
            }
            if newUniqueIndex[line] != nil {
                newUniqueIndex.removeValue(forKey: line)
                newDuplicate.insert(line)
            } else {
                newUniqueIndex[line] = idx
            }
        }

        var anchors: [(oldIdx: Int, newIdx: Int)] = []
        var lastNewIdx = nStart - 1
        for oIdx in oStart ..< oEnd {
            let line = oldLines[oIdx]
            if let nIdx = newUniqueIndex[line], nIdx > lastNewIdx {
                anchors.append((oldIdx: oIdx, newIdx: nIdx))
                lastNewIdx = nIdx
            }
        }

        guard !anchors.isEmpty else {
            applyWindowMyersDiff(
                oldLines: oldLines,
                oldStart: oStart,
                oldEnd: oEnd,
                newLines: newLines,
                newStart: nStart,
                newEnd: nEnd,
                removedOld: &removedOld,
                insertedNew: &insertedNew
            )
            return
        }

        var cursorOld = oStart
        var cursorNew = nStart
        for anchor in anchors {
            guard anchor.oldIdx >= cursorOld, anchor.newIdx >= cursorNew else { continue }
            if anchor.oldIdx > cursorOld || anchor.newIdx > cursorNew {
                diffSlice(
                    oldLines: oldLines,
                    oldStart: cursorOld,
                    oldEnd: anchor.oldIdx,
                    newLines: newLines,
                    newStart: cursorNew,
                    newEnd: anchor.newIdx,
                    removedOld: &removedOld,
                    insertedNew: &insertedNew
                )
            }
            cursorOld = anchor.oldIdx + 1
            cursorNew = anchor.newIdx + 1
            while cursorOld < oEnd, cursorNew < nEnd, oldLines[cursorOld] == newLines[cursorNew] {
                cursorOld += 1
                cursorNew += 1
            }
        }

        if cursorOld < oEnd || cursorNew < nEnd {
            diffSlice(
                oldLines: oldLines,
                oldStart: cursorOld,
                oldEnd: oEnd,
                newLines: newLines,
                newStart: cursorNew,
                newEnd: nEnd,
                removedOld: &removedOld,
                insertedNew: &insertedNew
            )
        }
    }

    private static func applyWindowMyersDiff(
        oldLines: [String],
        oldStart: Int,
        oldEnd: Int,
        newLines: [String],
        newStart: Int,
        newEnd: Int,
        removedOld: inout Set<Int>,
        insertedNew: inout Set<Int>
    ) {
        let oldWindow = Array(oldLines[oldStart ..< oldEnd])
        let newWindow = Array(newLines[newStart ..< newEnd])
        let diff = newWindow.difference(from: oldWindow)
        for change in diff {
            switch change {
            case let .remove(offset, _, _):
                removedOld.insert(oldStart + offset + 1)
            case let .insert(offset, _, _):
                insertedNew.insert(newStart + offset + 1)
            }
        }
    }
}
