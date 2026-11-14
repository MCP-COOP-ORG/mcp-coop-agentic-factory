// ABOUTME: EngineRuntime/Harness/HarnessSkillParser.swift
// ROLE: Парсер пакетов навыков SKILL.md по спецификации AAIF agentskills.io (YAML frontmatter, политика вызова, scripts/ и references/).
// BOUNDARIES: Запрещены исполнение скриптов навыка, сетевые запросы и UI-зависимости.
// CONTEXT: .context/entities/modules/mod-core-runtime.md

package import Domain
import EngineSandbox
package import Foundation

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
        ) else {
            return nil
        }

        guard let rawContent = try? String(contentsOf: skillFileURL, encoding: .utf8) else {
            return nil
        }
        let trimmedContent = rawContent.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedContent.isEmpty else {
            return nil
        }

        let parsedFrontmatter = parseSkillFrontmatterAndBody(from: rawContent)
        let fallbackName = skillFolderURL.lastPathComponent
        let title: String = if let explicitName = parsedFrontmatter.name, !explicitName.isEmpty {
            explicitName
        } else {
            fallbackName
        }
        let description = parsedFrontmatter.description ?? parsedFrontmatter.firstBodyParagraph

        let scriptsDirURL = skillFolderURL.appendingPathComponent(
            SandboxTokens.scriptsFolderName,
            isDirectory: true
        )
        let referencesDirURL = skillFolderURL.appendingPathComponent(
            SandboxTokens.referencesFolderName,
            isDirectory: true
        )
        let scriptNames = WorkspaceHarnessCatalogAssembler.listChildFiles(
            in: scriptsDirURL,
            matchingExtension: nil,
            fileManager: fileManager
        ).map(\.lastPathComponent)
        let referenceNames = WorkspaceHarnessCatalogAssembler.listChildFiles(
            in: referencesDirURL,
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

    /// Извлекает поля YAML frontmatter (`name`, `description`, `compatibility`, `allowed-tools`, политику вызова) и первый абзац текста.
    package static func parseSkillFrontmatterAndBody(from content: String) -> SkillFrontmatterResult {
        var result = SkillFrontmatterResult()
        let lines = content.components(separatedBy: .newlines)
        var bodyStartIndex = 0

        if let firstLine = lines.first?.trimmingCharacters(in: .whitespaces),
           firstLine == HarnessParserTokens.yamlFrontmatterDelimiter {
            var closingIndex: Int?
            for index in 1..<lines.count {
                let candidate = lines[index].trimmingCharacters(in: .whitespaces)
                if candidate == HarnessParserTokens.yamlFrontmatterDelimiter {
                    closingIndex = index
                    break
                }
            }

            if let closingIndex {
                bodyStartIndex = closingIndex + 1
                let frontmatterLines = Array(lines[1..<closingIndex])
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
            let line = lines[index]
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed.hasPrefix(HarnessParserTokens.yamlCommentPrefix) {
                index += 1
                continue
            }

            guard let colonRange = trimmed.range(of: HarnessParserTokens.yamlKeyValueSeparator) else {
                index += 1
                continue
            }

            let key = String(trimmed[..<colonRange.lowerBound]).trimmingCharacters(in: .whitespaces)
            let rawValue = String(trimmed[colonRange.upperBound...]).trimmingCharacters(in: .whitespaces)

            switch key {
            case HarnessParserTokens.yamlKeyName:
                let cleaned = WorkspaceHarnessCatalogAssembler.stripSurroundingQuotes(from: rawValue)
                if !cleaned.isEmpty {
                    result.name = cleaned
                }
                index += 1

            case HarnessParserTokens.yamlKeyDescription:
                let isBlockScalar = HarnessParserTokens.yamlBlockScalarIndicators.contains(rawValue) || rawValue.isEmpty
                if isBlockScalar {
                    var blockParts: [String] = []
                    index += 1
                    while index < lines.count {
                        let nextLine = lines[index]
                        let isIndented = nextLine.hasPrefix(HarnessParserTokens.spaceIndentation)
                            || nextLine.hasPrefix(HarnessParserTokens.tabIndentation)
                        let nextTrimmed = nextLine.trimmingCharacters(in: .whitespaces)
                        if nextTrimmed.isEmpty {
                            index += 1
                            continue
                        }
                        if isIndented {
                            blockParts.append(nextTrimmed)
                            index += 1
                        } else {
                            break
                        }
                    }
                    let joined = blockParts.joined(separator: HarnessTokens.spaceSeparator)
                    if !joined.isEmpty {
                        result.description = joined
                    }
                } else {
                    let cleaned = WorkspaceHarnessCatalogAssembler.stripSurroundingQuotes(from: rawValue)
                    if !cleaned.isEmpty {
                        result.description = cleaned
                    }
                    index += 1
                }

            case HarnessParserTokens.yamlKeyCompatibility:
                let cleaned = WorkspaceHarnessCatalogAssembler.stripSurroundingQuotes(from: rawValue)
                if !cleaned.isEmpty {
                    result.compatibility = cleaned
                }
                index += 1

            case HarnessParserTokens.yamlKeyAllowedTools, HarnessParserTokens.yamlKeyAllowedToolsSnake:
                if rawValue.isEmpty {
                    var listItems: [String] = []
                    index += 1
                    while index < lines.count {
                        let nextTrimmed = lines[index].trimmingCharacters(in: .whitespaces)
                        if nextTrimmed.hasPrefix(HarnessParserTokens.yamlListItemPrefix) {
                            let item = String(nextTrimmed.dropFirst(HarnessParserTokens.yamlListItemPrefix.count))
                                .trimmingCharacters(in: .whitespaces)
                            let cleaned = WorkspaceHarnessCatalogAssembler.stripSurroundingQuotes(from: item)
                            if !cleaned.isEmpty {
                                listItems.append(cleaned)
                            }
                            index += 1
                        } else {
                            break
                        }
                    }
                    result.allowedTools = listItems
                } else {
                    let bracketStripped = rawValue.trimmingCharacters(
                        in: CharacterSet(charactersIn: HarnessParserTokens.yamlBracketChars)
                    )
                    let separator: Character = bracketStripped.contains(HarnessParserTokens.commaChar)
                        ? HarnessParserTokens.commaChar
                        : HarnessParserTokens.spaceChar
                    result.allowedTools = bracketStripped
                        .split(separator: separator)
                        .map {
                            WorkspaceHarnessCatalogAssembler.stripSurroundingQuotes(
                                from: String($0).trimmingCharacters(in: .whitespaces)
                            )
                        }
                        .filter { !$0.isEmpty }
                    index += 1
                }

            case HarnessParserTokens.yamlKeyUserInvocable, HarnessParserTokens.yamlKeyUserInvocableSnake:
                if let parsedBool = parseYAMLBoolean(from: rawValue) {
                    result.isUserInvocable = parsedBool
                }
                index += 1

            case HarnessParserTokens.yamlKeyDisableModelInvocation, HarnessParserTokens.yamlKeyDisableModelInvocationSnake:
                if let parsedBool = parseYAMLBoolean(from: rawValue) {
                    result.isModelInvocationDisabled = parsedBool
                }
                index += 1

            case HarnessParserTokens.yamlKeyArgumentHint, HarnessParserTokens.yamlKeyArgumentHintSnake:
                let cleaned = WorkspaceHarnessCatalogAssembler.stripSurroundingQuotes(from: rawValue)
                if !cleaned.isEmpty {
                    result.argumentHint = cleaned
                }
                index += 1

            default:
                index += 1
            }
        }
    }

    private static func parseYAMLBoolean(from text: String) -> Bool? {
        let cleaned = WorkspaceHarnessCatalogAssembler.stripSurroundingQuotes(from: text)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        if cleaned == HarnessParserTokens.yamlTrueLiteral || cleaned == HarnessParserTokens.yamlYesLiteral {
            return true
        }
        if cleaned == HarnessParserTokens.yamlFalseLiteral || cleaned == HarnessParserTokens.yamlNoLiteral {
            return false
        }
        return nil
    }
}
