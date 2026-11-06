//
//  AgentFileDiffModels.swift
//  MCP Coop: Agentic Factory
//  Domain/Models
//  Чистые доменные модели представления диффа файла (AgentFileDiffDocument, AgentDiffSegment,
//  AgentDiffLine, AgentDiffCollapsedRange) без зависимости от UI-фреймворков (Clean Architecture / SOLID / DRY)
//

import Foundation

/// Тип строки унифицированного диффа файла (Unified Diff).
nonisolated public enum AgentDiffLineKind: String, Sendable, Equatable, Hashable, Codable {
    /// Неизменённая строка контекста.
    case context
    /// Добавленная строка (`+`).
    case added
    /// Удалённая строка (`-`).
    case deleted

    /// Символьный канонический префикс строки диффа в стиле Unified Diff (`" "`, `"+"`, `"-"`).
    public var prefixSymbol: String {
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
nonisolated public struct AgentDiffLine: Identifiable, Sendable, Equatable, Hashable, Codable {
    /// Уникальный идентификатор строки для стабильной идентификации в SwiftUI / STTextView.
    public let id: UUID
    /// Тип строки (контекст, добавление, удаление).
    public let kind: AgentDiffLineKind
    /// Номер строки в старой версии файла (1-based), либо `nil` для добавленных строк.
    public let oldLineNumber: Int?
    /// Номер строки в новой версии файла (1-based), либо `nil` для удалённых строк.
    public let newLineNumber: Int?
    /// Текстовое содержимое строки без символа перевода каретки.
    public let text: String

    public init(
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

/// Диапазон скрытых неизменённых строк между ханками изменений, доступный для раскрытия.
nonisolated public struct AgentDiffCollapsedRange: Identifiable, Sendable, Equatable, Hashable, Codable {
    /// Уникальный идентификатор диапазона.
    public let id: UUID
    /// Начальный номер скрытой строки в старой версии файла (включительно).
    public let startOldLine: Int
    /// Конечный номер скрытой строки в старой версии файла (включительно).
    public let endOldLine: Int
    /// Начальный номер скрытой строки в новой версии файла (включительно).
    public let startNewLine: Int
    /// Конечный номер скрытой строки в новой версии файла (включительно).
    public let endNewLine: Int

    /// Количество скрытых строк в данном блоке (`>= 0`).
    public var hiddenLineCount: Int {
        max(0, endNewLine - startNewLine + 1)
    }

    public init(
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

/// Сегмент содержимого документа диффа: активный блок изменённых строк (hunk) либо свёрнутый блок неизменённого контекста.
nonisolated public enum AgentDiffSegment: Identifiable, Sendable, Equatable, Hashable, Codable {
    /// Активный блок строк диффа с общим UUID.
    case hunk(id: UUID, lines: [AgentDiffLine])
    /// Свёрнутый блок неизменённых строк.
    case collapsed(AgentDiffCollapsedRange)

    /// Уникальный идентификатор сегмента.
    public var id: UUID {
        switch self {
        case .hunk(let id, _):
            return id
        case .collapsed(let range):
            return range.id
        }
    }

    /// Является ли сегмент активным ханком строк.
    public var isHunk: Bool {
        switch self {
        case .hunk:
            return true
        case .collapsed:
            return false
        }
    }

    /// Строки ханка либо пустой массив для свёрнутого блока.
    public var lines: [AgentDiffLine] {
        switch self {
        case .hunk(_, let lines):
            return lines
        case .collapsed:
            return []
        }
    }
}

/// Неизменяемый документ представления диффа файла рабочей области для модального просмотрщика.
nonisolated public struct AgentFileDiffDocument: Identifiable, Sendable, Equatable, Hashable, Codable {
    /// Количество строк контекста вокруг изменений по умолчанию (`±3`).
    public static let defaultContextLineCount: Int = 3
    /// Шаг раскрытия скрытых строк контекста по умолчанию (`20`).
    public static let defaultExpandStepLineCount: Int = 20
    /// Максимальное число строк для начального развёрнутого показа полностью добавленного или удалённого файла.
    public static let maxInitialFullFileHunkLines: Int = 80
    /// Максимальный суммарный размер окна между уникальными якорными строками для точного алгоритма Майерса.
    public static let maxMyersWindowLineCount: Int = 2000

    /// Идентификатор документа, совпадающий с идентификатором файла (`fileItem.id`).
    public var id: UUID { fileItem.id }

    /// Метаданные изменённого файла инспектора.
    public let fileItem: AgentChangedFileItem

    /// Последовательность сегментов (ханков и свёрнутых диапазонов).
    public let segments: [AgentDiffSegment]

    /// Полные строки базовой (старой) версии файла.
    public let oldLines: [String]

    /// Полные строки актуальной (новой) версии файла.
    public let newLines: [String]

    /// Является ли файл бинарным (изображение, архив, скомпилированный бинарник).
    public let isBinary: Bool

    public init(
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

    /// Вычисляет точное количество добавленных и удалённых строк между двумя версиями текстового файла (`100% DRY` с `WorkspaceChangesScanner`).
    public static func computeLineDiffCounts(
        oldLines: [String],
        newLines: [String]
    ) -> (added: Int, deleted: Int) {
        let (removedOld, insertedNew) = computeModifiedLineNumberSets(
            oldLines: oldLines,
            newLines: newLines
        )
        return (added: insertedNew.count, deleted: removedOld.count)
    }

    /// Чистый статический фабричный метод построения документа унифицированного диффа.
    /// Если переданы `knownRemovedOldLineNumbers` и `knownInsertedNewLineNumbers` (1-based номера строк из `git diff --unified=0`),
    /// использует их как Single Source of Truth (100% консистентность с `Inspector -> Changes`).
    /// Иначе вычисляет изменённые строки через детерминированный `Anchored Myers Diff`.
    public static func build(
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

        // Обработка полностью добавленного файла
        if fileItem.kind == .added || oldLines.isEmpty {
            if newLines.isEmpty {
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
                AgentDiffLine(
                    kind: .added,
                    oldLineNumber: nil,
                    newLineNumber: index + 1,
                    text: text
                )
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

        // Обработка полностью удалённого файла
        if fileItem.kind == .deleted || newLines.isEmpty {
            if oldLines.isEmpty {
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
                AgentDiffLine(
                    kind: .deleted,
                    oldLineNumber: index + 1,
                    newLineNumber: nil,
                    text: text
                )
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

        let removedOldLineNumbers: Set<Int>
        let insertedNewLineNumbers: Set<Int>
        if let knownRemoved = knownRemovedOldLineNumbers,
           let knownInserted = knownInsertedNewLineNumbers {
            removedOldLineNumbers = knownRemoved
            insertedNewLineNumbers = knownInserted
        } else {
            let computed = computeModifiedLineNumberSets(oldLines: oldLines, newLines: newLines)
            removedOldLineNumbers = computed.removedOld
            insertedNewLineNumbers = computed.insertedNew
        }

        var rawLines: [AgentDiffLine] = []
        rawLines.reserveCapacity(max(oldLines.count, newLines.count) + insertedNewLineNumbers.count)
        var oldIdx = 0
        var newIdx = 0
        while oldIdx < oldLines.count || newIdx < newLines.count {
            let oldLineNum = oldIdx + 1
            let newLineNum = newIdx + 1
            if oldIdx < oldLines.count && removedOldLineNumbers.contains(oldLineNum) {
                rawLines.append(AgentDiffLine(
                    kind: .deleted,
                    oldLineNumber: oldLineNum,
                    newLineNumber: nil,
                    text: oldLines[oldIdx]
                ))
                oldIdx += 1
            } else if newIdx < newLines.count && insertedNewLineNumbers.contains(newLineNum) {
                rawLines.append(AgentDiffLine(
                    kind: .added,
                    oldLineNumber: nil,
                    newLineNumber: newLineNum,
                    text: newLines[newIdx]
                ))
                newIdx += 1
            } else {
                let text = oldIdx < oldLines.count
                    ? oldLines[oldIdx]
                    : (newIdx < newLines.count ? newLines[newIdx] : "")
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

        let changedIndices = rawLines.indices.filter { rawLines[$0].kind != .context }
        guard !changedIndices.isEmpty else {
            if rawLines.isEmpty {
                return AgentFileDiffDocument(
                    fileItem: fileItem,
                    segments: [],
                    oldLines: oldLines,
                    newLines: newLines,
                    isBinary: false
                )
            }
            return AgentFileDiffDocument(
                fileItem: fileItem,
                segments: [.hunk(id: UUID(), lines: rawLines)],
                oldLines: oldLines,
                newLines: newLines,
                isBinary: false
            )
        }

        var isKept = Array(repeating: false, count: rawLines.count)
        for idx in changedIndices {
            let lower = max(0, idx - contextLines)
            let upper = min(rawLines.count - 1, idx + contextLines)
            for k in lower...upper {
                isKept[k] = true
            }
        }

        // Мостим короткие неизменённые промежутки (длиной <= contextLines)
        var scanIdx = 0
        while scanIdx < isKept.count {
            if !isKept[scanIdx] {
                let start = scanIdx
                while scanIdx < isKept.count && !isKept[scanIdx] {
                    scanIdx += 1
                }
                let length = scanIdx - start
                if length <= contextLines {
                    for j in start..<scanIdx {
                        isKept[j] = true
                    }
                }
            } else {
                scanIdx += 1
            }
        }

        // Формируем сегменты .hunk и .collapsed
        var segments: [AgentDiffSegment] = []
        var cursor = 0
        while cursor < isKept.count {
            let start = cursor
            let kept = isKept[cursor]
            while cursor < isKept.count && isKept[cursor] == kept {
                cursor += 1
            }
            if kept {
                let hunkLines = Array(rawLines[start..<cursor])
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

        return AgentFileDiffDocument(
            fileItem: fileItem,
            segments: segments,
            oldLines: oldLines,
            newLines: newLines,
            isBinary: false
        )
    }

    /// Раскрывает скрытые строки контекста в указанном диапазоне `rangeID`.
    /// Извлекает до `maxExpandLines` строк, сливая их с соседними `.hunk` сегментами
    /// или оставляя уменьшенный `.collapsed` для нераскрытого остатка.
    public func expandingCollapsedRange(
        id rangeID: UUID,
        maxExpandLines: Int = defaultExpandStepLineCount
    ) -> AgentFileDiffDocument {
        guard let idx = segments.firstIndex(where: {
            if case .collapsed(let r) = $0, r.id == rangeID { return true }
            return false
        }) else {
            return self
        }

        guard case .collapsed(let range) = segments[idx] else {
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
        var expandedLines: [AgentDiffLine] = []
        expandedLines.reserveCapacity(linesToExpand)

        for offset in 0..<linesToExpand {
            let oldNum = range.startOldLine + offset
            let newNum = range.startNewLine + offset
            let lineText: String
            if newNum - 1 >= 0 && newNum - 1 < newLines.count {
                lineText = newLines[newNum - 1]
            } else if oldNum - 1 >= 0 && oldNum - 1 < oldLines.count {
                lineText = oldLines[oldNum - 1]
            } else {
                lineText = ""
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
            expandedLines.append(AgentDiffLine(
                kind: lineKind,
                oldLineNumber: resolvedOldNum,
                newLineNumber: resolvedNewNum,
                text: lineText
            ))
        }

        var updatedSegments = segments
        let prevIsHunk = (idx > 0) && updatedSegments[idx - 1].isHunk
        let nextIsHunk = (idx + 1 < updatedSegments.count) && updatedSegments[idx + 1].isHunk

        if linesToExpand == hiddenCount {
            if prevIsHunk && nextIsHunk {
                if case .hunk(let prevID, let prevLines) = updatedSegments[idx - 1],
                   case .hunk(_, let nextLines) = updatedSegments[idx + 1] {
                    let mergedLines = prevLines + expandedLines + nextLines
                    updatedSegments[idx - 1] = .hunk(id: prevID, lines: mergedLines)
                    updatedSegments.remove(at: idx + 1)
                    updatedSegments.remove(at: idx)
                }
            } else if prevIsHunk {
                if case .hunk(let prevID, let prevLines) = updatedSegments[idx - 1] {
                    updatedSegments[idx - 1] = .hunk(id: prevID, lines: prevLines + expandedLines)
                    updatedSegments.remove(at: idx)
                }
            } else if nextIsHunk {
                if case .hunk(let nextID, let nextLines) = updatedSegments[idx + 1] {
                    updatedSegments[idx + 1] = .hunk(id: nextID, lines: expandedLines + nextLines)
                    updatedSegments.remove(at: idx)
                }
            } else {
                updatedSegments[idx] = .hunk(id: UUID(), lines: expandedLines)
            }
        } else {
            let remainder = AgentDiffCollapsedRange(
                id: UUID(),
                startOldLine: range.startOldLine + linesToExpand,
                endOldLine: range.endOldLine,
                startNewLine: range.startNewLine + linesToExpand,
                endNewLine: range.endNewLine
            )
            if prevIsHunk {
                if case .hunk(let prevID, let prevLines) = updatedSegments[idx - 1] {
                    updatedSegments[idx - 1] = .hunk(id: prevID, lines: prevLines + expandedLines)
                    updatedSegments[idx] = .collapsed(remainder)
                }
            } else {
                updatedSegments[idx] = .collapsed(remainder)
                updatedSegments.insert(.hunk(id: UUID(), lines: expandedLines), at: idx)
            }
        }

        return AgentFileDiffDocument(
            fileItem: fileItem,
            segments: updatedSegments,
            oldLines: oldLines,
            newLines: newLines,
            isBinary: isBinary
        )
    }

    // MARK: - Детерминированный Anchored Myers Diff (1-based номера изменённых строк)

    private static func computeModifiedLineNumberSets(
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
        while oStart < oldEnd && nStart < newEnd && oldLines[oStart] == newLines[nStart] {
            oStart += 1
            nStart += 1
        }

        var oEnd = oldEnd
        var nEnd = newEnd
        while oEnd > oStart && nEnd > nStart && oldLines[oEnd - 1] == newLines[nEnd - 1] {
            oEnd -= 1
            nEnd -= 1
        }

        if oStart == oEnd {
            for idx in nStart..<nEnd {
                insertedNew.insert(idx + 1)
            }
            return
        }
        if nStart == nEnd {
            for idx in oStart..<oEnd {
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
        for idx in oStart..<oEnd {
            let line = oldLines[idx]
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }
            if oldDuplicate.contains(line) { continue }
            if oldUniqueIndex[line] != nil {
                oldUniqueIndex.removeValue(forKey: line)
                oldDuplicate.insert(line)
            } else {
                oldUniqueIndex[line] = idx
            }
        }

        var newUniqueIndex: [String: Int] = [:]
        var newDuplicate: Set<String> = []
        for idx in nStart..<nEnd {
            let line = newLines[idx]
            guard oldUniqueIndex[line] != nil else { continue }
            if newDuplicate.contains(line) { continue }
            if newUniqueIndex[line] != nil {
                newUniqueIndex.removeValue(forKey: line)
                newDuplicate.insert(line)
            } else {
                newUniqueIndex[line] = idx
            }
        }

        var anchors: [(oldIdx: Int, newIdx: Int)] = []
        var lastNewIdx = nStart - 1
        for oIdx in oStart..<oEnd {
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
            while cursorOld < oEnd && cursorNew < nEnd && oldLines[cursorOld] == newLines[cursorNew] {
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
        let oldWindow = Array(oldLines[oldStart..<oldEnd])
        let newWindow = Array(newLines[newStart..<newEnd])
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
