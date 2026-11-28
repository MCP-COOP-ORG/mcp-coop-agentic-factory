// ABOUTME: DomainTests/ParsersAndTriggersTests.swift
// ROLE: Модульные тесты парсеров контента сообщений, триггеров композера, слэш-команд, меншенов и MCP-токенов.
// BOUNDARIES: Запрещены платформенные зависимости AppKit/SwiftUI, XCTest и сетевой ввод-вывод.
// CONTEXT: .context/entities/modules/mod-domain.md

import Domain
import Foundation
import Testing

@Suite("ConversationContentParser Markdown & Tool Steps")
struct ConversationContentParserTests {
    @Test
    func `Парсит закрытые markdown-блоки и подсвечиваемые блоки кода`() {
        let input = """
        Here is the planned solution:
        ```swift
        let status = "success"
        ```
        Verification passed.
        """
        let blocks = ConversationContentParser.parseMarkdownBlocks(from: input)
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
        let blocks = ConversationContentParser.parseMarkdownBlocks(from: streamingInput)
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
        let blocks = ConversationContentParser.parseMarkdownBlocks(from: input)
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
    func `Извлекает легаси инлайн-шаги инструментов и очищает текст ответа`() {
        let raw = """
        Thinking finished.
        ▸ [TOOL] read_file(Sources/App/main.swift)
        Proceeding to next step.
        """
        let (cleaned, steps) = ConversationContentParser.extractLegacyInlineToolSteps(from: raw)
        #expect(!cleaned.contains("▸ [TOOL]"))
        #expect(cleaned.contains("Thinking finished."))
        #expect(cleaned.contains("Proceeding to next step."))
        #expect(steps.count == 1)
        #expect(steps[0].kind == .tool(.readFile))
        #expect(steps[0].filePath == "Sources/App/main.swift")
    }

    @Test
    func `Детерминированно считает дифф строк между версиями текста`() {
        let identical = ConversationContentParser.computeLineDiffStat(oldText: "ABC\nDEF", newText: "ABC\nDEF")
        #expect(identical.addedLines == 0)
        #expect(identical.deletedLines == 0)

        let modified = ConversationContentParser.computeLineDiffStat(oldText: "A\nB\nC", newText: "A\nB_mod\nC\nD")
        #expect(modified.addedLines == 2)
        #expect(modified.deletedLines == 1)
    }
}

@Suite("ComposerTriggerScanner & Boundary Parsing")
struct ComposerTriggerScannerTests {
    @Test
    func `Обнаруживает активный триггер слэш-команды в начале строки и после пробела`() {
        let text1 = "/pla"
        let match1 = ComposerTriggerScanner.activeMatch(
            in: text1,
            caretUTF16Offset: 4,
            triggerCharacter: "/",
            isValidQueryCharacter: { $0.isLetter }
        )
        #expect(match1 != nil)
        #expect(match1?.query == "pla")

        let text2 = "Please run /comp"
        let match2 = ComposerTriggerScanner.activeMatch(
            in: text2,
            caretUTF16Offset: text2.count,
            triggerCharacter: "/",
            isValidQueryCharacter: { $0.isLetter }
        )
        #expect(match2 != nil)
        #expect(match2?.query == "comp")
    }

    @Test
    func `Игнорирует триггеры внутри обратных кавычек (кода)`() {
        let text = "Use `/plan` in prompt"
        let match = ComposerTriggerScanner.activeMatch(
            in: text,
            caretUTF16Offset: 10,
            triggerCharacter: "/",
            isValidQueryCharacter: { $0.isLetter }
        )
        #expect(match == nil)
    }

    @Test
    func `Игнорирует триггеры внутри слов без разделителя границы`() {
        let text = "https://example.com/api"
        let match = ComposerTriggerScanner.activeMatch(
            in: text,
            caretUTF16Offset: text.count,
            triggerCharacter: "/",
            isValidQueryCharacter: { $0.isLetter }
        )
        #expect(match == nil)
    }

    @Test
    func `Извлекает все самостоятельные токены триггеров из предложения`() {
        let text = "Look at @Sources/App and @README.md for details, ignore `@ignored`."
        let matches = ComposerTriggerScanner.extractStandaloneTokens(
            in: text,
            triggerCharacter: "@",
            isValidQueryCharacter: { $0.isLetter || $0 == "/" || $0 == "." }
        )
        #expect(matches.count == 2)
        #expect(matches[0].query == "Sources/App")
        #expect(matches[1].query == "README.md")
    }
}

@Suite("SlashCommandDescriptor & SlashCommandTokens")
struct SlashCommandDescriptorTests {
    @Test(arguments: [
        ("Grill Me!", "grill-me"),
        ("Plan 2026", "plan-2026"),
        ("compact_now", "compact-now"),
        ("LEARN", "learn"),
        ("---", "learned-item")
    ])
    func `Нормализует произвольные названия команд в валидный kebab-case slug`(input: String, expected: String) {
        #expect(SlashCommandTokens.sanitizeSlug(input) == expected)
    }

    @Test
    func `Формирует открывающий тег директивы с атрибутами`() {
        let tag = SlashCommandTokens.makeDirectiveOpenTag(
            slug: "plan",
            sourceAttribute: SlashCommandTokens.directiveSourceSystem,
            lifecycleAttribute: SlashCommandExecutionStyle.workflowDirective.rawValue,
            isReadOnly: true
        )
        #expect(tag.contains("name=\"plan\""))
        #expect(tag.contains("read_only=\"true\""))
    }

    @Test
    func `Содержит все 5 встроенных видов слэш-команд`() {
        let allKinds = BuiltInSlashCommandKind.allCases
        #expect(allKinds.count == 5)
        #expect(allKinds.contains(.plan))
        #expect(allKinds.contains(.grillMe))
        #expect(allKinds.contains(.goal))
        #expect(allKinds.contains(.compact))
        #expect(allKinds.contains(.learn))
    }
}

@Suite("AtMentionDomainModels & Ranked Search")
struct AtMentionDomainModelsTests {
    @Test
    func `Проверяет валидность символов поискового запроса автодополнения @`() {
        #expect(AtMentionTokens.isValidAutocompleteQueryCharacter("a"))
        #expect(AtMentionTokens.isValidAutocompleteQueryCharacter("1"))
        #expect(AtMentionTokens.isValidAutocompleteQueryCharacter("/"))
        #expect(AtMentionTokens.isValidAutocompleteQueryCharacter("#"))
        #expect(AtMentionTokens.isValidAutocompleteQueryCharacter("."))
        #expect(!AtMentionTokens.isValidAutocompleteQueryCharacter(" "))
        #expect(!AtMentionTokens.isValidAutocompleteQueryCharacter("@"))
    }

    @Test
    func `Ранжирует кандидатов в AtMentionCatalogSnapshot по весам и точности совпадения`() {
        let candidateExact = AtMentionCandidateDescriptor(
            id: "1",
            category: .filesAndFolders,
            badge: .file,
            insertionToken: "@Package.swift",
            title: "Package.swift",
            target: .workspaceFile(relativePath: "Package.swift")
        )
        let candidatePrefix = AtMentionCandidateDescriptor(
            id: "2",
            category: .filesAndFolders,
            badge: .file,
            insertionToken: "@PackageResolved.swift",
            title: "PackageResolved.swift",
            target: .workspaceFile(relativePath: "PackageResolved.swift")
        )
        let candidateSubstring = AtMentionCandidateDescriptor(
            id: "3",
            category: .filesAndFolders,
            badge: .file,
            insertionToken: "@SomeOtherPackage.swift",
            title: "SomeOtherPackage.swift",
            target: .workspaceFile(relativePath: "SomeOtherPackage.swift")
        )

        let snapshot = AtMentionCatalogSnapshot(
            categories: [.filesAndFolders],
            priorityCandidates: [],
            allCandidates: [candidateSubstring, candidateExact, candidatePrefix]
        )

        let filtered = snapshot.filterCandidates(query: "Package.swift")
        #expect(!filtered.isEmpty)
        #expect(filtered[0].title == "Package.swift")
    }
}

@Suite("MCPDomainTokens Sanitization & Namespacing")
struct MCPDomainTokensTests {
    @Test(arguments: [
        ("PostgreSQL (Production)", "postgresql_production"),
        ("Filesystem - Local", "filesystem_local"),
        ("my-cool-server", "my_cool_server"),
        ("   ", "server")
    ])
    func `Нормализует имя сервера в безопасный слаг неймспейса`(raw: String, expected: String) {
        #expect(MCPDomainTokens.sanitizeServerSlug(raw) == expected)
    }

    @Test
    func `Формирует каноническое неймспейсированное имя инструмента`() {
        let toolName = MCPDomainTokens.makeNamespacedToolName(
            serverSlug: "SQLite DB",
            toolName: "execute_query"
        )
        #expect(toolName == "mcp__sqlite_db__execute_query")
    }
}
