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
    static let headingHashCharacter: Character = "#"
    static let maxSupportedHeadingLevel = 3
    static let maxATXHeadingHashes = 6
    static let blockquotePrefix = ">"
    static let bulletPrefixes = ["- ", "* ", "+ "]
    static let orderedListDotCharacter: Character = "."
    static let thematicBreakCharacters: Set<Character> = ["-", "*", "_"]
    static let minThematicBreakLength = 3
}

/// Чистый доменный парсер содержимого ответов агента и вычисления метрик изменений.
package enum ConversationContentParser: Sendable {
    /// Разбивает сырой текст ответа агента на структурированные блоки Markdown: заголовки, абзацы, списки, цитаты и
    /// код.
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
        var currentBulletItems: [String] = []
        var currentOrderedStart: Int?
        var currentOrderedItems: [String] = []
        var currentQuoteLines: [String] = []
        var inCodeBlock = false
        var currentCodeLanguage: String?
        var currentCodeLines: [String] = []

        mutating func processLine(_ line: String) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if inCodeBlock {
                processCodeBlockLine(line, trimmed: trimmed)
                return
            }
            if trimmed.hasPrefix(ConversationParserTokens.codeFenceDelimiter) {
                processFenceLine(trimmed: trimmed)
                return
            }
            if trimmed.isEmpty {
                flushOpenTextContainers()
                return
            }
            processStructuredLine(rawLine: line, trimmed: trimmed)
        }

        mutating func finalize() -> [ConversationMarkdownBlock] {
            if inCodeBlock {
                flushCodeBlock()
            } else {
                flushOpenTextContainers()
            }
            return blocks
        }

        private mutating func processCodeBlockLine(_ line: String, trimmed: String) {
            if trimmed.hasPrefix(ConversationParserTokens.codeFenceDelimiter) {
                flushCodeBlock()
            } else {
                currentCodeLines.append(line)
            }
        }

        private mutating func processFenceLine(trimmed: String) {
            let afterFirstFence = trimmed.dropFirst(ConversationParserTokens.codeFenceDelimiter.count)
            if let closingRange = afterFirstFence.range(of: ConversationParserTokens.codeFenceDelimiter) {
                processInlineFence(afterFirstFence: afterFirstFence, closingRange: closingRange)
                return
            }
            flushOpenTextContainers()
            inCodeBlock = true
            let rawLang = afterFirstFence.trimmingCharacters(in: .whitespaces)
            let langToken = rawLang.components(separatedBy: .whitespaces).first
            currentCodeLanguage = (langToken?.isEmpty == false) ? langToken : nil
            currentCodeLines.removeAll()
        }

        private enum ActiveContainer {
            case paragraph, bulletList, orderedList, blockquote
        }

        private mutating func processStructuredLine(rawLine: String, trimmed: String) {
            if isThematicBreak(trimmed) {
                flushOpenTextContainers()
                blocks.append(.thematicBreak(id: allocateBlockID()))
                return
            }
            if let (level, headingText) = parseHeading(trimmed) {
                flushOpenTextContainers()
                blocks.append(.heading(id: allocateBlockID(), level: level, text: headingText))
                return
            }
            if let quoteText = parseBlockquoteLine(trimmed) {
                flushOpenTextContainers(keeping: .blockquote)
                currentQuoteLines.append(quoteText)
                return
            }
            if let bulletItem = parseBulletItem(trimmed) {
                flushOpenTextContainers(keeping: .bulletList)
                currentBulletItems.append(bulletItem)
                return
            }
            if let (number, orderedItem) = parseOrderedItem(trimmed) {
                flushOpenTextContainers(keeping: .orderedList)
                if currentOrderedStart == nil {
                    currentOrderedStart = number
                }
                currentOrderedItems.append(orderedItem)
                return
            }
            flushOpenTextContainers(keeping: .paragraph)
            currentTextLines.append(rawLine)
        }

        private mutating func allocateBlockID() -> Int {
            let id = nextBlockID
            nextBlockID += 1
            return id
        }

        private mutating func flushOpenTextContainers(keeping active: ActiveContainer? = nil) {
            if active != .paragraph {
                flushTextParagraph()
            }
            if active != .bulletList {
                flushBulletList()
            }
            if active != .orderedList {
                flushOrderedList()
            }
            if active != .blockquote {
                flushBlockquote()
            }
        }

        private mutating func flushTextParagraph() {
            let joined = currentTextLines.joined(separator: ConversationParserTokens.newlineString)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !joined.isEmpty {
                blocks.append(.textParagraph(id: allocateBlockID(), text: joined))
            }
            currentTextLines.removeAll()
        }

        private mutating func flushBulletList() {
            guard !currentBulletItems.isEmpty else { return }
            blocks.append(.bulletList(id: allocateBlockID(), items: currentBulletItems))
            currentBulletItems.removeAll()
        }

        private mutating func flushOrderedList() {
            guard !currentOrderedItems.isEmpty else { return }
            let start = currentOrderedStart ?? 1
            blocks.append(.orderedList(id: allocateBlockID(), start: start, items: currentOrderedItems))
            currentOrderedItems.removeAll()
            currentOrderedStart = nil
        }

        private mutating func flushBlockquote() {
            let joined = currentQuoteLines.joined(separator: ConversationParserTokens.newlineString)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !joined.isEmpty {
                blocks.append(.blockquote(id: allocateBlockID(), text: joined))
            }
            currentQuoteLines.removeAll()
        }

        private mutating func flushCodeBlock() {
            let code = currentCodeLines.joined(separator: ConversationParserTokens.newlineString)
                .trimmingCharacters(in: .newlines)
            blocks.append(.codeBlock(id: allocateBlockID(), language: currentCodeLanguage, code: code))
            inCodeBlock = false
            currentCodeLanguage = nil
            currentCodeLines.removeAll()
        }

        private mutating func processInlineFence(
            afterFirstFence: Substring,
            closingRange: Range<Substring.Index>
        ) {
            flushOpenTextContainers()
            let inside = String(afterFirstFence[..<closingRange.lowerBound])
                .trimmingCharacters(in: .whitespaces)
            let (lang, code) = ConversationContentParser.parseInlineFenceLanguageAndCode(inside)
            blocks.append(.codeBlock(id: allocateBlockID(), language: lang, code: code))

            let afterClosing = String(afterFirstFence[closingRange.upperBound...])
                .trimmingCharacters(in: .whitespaces)
            if !afterClosing.isEmpty {
                currentTextLines.append(afterClosing)
            }
        }

        private func isThematicBreak(_ trimmed: String) -> Bool {
            let compact = trimmed.filter { $0 != ConversationParserTokens.spaceCharacter }
            guard compact.count >= ConversationParserTokens.minThematicBreakLength,
                  let first = compact.first,
                  ConversationParserTokens.thematicBreakCharacters.contains(first) else {
                return false
            }
            return compact.allSatisfy { $0 == first }
        }

        private func parseHeading(_ trimmed: String) -> (Int, String)? {
            var hashCount = 0
            for char in trimmed {
                if char == ConversationParserTokens.headingHashCharacter {
                    hashCount += 1
                } else {
                    break
                }
            }
            guard hashCount >= 1, hashCount <= ConversationParserTokens.maxATXHeadingHashes else {
                return nil
            }
            let remainder = trimmed.dropFirst(hashCount)
            guard remainder.first == ConversationParserTokens.spaceCharacter else {
                return nil
            }
            let title = remainder.trimmingCharacters(in: .whitespaces)
            guard !title.isEmpty else { return nil }
            let clampedLevel = min(hashCount, ConversationParserTokens.maxSupportedHeadingLevel)
            return (clampedLevel, title)
        }

        private func parseBlockquoteLine(_ trimmed: String) -> String? {
            guard trimmed.hasPrefix(ConversationParserTokens.blockquotePrefix) else { return nil }
            return String(trimmed.dropFirst(ConversationParserTokens.blockquotePrefix.count))
                .trimmingCharacters(in: .whitespaces)
        }

        private func parseBulletItem(_ trimmed: String) -> String? {
            for prefix in ConversationParserTokens.bulletPrefixes where trimmed.hasPrefix(prefix) {
                let text = String(trimmed.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
                return text.isEmpty ? nil : text
            }
            return nil
        }

        private func parseOrderedItem(_ trimmed: String) -> (Int, String)? {
            guard let dotIndex = trimmed.firstIndex(of: ConversationParserTokens.orderedListDotCharacter) else {
                return nil
            }
            let numberPart = trimmed[..<dotIndex]
            guard !numberPart.isEmpty, let number = Int(numberPart) else { return nil }
            let afterDot = trimmed[trimmed.index(after: dotIndex)...]
            guard afterDot.first == ConversationParserTokens.spaceCharacter else { return nil }
            let text = afterDot.trimmingCharacters(in: .whitespaces)
            return text.isEmpty ? nil : (number, text)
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
}
