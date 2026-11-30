// ABOUTME: EngineRuntime/Harness/HarnessSkillParser.swift
// ROLE: Парсер пакетов навыков SKILL.md по спецификации AAIF agentskills.io (YAML frontmatter, политика вызова, scripts/ и references/).
// BOUNDARIES: Чистый nonisolated-парсер; запрещены исполнение скриптов навыка, сетевые запросы и UI-зависимости.
// CONTEXT: Используется WorkspaceHarnessScanner для индексации локальных и глобальных навыков, питая SlashCommandCatalogService и компилятор промпта.

package import Domain
package import Foundation
import EngineSandbox

/// Парсер директорий навыков `skills/<name>/SKILL.md` и метаданных YAML frontmatter по спецификации `agentskills.io`.
package enum HarnessSkillParser: Sendable {
    /// Разобранные метаданные заголовка YAML frontmatter и первого абзаца тела `SKILL.md`.
    package struct SkillFrontmatterResult: Sendable, Equatable {
        package var name: String?
        package var description: String?
        package var compatibility: String?
        package var allowedTools: [String]
        package var isUserInvocable: Bool
        package var isModelInvocationDisabled: Bool
        package var argumentHint: String?
        package var firstBodyParagraph: String

        package init(
            name: String? = nil,
            description: String? = nil,
            compatibility: String? = nil,
            allowedTools: [String] = [],
            isUserInvocable: Bool = true,
            isModelInvocationDisabled: Bool = false,
            argumentHint: String? = nil,
            firstBodyParagraph: String = ""
        ) {
            self.name = name
            self.description = description
            self.compatibility = compatibility
            self.allowedTools = allowedTools
            self.isUserInvocable = isUserInvocable
            self.isModelInvocationDisabled = isModelInvocationDisabled
            self.argumentHint = argumentHint
            self.firstBodyParagraph = firstBodyParagraph
        }
    }

    /// Сканирует все вложенные папки внутри `skills/` и возвращает валидные дескрипторы навыков.
    package static func scanSkillsDirectory(
        at skillsDirURL: URL,
        scope: HarnessScope,
        pluginName: String?,
        displayBaseURL: URL,
        displayPrefix: String,
        assembler: inout WorkspaceHarnessCatalogAssembler,
        fileManager: FileManager = .default
    ) -> [HarnessEntityDescriptor] {
        let skillFolders = WorkspaceHarnessCatalogAssembler.listChildDirectories(
            in: skillsDirURL,
            fileManager: fileManager
        )
        return skillFolders.compactMap { skillFolderURL in
            parseSkillFolderIfValid(
                at: skillFolderURL,
                scope: scope,
                pluginName: pluginName,
                displayBaseURL: displayBaseURL,
                displayPrefix: displayPrefix,
                assembler: &assembler,
                fileManager: fileManager
            )
        }
    }

    /// Парсит пакет навыка `SKILL.md` вместе с инвентаризацией вложенных папок `scripts/` и `references/`.
    package static func parseSkillFolderIfValid(
        at skillFolderURL: URL,
        scope: HarnessScope,
        pluginName: String?,
        displayBaseURL: URL,
        displayPrefix: String,
        assembler: inout WorkspaceHarnessCatalogAssembler,
        fileManager: FileManager = .default
    ) -> HarnessEntityDescriptor? {
        let skillFileURL = skillFolderURL.appendingPathComponent(
            SandboxTokens.skillMarkdownFileName,
            isDirectory: false
        )
        guard let canonicalPath = assembler.claimUniqueReadableFile(
            at: skillFileURL,
            kind: .skill,
            fileManager: fileManager
        ), let rawContent = try? String(contentsOf: skillFileURL, encoding: .utf8) else {
            return nil
        }
        let trimmedContent = rawContent.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedContent.isEmpty else {
            return nil
        }

        let parsedFrontmatter = parseSkillFrontmatterAndBody(from: rawContent)
        return buildSkillDescriptor(
            skillFolderURL: skillFolderURL,
            skillFileURL: skillFileURL,
            canonicalPath: canonicalPath,
            parsedFrontmatter: parsedFrontmatter,
            context: SkillDescriptorContext(
                scope: scope,
                pluginName: pluginName,
                displayBaseURL: displayBaseURL,
                displayPrefix: displayPrefix,
                fileManager: fileManager
            )
        )
    }

    private struct SkillDescriptorContext {
        let scope: HarnessScope
        let pluginName: String?
        let displayBaseURL: URL
        let displayPrefix: String
        let fileManager: FileManager
    }

    private static func buildSkillDescriptor(
        skillFolderURL: URL,
        skillFileURL: URL,
        canonicalPath: String,
        parsedFrontmatter: SkillFrontmatterResult,
        context: SkillDescriptorContext
    ) -> HarnessEntityDescriptor {
        let scope = context.scope
        let pluginName = context.pluginName
        let displayBaseURL = context.displayBaseURL
        let displayPrefix = context.displayPrefix
        let fileManager = context.fileManager
        let fallbackName = skillFolderURL.lastPathComponent
        let title = (parsedFrontmatter.name?.isEmpty == false ? parsedFrontmatter.name : nil) ?? fallbackName
        let description = parsedFrontmatter.description ?? parsedFrontmatter.firstBodyParagraph

        let scriptNames = WorkspaceHarnessCatalogAssembler.listChildFiles(
            in: skillFolderURL.appendingPathComponent(SandboxTokens.scriptsFolderName, isDirectory: true),
            matchingExtension: nil,
            fileManager: fileManager
        ).map(\.lastPathComponent)
        let referenceNames = WorkspaceHarnessCatalogAssembler.listChildFiles(
            in: skillFolderURL.appendingPathComponent(SandboxTokens.referencesFolderName, isDirectory: true),
            matchingExtension: nil,
            fileManager: fileManager
        ).map(\.lastPathComponent)

        let sourceDisplayPath = WorkspaceHarnessCatalogAssembler.formatSourceDisplayPath(
            for: skillFileURL,
            baseURL: displayBaseURL,
            prefix: displayPrefix
        )
        let uniqueKey = pluginName.map { "\($0)\(HarnessTokens.idComponentSeparator)\(title)" } ?? title
        let id = HarnessEntityDescriptor.makeDeterministicID(
            scope: scope,
            kind: .skill,
            uniqueKey: uniqueKey
        )

        let invocationPolicy = AAIFSkillInvocationPolicy(
            isUserInvocable: parsedFrontmatter.isUserInvocable,
            isModelInvocationDisabled: parsedFrontmatter.isModelInvocationDisabled,
            argumentHint: parsedFrontmatter.argumentHint
        )

        return HarnessEntityDescriptor(
            id: id,
            kind: .skill,
            scope: scope,
            pluginName: pluginName,
            title: title,
            sourceDisplayPath: sourceDisplayPath,
            canonicalFilePath: canonicalPath,
            payload: .skill(
                description: description,
                scriptNames: scriptNames,
                referenceNames: referenceNames,
                compatibility: parsedFrontmatter.compatibility,
                allowedTools: parsedFrontmatter.allowedTools
            ),
            skillInvocationPolicy: invocationPolicy
        )
    }

    /// Извлекает поля YAML frontmatter (`name`, `description`, `compatibility`, `allowed-tools`, политику вызова) и
    /// первый абзац текста.
    package static func parseSkillFrontmatterAndBody(from content: String) -> SkillFrontmatterResult {
        var result = SkillFrontmatterResult()
        let lines = content.components(separatedBy: .newlines)
        var bodyStartIndex = 0

        if let firstLine = lines.first?.trimmingCharacters(in: .whitespaces),
           firstLine == HarnessParserTokens.yamlFrontmatterDelimiter {
            var closingIndex: Int?
            for index in 1 ..< lines.count {
                let candidate = lines[index].trimmingCharacters(in: .whitespaces)
                if candidate == HarnessParserTokens.yamlFrontmatterDelimiter {
                    closingIndex = index
                    break
                }
            }

            if let closingIndex {
                bodyStartIndex = closingIndex + 1
                let frontmatterLines = Array(lines[1 ..< closingIndex])
                parseYAMLFrontmatterLines(frontmatterLines, into: &result)
            }
        }

        if bodyStartIndex < lines.count {
            for rawLine in lines[bodyStartIndex...] {
                let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmed.isEmpty
                    || trimmed.hasPrefix(HarnessParserTokens.markdownHeadingChar)
                    || trimmed == HarnessParserTokens.yamlFrontmatterDelimiter {
                    continue
                }
                result.firstBodyParagraph = trimmed
                break
            }
        }

        return result
    }

    // MARK: - Разбор YAML frontmatter без внешних зависимостей

    private static func parseYAMLFrontmatterLines(
        _ lines: [String],
        into result: inout SkillFrontmatterResult
    ) {
        var index = 0
        while index < lines.count {
            let trimmed = lines[index].trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty,
                  !trimmed.hasPrefix(HarnessParserTokens.yamlCommentPrefix),
                  let colonRange = trimmed.range(of: HarnessParserTokens.yamlKeyValueSeparator) else {
                index += 1
                continue
            }

            let key = String(trimmed[..<colonRange.lowerBound]).trimmingCharacters(in: .whitespaces)
            let rawValue = String(trimmed[colonRange.upperBound...]).trimmingCharacters(in: .whitespaces)
            applyFrontmatterField(key: key, rawValue: rawValue, lines: lines, index: &index, result: &result)
        }
    }

    private static func applyFrontmatterField(
        key: String,
        rawValue: String,
        lines: [String],
        index: inout Int,
        result: inout SkillFrontmatterResult
    ) {
        switch key {
        case HarnessParserTokens.yamlKeyName:
            assignTrimmedScalar(rawValue, to: &result.name)
            index += 1

        case HarnessParserTokens.yamlKeyDescription:
            index = parseDescriptionField(
                rawValue: rawValue,
                lines: lines,
                startIndex: index,
                into: &result.description
            )

        case HarnessParserTokens.yamlKeyCompatibility:
            assignTrimmedScalar(rawValue, to: &result.compatibility)
            index += 1

        case HarnessParserTokens.yamlKeyAllowedTools, HarnessParserTokens.yamlKeyAllowedToolsSnake:
            index = parseAllowedToolsField(
                rawValue: rawValue,
                lines: lines,
                startIndex: index,
                into: &result.allowedTools
            )

        case HarnessParserTokens.yamlKeyUserInvocable, HarnessParserTokens.yamlKeyUserInvocableSnake:
            applyYAMLBoolean(from: rawValue, to: &result.isUserInvocable)
            index += 1

        case HarnessParserTokens.yamlKeyDisableModelInvocation,
             HarnessParserTokens.yamlKeyDisableModelInvocationSnake:
            applyYAMLBoolean(from: rawValue, to: &result.isModelInvocationDisabled)
            index += 1

        case HarnessParserTokens.yamlKeyArgumentHint, HarnessParserTokens.yamlKeyArgumentHintSnake:
            assignTrimmedScalar(rawValue, to: &result.argumentHint)
            index += 1

        default:
            index += 1
        }
    }

    private static func assignTrimmedScalar(_ rawValue: String, to target: inout String?) {
        let cleaned = WorkspaceHarnessCatalogAssembler.stripSurroundingQuotes(from: rawValue)
        if !cleaned.isEmpty {
            target = cleaned
        }
    }

    private static func parseDescriptionField(
        rawValue: String,
        lines: [String],
        startIndex: Int,
        into target: inout String?
    ) -> Int {
        let isBlockScalar = HarnessParserTokens.yamlBlockScalarIndicators.contains(rawValue) || rawValue.isEmpty
        guard isBlockScalar else {
            assignTrimmedScalar(rawValue, to: &target)
            return startIndex + 1
        }

        var blockParts: [String] = []
        var cursor = startIndex + 1
        while cursor < lines.count {
            let nextLine = lines[cursor]
            let isIndented = nextLine.hasPrefix(HarnessParserTokens.spaceIndentation)
                || nextLine.hasPrefix(HarnessParserTokens.tabIndentation)
            let nextTrimmed = nextLine.trimmingCharacters(in: .whitespaces)
            if nextTrimmed.isEmpty {
                cursor += 1
                continue
            }
            guard isIndented else { break }
            blockParts.append(nextTrimmed)
            cursor += 1
        }
        let joined = blockParts.joined(separator: HarnessTokens.spaceSeparator)
        if !joined.isEmpty {
            target = joined
        }
        return cursor
    }

    private static func parseAllowedToolsField(
        rawValue: String,
        lines: [String],
        startIndex: Int,
        into target: inout [String]
    ) -> Int {
        guard rawValue.isEmpty else {
            let bracketStripped = rawValue.trimmingCharacters(
                in: CharacterSet(charactersIn: HarnessParserTokens.yamlBracketChars)
            )
            let separator: Character = bracketStripped.contains(HarnessParserTokens.commaChar)
                ? HarnessParserTokens.commaChar
                : HarnessParserTokens.spaceChar
            target = bracketStripped
                .split(separator: separator)
                .map {
                    WorkspaceHarnessCatalogAssembler.stripSurroundingQuotes(
                        from: String($0).trimmingCharacters(in: .whitespaces)
                    )
                }
                .filter { !$0.isEmpty }
            return startIndex + 1
        }

        var listItems: [String] = []
        var cursor = startIndex + 1
        while cursor < lines.count {
            let nextTrimmed = lines[cursor].trimmingCharacters(in: .whitespaces)
            guard nextTrimmed.hasPrefix(HarnessParserTokens.yamlListItemPrefix) else { break }
            let item = String(nextTrimmed.dropFirst(HarnessParserTokens.yamlListItemPrefix.count))
                .trimmingCharacters(in: .whitespaces)
            let cleaned = WorkspaceHarnessCatalogAssembler.stripSurroundingQuotes(from: item)
            if !cleaned.isEmpty {
                listItems.append(cleaned)
            }
            cursor += 1
        }
        target = listItems
        return cursor
    }

    private static func applyYAMLBoolean(from text: String, to target: inout Bool) {
        let cleaned = WorkspaceHarnessCatalogAssembler.stripSurroundingQuotes(from: text)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        if cleaned == HarnessParserTokens.yamlTrueLiteral || cleaned == HarnessParserTokens.yamlYesLiteral {
            target = true
        } else if cleaned == HarnessParserTokens.yamlFalseLiteral || cleaned == HarnessParserTokens.yamlNoLiteral {
            target = false
        }
    }
}
