// ABOUTME: DesignSystemTests/DSMarkdownBlockParserTests.swift
// ROLE: Модульные тесты презентационного парсера DSMarkdownBlockParser и LRU-кэша DSMarkdownBlockCache.
// BOUNDARIES: Проверяет чистый парсинг Markdown в DesignSystem без зависимостей от Domain и Engine*.
// CONTEXT: Верифицирует детерминированный разбор заголовков, списков, цитат, разделителей и кодовых блоков.

import DesignSystem
import Foundation
import Testing

@Suite("DSMarkdownBlockParser Tests")
struct DSMarkdownBlockParserTests {
    @Test
    func `Парсит закрытые markdown-блоки и подсвечиваемые блоки кода`() {
        let input = """
        Here is the planned solution:
        ```swift
        let status = "success"
        ```
        Verification passed.
        """
        let blocks = DSMarkdownBlockParser.parseMarkdownBlocks(from: input)
        #expect(blocks.count == 3)

        if case let .textParagraph(id0, text0) = blocks[0] {
            #expect(id0 == 0)
            #expect(text0.contains("planned solution"))
        } else {
            Issue.record("Ожидался текстовый параграф 0")
        }

        if case let .codeBlock(id1, lang, code) = blocks[1] {
            #expect(id1 == 1)
            #expect(lang == "swift")
            #expect(code == "let status = \"success\"")
        } else {
            Issue.record("Ожидался блок кода 1")
        }

        if case let .textParagraph(id2, text2) = blocks[2] {
            #expect(id2 == 2)
            #expect(text2.contains("Verification passed"))
        } else {
            Issue.record("Ожидался текстовый параграф 2")
        }
    }

    @Test
    func `Парсит незакрытый блок кода во время стриминга ответа LLM`() {
        let streamingInput = "```bash\necho 'running build...'"
        let blocks = DSMarkdownBlockParser.parseMarkdownBlocks(from: streamingInput)
        #expect(blocks.count == 1)
        if case let .codeBlock(_, lang, code) = blocks[0] {
            #expect(lang == "bash")
            #expect(code == "echo 'running build...'")
        } else {
            Issue.record("Ожидался потоковый блок кода")
        }
    }

    @Test
    func `Парсит заголовки, списки, цитаты, разделители и абзацы Markdown`() {
        let input = """
        ## Summary

        First paragraph line.

        - Alpha item
        - Beta item

        1. Step one
        2. Step two

        > Quoted note

        ---
        """
        let blocks = DSMarkdownBlockParser.parseMarkdownBlocks(from: input)
        #expect(blocks.count == 6)

        if case let .heading(_, level, title) = blocks[0] {
            #expect(level == 2)
            #expect(title == "Summary")
        } else {
            Issue.record("Ожидался заголовок уровня 2")
        }
        if case let .textParagraph(_, text) = blocks[1] {
            #expect(text == "First paragraph line.")
        } else {
            Issue.record("Ожидался абзац")
        }
        if case let .bulletList(_, items) = blocks[2] {
            #expect(items == ["Alpha item", "Beta item"])
        } else {
            Issue.record("Ожидался маркированный список")
        }
        if case let .orderedList(_, start, items) = blocks[3] {
            #expect(start == 1)
            #expect(items == ["Step one", "Step two"])
        } else {
            Issue.record("Ожидался нумерованный список")
        }
        if case let .blockquote(_, text) = blocks[4] {
            #expect(text == "Quoted note")
        } else {
            Issue.record("Ожидалась цитата")
        }
        if case .thematicBreak = blocks[5] {
            // OK
        } else {
            Issue.record("Ожидался горизонтальный разделитель")
        }
    }

    @Test
    func `Парсит инлайн-фенс кода и игнорирует пустые строки`() {
        #expect(DSMarkdownBlockParser.parseMarkdownBlocks(from: "   \n\r\n  ").isEmpty)
        let blocks = DSMarkdownBlockParser.parseMarkdownBlocks(from: "```swift let x = 1``` trailing")
        #expect(blocks.count == 2)
        if case let .codeBlock(_, lang, code) = blocks[0] {
            #expect(lang == "swift")
            #expect(code == "let x = 1")
        } else {
            Issue.record("Ожидался инлайн-блок кода")
        }
        if case let .textParagraph(_, text) = blocks[1] {
            #expect(text == "trailing")
        } else {
            Issue.record("Ожидался хвостовой параграф после инлайн-фенса")
        }
    }
}
