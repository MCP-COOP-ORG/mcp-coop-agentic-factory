// ABOUTME: Domain/ValueObjects/ConversationContentParser.swift
// ROLE: Чистый синтаксический парсер ответов агента на markdown-блоки и подсчёт диффа строк.
// BOUNDARIES: Запрещены зависимости от SwiftUI, сессионных хранилищ и сетевых стримов.
// CONTEXT: Разбор markdown-содержимого ответов агента и подсчёт линейных изменений в Domain.

import Foundation

private enum ConversationParserTokens: Sendable {
    static let codeFenceDelimiter = "```"
    static let spaceCharacter: Character = " "
    static let openParenthesisCharacter: Character = "("
    static let closeParenthesisCharacter: Character = ")"
    static let newlineCharacter: Character = AgentToolTokens.newlineCharacter
    static let carriageReturnNewline = "\r\n"
    static let newlineString = AgentToolTokens.newlineString
    static let maxLCSMatrixCells: Int = 2_500_000
}

/// Чистый доменный парсер содержимого ответов агента и вычисления метрик изменений.
package enum ConversationContentParser: Sendable {
    /// Разбивает сырой текст ответа агента на массив блоков Markdown: текстовые абзацы и подсвечиваемые блоки кода.
    package static func parseMarkdownBlocks(from rawText: String) -> [ConversationMarkdownBlock] {
        let cleanText = rawText.replacingOccurrences(
            of: ConversationParserTokens.carriageReturnNewline,
            with: ConversationParserTokens.newlineString
        )

        guard !cleanText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return []
        }

        var state = MarkdownParseState()
        for line in cleanText.components(separatedBy: ConversationParserTokens.newlineString) {
            state.processLine(line)
        }
        return state.finalize()
    }

    private struct MarkdownParseState {
        var blocks: [ConversationMarkdownBlock] = []
        var nextBlockID = 0
        var currentTextLines: [String] = []
        var inCodeBlock = false
        var currentCodeLanguage: String?
        var currentCodeLines: [String] = []

        mutating func processLine(_ line: String) {
            let trimmedLeading = line.trimmingCharacters(in: .whitespaces)
            if inCodeBlock {
                if trimmedLeading.hasPrefix(ConversationParserTokens.codeFenceDelimiter) {
                    flushCodeBlock()
                } else {
                    currentCodeLines.append(line)
                }
                return
            }

            if trimmedLeading.hasPrefix(ConversationParserTokens.codeFenceDelimiter) {
                let afterFirstFence = trimmedLeading.dropFirst(ConversationParserTokens.codeFenceDelimiter.count)
                if let closingRange = afterFirstFence.range(of: ConversationParserTokens.codeFenceDelimiter) {
                    processInlineFence(afterFirstFence: afterFirstFence, closingRange: closingRange)
                } else {
                    flushTextParagraph()
                    inCodeBlock = true
                    let rawLang = afterFirstFence.trimmingCharacters(in: .whitespaces)
                    let langToken = rawLang.components(separatedBy: .whitespaces).first
                    currentCodeLanguage = (langToken?.isEmpty == false) ? langToken : nil
                    currentCodeLines.removeAll()
                }
            } else {
                currentTextLines.append(line)
            }
        }

        mutating func finalize() -> [ConversationMarkdownBlock] {
            if inCodeBlock {
                flushCodeBlock()
            } else {
                flushTextParagraph()
            }
            return blocks
        }

        private mutating func flushTextParagraph() {
            let joined = currentTextLines.joined(separator: ConversationParserTokens.newlineString)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !joined.isEmpty {
                blocks.append(.textParagraph(id: nextBlockID, text: joined))
                nextBlockID += 1
            }
            currentTextLines.removeAll()
        }

        private mutating func flushCodeBlock() {
            let code = currentCodeLines.joined(separator: ConversationParserTokens.newlineString)
                .trimmingCharacters(in: .newlines)
            blocks.append(.codeBlock(id: nextBlockID, language: currentCodeLanguage, code: code))
            nextBlockID += 1
            inCodeBlock = false
            currentCodeLanguage = nil
            currentCodeLines.removeAll()
        }

        private mutating func processInlineFence(
            afterFirstFence: Substring,
            closingRange: Range<Substring.Index>
        ) {
            flushTextParagraph()
            let inside = String(afterFirstFence[..<closingRange.lowerBound])
                .trimmingCharacters(in: .whitespaces)
            let (lang, code) = ConversationContentParser.parseInlineFenceLanguageAndCode(inside)
            blocks.append(.codeBlock(id: nextBlockID, language: lang, code: code))
            nextBlockID += 1

            let afterClosing = String(afterFirstFence[closingRange.upperBound...])
                .trimmingCharacters(in: .whitespaces)
            if !afterClosing.isEmpty {
                currentTextLines.append(afterClosing)
            }
        }
    }

    /// Извлекает строки статуса вызова инструментов из старых сессий в структурированные шаги.
    package static func extractLegacyInlineToolSteps(
        from rawText: String
    ) -> (cleanedText: String, extractedSteps: [ConversationAgentStepItem]) {
        var cleanedLines: [String] = []
        var extractedSteps: [ConversationAgentStepItem] = []

        let lines = rawText.components(separatedBy: ConversationParserTokens.newlineString)
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix(AgentToolTokens.inlineChatToolPrefix) {
                if let step = parseLegacyInlineToolStep(from: trimmed) {
                    extractedSteps.append(step)
                }
            } else {
                cleanedLines.append(line)
            }
        }

        let rawCleaned = cleanedLines.joined(separator: ConversationParserTokens.newlineString)
        let cleanedText = collapseExcessNewlines(in: rawCleaned).trimmingCharacters(in: .whitespacesAndNewlines)
        return (cleanedText: cleanedText, extractedSteps: extractedSteps)
    }

    /// Быстро и детерминированно считает количество добавленных и удалённых строк.
    package static func computeLineDiffStat(oldText: String?, newText: String) -> AgentDiffLineStat {
        guard let oldText else {
            let addedCount = countLines(in: newText)
            return AgentDiffLineStat(addedLines: addedCount, deletedLines: 0)
        }

        if oldText == newText {
            return AgentDiffLineStat(addedLines: 0, deletedLines: 0)
        }

        if newText.isEmpty {
            let deletedCount = countLines(in: oldText)
            return AgentDiffLineStat(addedLines: 0, deletedLines: deletedCount)
        }

        if oldText.isEmpty {
            let addedCount = countLines(in: newText)
            return AgentDiffLineStat(addedLines: addedCount, deletedLines: 0)
        }

        let oldLines = splitLines(oldText)
        let newLines = splitLines(newText)

        let oldTotal = oldLines.count
        let newTotal = newLines.count

        var prefix = 0
        while prefix < oldTotal, prefix < newTotal, oldLines[prefix] == newLines[prefix] {
            prefix += 1
        }

        var oldSuffix = oldTotal - 1
        var newSuffix = newTotal - 1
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
        let deletedLines = max(0, oldSlice.count - lcs)
        let addedLines = max(0, newSlice.count - lcs)

        return AgentDiffLineStat(addedLines: addedLines, deletedLines: deletedLines)
    }

    private static func parseInlineFenceLanguageAndCode(_ content: String) -> (language: String?, code: String) {
        if let firstSpaceIndex = content.firstIndex(of: ConversationParserTokens.spaceCharacter) {
            let lang = String(content[..<firstSpaceIndex]).trimmingCharacters(in: .whitespaces)
            let code = String(content[content.index(after: firstSpaceIndex)...]).trimmingCharacters(in: .whitespaces)
            return (lang.isEmpty ? nil : lang, code)
        }
        return (nil, content)
    }

    private static func parseLegacyInlineToolStep(from line: String) -> ConversationAgentStepItem? {
        let afterPrefix = line.dropFirst(AgentToolTokens.inlineChatToolPrefix.count)
            .trimmingCharacters(in: .whitespaces)
        guard !afterPrefix.isEmpty else { return nil }

        let toolName: String
        let targetLabel: String?

        if let firstParen = afterPrefix.firstIndex(of: ConversationParserTokens.openParenthesisCharacter),
           let lastParen = afterPrefix.lastIndex(of: ConversationParserTokens.closeParenthesisCharacter),
           firstParen < lastParen {
            toolName = String(afterPrefix[..<firstParen]).trimmingCharacters(in: .whitespaces)
            let argRaw = String(afterPrefix[afterPrefix.index(after: firstParen) ..< lastParen])
                .trimmingCharacters(in: .whitespaces)
            targetLabel = argRaw.isEmpty ? nil : argRaw
        } else {
            toolName = afterPrefix
            targetLabel = nil
        }

        guard !toolName.isEmpty else { return nil }

        let kind: ConversationProcessKind
        let isFileOperation: Bool
        if let toolKind = AgentToolKind(rawValue: toolName) {
            kind = .tool(toolKind)
            isFileOperation = toolKind.isFileOperation
        } else {
            kind = .custom(toolName)
            isFileOperation = false
        }
        let filePath = isFileOperation ? targetLabel : nil

        return ConversationAgentStepItem(
            kind: kind,
            title: toolName,
            targetLabel: targetLabel,
            filePath: filePath,
            diffStat: nil,
            durationMilliseconds: nil,
            status: .succeeded,
            detailContent: nil,
            blobReference: nil
        )
    }

    private static func collapseExcessNewlines(in text: String) -> String {
        var result = ""
        var consecutiveNewlines = 0

        for char in text {
            if char == ConversationParserTokens.newlineCharacter {
                consecutiveNewlines += 1
                if consecutiveNewlines <= 2 {
                    result.append(char)
                }
            } else {
                consecutiveNewlines = 0
                result.append(char)
            }
        }

        return result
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
        let totalCells = oldSlice.count * newSlice.count
        if totalCells > ConversationParserTokens.maxLCSMatrixCells {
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
