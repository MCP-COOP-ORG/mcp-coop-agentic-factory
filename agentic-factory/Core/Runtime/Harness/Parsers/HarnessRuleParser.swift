//
//  HarnessRuleParser.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Harness/Parsers
//  Парсер файлов правил Markdown (AGENTS.md, CLAUDE.md, GEMINI.md, rules/*.md): извлечение заголовков H1/H2 и оценка токенов (SDD AC-3 / SRP / Zero Magic)
//

import Foundation

/// Утилита детерминированной оценки количества токенов по байтам UTF-8 (`UTF-8 byteLength / 4`).
nonisolated public enum HarnessRuleParser: Sendable {
    /// Оценивает количество токенов для произвольной текстовой строки (`max(1, (utf8Count + 3) / 4)`).
    public static func estimateTokens(for text: String) -> Int {
        let byteCount = text.utf8.count
        guard byteCount > 0 else { return 0 }
        return max(HarnessTokens.minEstimatedTokens, (byteCount + HarnessTokens.charsPerTokenEstimate - 1) / HarnessTokens.charsPerTokenEstimate)
    }

    /// Оценивает количество токенов по известному размеру UTF-8 байтов (`max(1, (bytes + 3) / 4)`).
    public static func estimateTokens(forByteCount byteCount: Int) -> Int {
        guard byteCount > 0 else { return 0 }
        return max(HarnessTokens.minEstimatedTokens, (byteCount + HarnessTokens.charsPerTokenEstimate - 1) / HarnessTokens.charsPerTokenEstimate)
    }
}

nonisolated extension WorkspaceHarnessScanner {
    // MARK: - Парсинг Rules (AGENTS.md, CLAUDE.md, GEMINI.md, rules/*.md — AC-3)

    func scanRulesDirectory(
        at rulesDirURL: URL,
        scope: HarnessScope,
        pluginName: String?,
        displayBaseURL: URL,
        displayPrefix: String,
        fileManager: FileManager,
        seenCanonicalPaths: inout Set<String>
    ) -> [HarnessEntityDescriptor] {
        let markdownFiles = listChildFiles(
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
                fileManager: fileManager,
                seenCanonicalPaths: &seenCanonicalPaths
            )
        }
    }

    func parseRuleFileIfValid(
        at fileURL: URL,
        scope: HarnessScope,
        pluginName: String?,
        displayBaseURL: URL,
        displayPrefix: String,
        fileManager: FileManager,
        seenCanonicalPaths: inout Set<String>
    ) -> HarnessEntityDescriptor? {
        guard isRegularReadableFile(at: fileURL, fileManager: fileManager) else {
            return nil
        }

        let canonicalPath = fileURL.resolvingSymlinksInPath().standardizedFileURL.path
        guard seenCanonicalPaths.insert(canonicalPath).inserted else {
            return nil
        }

        guard let rawContent = try? String(contentsOf: fileURL, encoding: .utf8) else {
            return nil
        }
        let trimmedContent = rawContent.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedContent.isEmpty else {
            return nil
        }

        let (firstH1Heading, sectionHeadings) = extractMarkdownHeadings(from: rawContent)
        let resolvedTitle = firstH1Heading ?? fileURL.lastPathComponent
        let sectionCount = max(ParserTokens.minimumSectionCount, sectionHeadings.count)
        let estimatedTokens = HarnessRuleParser.estimateTokens(for: rawContent)
        let sourceDisplayPath = formatSourceDisplayPath(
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

    func extractMarkdownHeadings(from markdown: String) -> (firstH1: String?, headings: [String]) {
        var firstH1: String?
        var headings: [String] = []
        var isInsideFencedCodeBlock = false
        let lines = markdown.components(separatedBy: .newlines)

        for rawLine in lines {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix(ParserTokens.markdownCodeFence) {
                isInsideFencedCodeBlock.toggle()
                continue
            }
            guard !isInsideFencedCodeBlock else {
                continue
            }

            if trimmed.hasPrefix(ParserTokens.markdownH1Prefix) {
                let headingText = String(trimmed.dropFirst(ParserTokens.markdownH1Prefix.count))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !headingText.isEmpty {
                    if firstH1 == nil {
                        firstH1 = headingText
                    }
                    headings.append(headingText)
                }
            } else if trimmed.hasPrefix(ParserTokens.markdownH2Prefix) {
                let headingText = String(trimmed.dropFirst(ParserTokens.markdownH2Prefix.count))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !headingText.isEmpty {
                    headings.append(headingText)
                }
            }
        }

        return (firstH1, headings)
    }

}
