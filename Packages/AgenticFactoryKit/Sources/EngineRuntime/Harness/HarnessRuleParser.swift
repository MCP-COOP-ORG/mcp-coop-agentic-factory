// ABOUTME: EngineRuntime/Harness/HarnessRuleParser.swift
// ROLE: Парсер Markdown-файлов правил (AGENTS.md, CLAUDE.md, GEMINI.md, rules/*.md) с извлечением заголовков H1/H2 и оценкой токенов.
// BOUNDARIES: Чистый nonisolated-парсер; запрещены обход корневых папок проекта, запуск процессов, UI-зависимости и магические константы.
// CONTEXT: Поставляет структурированные дескрипторы правил в WorkspaceHarnessScanner и WorkspaceHarnessCatalogAssembler для сборки системного промпта.

package import Domain
package import Foundation
import EngineSandbox

/// Парсер файлов правил Markdown и калькулятор детерминированной оценки веса текста в токенах.
package enum HarnessRuleParser: Sendable {
    /// Оценивает количество токенов для произвольной текстовой строки (`max(1, (utf8Count + 3) / 4)`).
    package static func estimateTokens(for text: String) -> Int {
        HarnessTokens.estimateTokens(for: text)
    }

    /// Оценивает количество токенов по известному размеру UTF-8 байтов (`max(1, (bytes + 3) / 4)`).
    package static func estimateTokens(forByteCount byteCount: Int) -> Int {
        guard byteCount > 0 else { return 0 }
        return max(
            HarnessTokens.minEstimatedTokens,
            (byteCount + HarnessTokens.charsPerTokenEstimate - 1) / HarnessTokens.charsPerTokenEstimate
        )
    }

    /// Сканирует директорию `rules/` и парсит все регулярные читаемые `.md`-файлы без дублирования канонических путей.
    package static func scanRulesDirectory(
        at rulesDirURL: URL,
        scope: HarnessScope,
        pluginName: String?,
        displayBaseURL: URL,
        displayPrefix: String,
        assembler: inout WorkspaceHarnessCatalogAssembler,
        fileManager: FileManager = .default
    ) -> [HarnessEntityDescriptor] {
        let markdownFiles = WorkspaceHarnessCatalogAssembler.listChildFiles(
            in: rulesDirURL,
            matchingExtension: SandboxTokens.markdownFileExtension,
            fileManager: fileManager
        )
        return markdownFiles.compactMap { fileURL in
            parseRuleFileIfValid(
                at: fileURL,
                scope: scope,
                pluginName: pluginName,
                displayBaseURL: displayBaseURL,
                displayPrefix: displayPrefix,
                assembler: &assembler,
                fileManager: fileManager
            )
        }
    }

    /// Парсит отдельный файл правил, игнорируя пустые файлы и симлинк-дубликаты уже зарегистрированных правил.
    package static func parseRuleFileIfValid(
        at fileURL: URL,
        scope: HarnessScope,
        pluginName: String?,
        displayBaseURL: URL,
        displayPrefix: String,
        assembler: inout WorkspaceHarnessCatalogAssembler,
        fileManager: FileManager = .default
    ) -> HarnessEntityDescriptor? {
        guard let canonicalPath = assembler.claimUniqueReadableFile(
            at: fileURL,
            kind: .rule,
            fileManager: fileManager
        ), let rawContent = try? String(contentsOf: fileURL, encoding: .utf8) else {
            return nil
        }
        let trimmedContent = rawContent.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedContent.isEmpty else {
            return nil
        }

        let (firstH1Heading, sectionHeadings) = extractMarkdownHeadings(from: rawContent)
        let resolvedTitle = firstH1Heading ?? fileURL.lastPathComponent
        let sectionCount = max(HarnessParserTokens.minimumSectionCount, sectionHeadings.count)
        let estimatedTokens = estimateTokens(for: rawContent)
        let sourceDisplayPath = WorkspaceHarnessCatalogAssembler.formatSourceDisplayPath(
            for: fileURL,
            baseURL: displayBaseURL,
            prefix: displayPrefix
        )
        let id = HarnessEntityDescriptor.makeDeterministicID(
            scope: scope,
            kind: .rule,
            uniqueKey: sourceDisplayPath
        )

        return HarnessEntityDescriptor(
            id: id,
            kind: .rule,
            scope: scope,
            pluginName: pluginName,
            title: resolvedTitle,
            sourceDisplayPath: sourceDisplayPath,
            canonicalFilePath: canonicalPath,
            payload: .rule(
                sectionCount: sectionCount,
                estimatedTokens: estimatedTokens,
                sectionHeadings: sectionHeadings
            )
        )
    }

    /// Извлекает первый заголовок `H1` и упорядоченный список секций `H1`/`H2`, пропуская содержимое fenced
    /// code-блоков.
    package static func extractMarkdownHeadings(from markdown: String) -> (firstH1: String?, headings: [String]) {
        var firstH1: String?
        var headings: [String] = []
        var isInsideFencedCodeBlock = false
        let lines = markdown.components(separatedBy: .newlines)

        for rawLine in lines {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix(HarnessParserTokens.markdownCodeFence) {
                isInsideFencedCodeBlock.toggle()
                continue
            }
            guard !isInsideFencedCodeBlock else {
                continue
            }

            if trimmed.hasPrefix(HarnessParserTokens.markdownH1Prefix) {
                let headingText = String(trimmed.dropFirst(HarnessParserTokens.markdownH1Prefix.count))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !headingText.isEmpty {
                    if firstH1 == nil {
                        firstH1 = headingText
                    }
                    headings.append(headingText)
                }
            } else if trimmed.hasPrefix(HarnessParserTokens.markdownH2Prefix) {
                let headingText = String(trimmed.dropFirst(HarnessParserTokens.markdownH2Prefix.count))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !headingText.isEmpty {
                    headings.append(headingText)
                }
            }
        }

        return (firstH1, headings)
    }
}
