// ABOUTME: DesignSystem/Primitives/DSMarkdownBlockParser.swift
// ROLE: Чистый презентационный парсер Markdown-текста на структурированные блоки для DSMarkdownBlocksView.
// BOUNDARIES: Запрещены зависимости от Domain, SwiftUI, AppKit, файлового I/O и сетевых вызовов.
// CONTEXT: Изолирует разбор заголовков, списков, цитат, разделителей и кодовых блоков внутри DesignSystem/Primitives.

import Foundation

/// Структурированный блок форматирования Markdown: заголовки, абзацы, списки, цитаты, разделители и код.
package nonisolated enum DSMarkdownBlock: Identifiable, Sendable, Equatable, Hashable {
    case heading(id: Int, level: Int, text: String)
    case textParagraph(id: Int, text: String)
    case bulletList(id: Int, items: [String])
    case orderedList(id: Int, start: Int, items: [String])
    case blockquote(id: Int, text: String)
    case thematicBreak(id: Int)
    case codeBlock(id: Int, language: String?, code: String)

    package var id: Int {
        switch self {
        case let .heading(id, _, _),
             let .textParagraph(id, _),
             let .bulletList(id, _),
             let .orderedList(id, _, _),
             let .blockquote(id, _),
             let .thematicBreak(id),
             let .codeBlock(id, _, _):
            id
        }
    }
}

private nonisolated enum DSMarkdownParserTokens: Sendable {
    static let codeFenceDelimiter = "```"
    static let spaceCharacter: Character = " "
    static let carriageReturnNewline = "\r\n"
    static let newlineString = "\n"
    static let headingHashCharacter: Character = "#"
    static let maxSupportedHeadingLevel = 3
    static let maxATXHeadingHashes = 6
    static let blockquotePrefix = ">"
    static let bulletPrefixes = ["- ", "* ", "+ "]
    static let orderedListDotCharacter: Character = "."
    static let thematicBreakCharacters: Set<Character> = ["-", "*", "_"]
    static let minThematicBreakLength = 3
}

/// Чистый синтаксический парсер Markdown-блоков для редакционной типографики DesignSystem.
package nonisolated enum DSMarkdownBlockParser: Sendable {
    /// Разбивает сырой текст ответа на структурированные блоки Markdown: заголовки, абзацы, списки, цитаты и код.
    package static func parseMarkdownBlocks(from rawText: String) -> [DSMarkdownBlock] {
        let cleanText = rawText.replacingOccurrences(
            of: DSMarkdownParserTokens.carriageReturnNewline,
            with: DSMarkdownParserTokens.newlineString
        )

        guard !cleanText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return []
        }

        var state = MarkdownParseState()
        for line in cleanText.components(separatedBy: DSMarkdownParserTokens.newlineString) {
            state.processLine(line)
        }
        return state.finalize()
    }

    private static func parseInlineFenceLanguageAndCode(_ content: String) -> (language: String?, code: String) {
        if let firstSpaceIndex = content.firstIndex(of: DSMarkdownParserTokens.spaceCharacter) {
            let lang = String(content[..<firstSpaceIndex]).trimmingCharacters(in: .whitespaces)
            let code = String(content[content.index(after: firstSpaceIndex)...]).trimmingCharacters(in: .whitespaces)
            return (lang.isEmpty ? nil : lang, code)
        }
        return (nil, content)
    }

    private struct MarkdownParseState {
        var blocks: [DSMarkdownBlock] = []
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
            if trimmed.hasPrefix(DSMarkdownParserTokens.codeFenceDelimiter) {
                processFenceLine(trimmed: trimmed)
                return
            }
            if trimmed.isEmpty {
                flushOpenTextContainers()
                return
            }
            processStructuredLine(rawLine: line, trimmed: trimmed)
        }

        mutating func finalize() -> [DSMarkdownBlock] {
            if inCodeBlock {
                flushCodeBlock()
            } else {
                flushOpenTextContainers()
            }
            return blocks
        }

        private mutating func processCodeBlockLine(_ line: String, trimmed: String) {
            if trimmed.hasPrefix(DSMarkdownParserTokens.codeFenceDelimiter) {
                flushCodeBlock()
            } else {
                currentCodeLines.append(line)
            }
        }

        private mutating func processFenceLine(trimmed: String) {
            let afterFirstFence = trimmed.dropFirst(DSMarkdownParserTokens.codeFenceDelimiter.count)
            if let closingRange = afterFirstFence.range(of: DSMarkdownParserTokens.codeFenceDelimiter) {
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
            let joined = currentTextLines.joined(separator: DSMarkdownParserTokens.newlineString)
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
            let joined = currentQuoteLines.joined(separator: DSMarkdownParserTokens.newlineString)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !joined.isEmpty {
                blocks.append(.blockquote(id: allocateBlockID(), text: joined))
            }
            currentQuoteLines.removeAll()
        }

        private mutating func flushCodeBlock() {
            let code = currentCodeLines.joined(separator: DSMarkdownParserTokens.newlineString)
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
            let (lang, code) = DSMarkdownBlockParser.parseInlineFenceLanguageAndCode(inside)
            blocks.append(.codeBlock(id: allocateBlockID(), language: lang, code: code))

            let afterClosing = String(afterFirstFence[closingRange.upperBound...])
                .trimmingCharacters(in: .whitespaces)
            if !afterClosing.isEmpty {
                currentTextLines.append(afterClosing)
            }
        }

        private func isThematicBreak(_ trimmed: String) -> Bool {
            let compact = trimmed.filter { $0 != DSMarkdownParserTokens.spaceCharacter }
            guard compact.count >= DSMarkdownParserTokens.minThematicBreakLength,
                  let first = compact.first,
                  DSMarkdownParserTokens.thematicBreakCharacters.contains(first) else {
                return false
            }
            return compact.allSatisfy { $0 == first }
        }

        private func parseHeading(_ trimmed: String) -> (Int, String)? {
            var hashCount = 0
            for char in trimmed {
                if char == DSMarkdownParserTokens.headingHashCharacter {
                    hashCount += 1
                } else {
                    break
                }
            }
            guard hashCount >= 1, hashCount <= DSMarkdownParserTokens.maxATXHeadingHashes else {
                return nil
            }
            let remainder = trimmed.dropFirst(hashCount)
            guard remainder.first == DSMarkdownParserTokens.spaceCharacter else {
                return nil
            }
            let title = remainder.trimmingCharacters(in: .whitespaces)
            guard !title.isEmpty else { return nil }
            let clampedLevel = min(hashCount, DSMarkdownParserTokens.maxSupportedHeadingLevel)
            return (clampedLevel, title)
        }

        private func parseBlockquoteLine(_ trimmed: String) -> String? {
            guard trimmed.hasPrefix(DSMarkdownParserTokens.blockquotePrefix) else { return nil }
            return String(trimmed.dropFirst(DSMarkdownParserTokens.blockquotePrefix.count))
                .trimmingCharacters(in: .whitespaces)
        }

        private func parseBulletItem(_ trimmed: String) -> String? {
            for prefix in DSMarkdownParserTokens.bulletPrefixes where trimmed.hasPrefix(prefix) {
                let text = String(trimmed.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
                return text.isEmpty ? nil : text
            }
            return nil
        }

        private func parseOrderedItem(_ trimmed: String) -> (Int, String)? {
            guard let dotIndex = trimmed.firstIndex(of: DSMarkdownParserTokens.orderedListDotCharacter) else {
                return nil
            }
            let numberPart = trimmed[..<dotIndex]
            guard !numberPart.isEmpty, let number = Int(numberPart) else { return nil }
            let afterDot = trimmed[trimmed.index(after: dotIndex)...]
            guard afterDot.first == DSMarkdownParserTokens.spaceCharacter else { return nil }
            let text = afterDot.trimmingCharacters(in: .whitespaces)
            return text.isEmpty ? nil : (number, text)
        }
    }
}
