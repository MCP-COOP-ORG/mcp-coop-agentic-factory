//
//  ConversationContentParser.swift
//  MCP Coop: Agentic Factory
//  Domain/Models
//  Чистый синтаксический парсер контента диалога агента: разбиение на markdown-параграфы и блоки кода (с поддержкой незакрытых блоков при стриминге), извлечение устаревших инлайн-инструментов и быстрый расчет диффа строк (SDD AC-6, AC-7, AC-8 / Clean Architecture / Sendable / Zero Magic)
//

import Foundation

// MARK: - Централизованные синтаксические токены парсера диалога (Zero Magic Strings)

nonisolated private enum ConversationParserTokens: Sendable {
    static let codeFenceDelimiter = "```"
    static let spaceCharacter: Character = " "
    static let openParenthesisCharacter: Character = "("
    static let closeParenthesisCharacter: Character = ")"
    static let newlineCharacter: Character = "\n"
    static let carriageReturnNewline = "\r\n"
    static let newlineString = "\n"
    static let maxLCSMatrixCells: Int = 2_500_000
}

/// Чистый доменный парсер содержимого ответов агента и вычисления метрик изменений (`Domain Layer`).
nonisolated public enum ConversationContentParser: Sendable {

    // MARK: - 1. Парсинг структурированных блоков Markdown (AC-7)

    /// Разбивает сырой текст ответа агента на массив блоков Markdown: текстовые абзацы и подсвечиваемые блоки кода.
    /// Корректно обрабатывает потоковый незакрытый блок кода во время живого стриминга (AC-7).
    public static func parseMarkdownBlocks(from rawText: String) -> [ConversationMarkdownBlock] {
        let cleanText = rawText.replacingOccurrences(
            of: ConversationParserTokens.carriageReturnNewline,
            with: ConversationParserTokens.newlineString
        )

        guard !cleanText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return []
        }

        var blocks: [ConversationMarkdownBlock] = []
        var nextBlockID = 0

        var currentTextLines: [String] = []
        var inCodeBlock = false
        var currentCodeLanguage: String? = nil
        var currentCodeLines: [String] = []

        func flushTextParagraph() {
            let joined = currentTextLines.joined(separator: ConversationParserTokens.newlineString)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !joined.isEmpty {
                blocks.append(.textParagraph(id: nextBlockID, text: joined))
                nextBlockID += 1
            }
            currentTextLines.removeAll()
        }

        let lines = cleanText.components(separatedBy: ConversationParserTokens.newlineString)
        for line in lines {
            let trimmedLeading = line.trimmingCharacters(in: .whitespaces)

            if inCodeBlock {
                if trimmedLeading.hasPrefix(ConversationParserTokens.codeFenceDelimiter) {
                    // Закрытие текущего блока кода
                    let code = currentCodeLines.joined(separator: ConversationParserTokens.newlineString)
                        .trimmingCharacters(in: .newlines)
                    blocks.append(.codeBlock(id: nextBlockID, language: currentCodeLanguage, code: code))
                    nextBlockID += 1
                    inCodeBlock = false
                    currentCodeLanguage = nil
                    currentCodeLines.removeAll()
                } else {
                    currentCodeLines.append(line)
                }
            } else {
                if trimmedLeading.hasPrefix(ConversationParserTokens.codeFenceDelimiter) {
                    let afterFirstFence = trimmedLeading.dropFirst(ConversationParserTokens.codeFenceDelimiter.count)

                    // Однострочный блок кода вида ```lang code```
                    if let closingRange = afterFirstFence.range(of: ConversationParserTokens.codeFenceDelimiter) {
                        flushTextParagraph()
                        let inside = String(afterFirstFence[..<closingRange.lowerBound])
                            .trimmingCharacters(in: .whitespaces)
                        let (lang, code) = parseInlineFenceLanguageAndCode(inside)
                        blocks.append(.codeBlock(id: nextBlockID, language: lang, code: code))
                        nextBlockID += 1

                        let afterClosing = String(afterFirstFence[closingRange.upperBound...])
                            .trimmingCharacters(in: .whitespaces)
                        if !afterClosing.isEmpty {
                            currentTextLines.append(afterClosing)
                        }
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
        }

        // Обработка незакрытого блока при незавершённом живом стриминге
        if inCodeBlock {
            let code = currentCodeLines.joined(separator: ConversationParserTokens.newlineString)
                .trimmingCharacters(in: .newlines)
            blocks.append(.codeBlock(id: nextBlockID, language: currentCodeLanguage, code: code))
            nextBlockID += 1
        } else {
            flushTextParagraph()
        }

        return blocks
    }

    // MARK: - 2. Извлечение устаревших инлайн-шагов инструментов (AC-8)

    /// Извлекает строки статуса вызова инструментов из старых сессий (`▸ [TOOL] toolName(arg)`) в структурированные шаги
    /// и возвращает очищенный от служебных строк текст сообщения для совместимости со старыми записями JSONL (AC-8).
    public static func extractLegacyInlineToolSteps(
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

    // MARK: - 3. Быстрый и детерминированный расчет диффа строк (AC-6)

    /// Быстро и детерминированно считает количество добавленных (`addedLines`) и удалённых (`deletedLines`)
    /// строк между `oldText` (или `nil` для нового файла) и `newText` с оптимизацией общих префикса и суффикса (AC-6).
    public static func computeLineDiffStat(oldText: String?, newText: String) -> AgentDiffLineStat {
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
        while prefix < oldTotal && prefix < newTotal && oldLines[prefix] == newLines[prefix] {
            prefix += 1
        }

        var oldSuffix = oldTotal - 1
        var newSuffix = newTotal - 1
        while oldSuffix >= prefix && newSuffix >= prefix && oldLines[oldSuffix] == newLines[newSuffix] {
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

        let oldSlice = Array(oldLines[prefix...oldSuffix])
        let newSlice = Array(newLines[prefix...newSuffix])

        let lcs = computeLCSLength(oldSlice: oldSlice, newSlice: newSlice)
        let deletedLines = max(0, oldSlice.count - lcs)
        let addedLines = max(0, newSlice.count - lcs)

        return AgentDiffLineStat(addedLines: addedLines, deletedLines: deletedLines)
    }

    // MARK: - Вспомогательные приватные методы (DRY / Single Responsibility)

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
            let argRaw = String(afterPrefix[afterPrefix.index(after: firstParen)..<lastParen])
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
            // Линейная аппроксимация по частотам строк для предотвращения исчерпания памяти на гигантских файлах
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
            for j in 1...newSlice.count {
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
