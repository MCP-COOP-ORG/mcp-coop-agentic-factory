//
//  HarnessSkillParser.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Harness/Parsers
//  Парсер пакетов навыков SKILL.md по спецификации agentskills.io: YAML frontmatter, scripts/ и references/ (SDD AC-3 / SRP / Zero Magic)
//

import Foundation

nonisolated extension WorkspaceHarnessScanner {
    // MARK: - Парсинг Skills (skills/<name>/SKILL.md по agentskills.io — AC-3)

    func scanSkillsDirectory(
        at skillsDirURL: URL,
        scope: HarnessScope,
        pluginName: String?,
        displayBaseURL: URL,
        displayPrefix: String,
        fileManager: FileManager,
        seenCanonicalPaths: inout Set<String>
    ) -> [HarnessEntityDescriptor] {
        let skillFolders = listChildDirectories(in: skillsDirURL, fileManager: fileManager)
        return skillFolders.compactMap { skillFolderURL in
            parseSkillFolderIfValid(
                at: skillFolderURL,
                scope: scope,
                pluginName: pluginName,
                displayBaseURL: displayBaseURL,
                displayPrefix: displayPrefix,
                fileManager: fileManager,
                seenCanonicalPaths: &seenCanonicalPaths
            )
        }
    }

    func parseSkillFolderIfValid(
        at skillFolderURL: URL,
        scope: HarnessScope,
        pluginName: String?,
        displayBaseURL: URL,
        displayPrefix: String,
        fileManager: FileManager,
        seenCanonicalPaths: inout Set<String>
    ) -> HarnessEntityDescriptor? {
        let skillFileURL = skillFolderURL.appendingPathComponent(
            SandboxTokens.skillMarkdownFileName,
            isDirectory: false
        )
        guard isRegularReadableFile(at: skillFileURL, fileManager: fileManager) else {
            return nil
        }

        let canonicalPath = skillFileURL.resolvingSymlinksInPath().standardizedFileURL.path
        guard seenCanonicalPaths.insert(canonicalPath).inserted else {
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
        let title = parsedFrontmatter.name?.isEmpty == false ? parsedFrontmatter.name! : fallbackName
        let description = parsedFrontmatter.description ?? parsedFrontmatter.firstBodyParagraph

        let scriptsDirURL = skillFolderURL.appendingPathComponent(
            SandboxTokens.scriptsFolderName,
            isDirectory: true
        )
        let referencesDirURL = skillFolderURL.appendingPathComponent(
            SandboxTokens.referencesFolderName,
            isDirectory: true
        )
        let scriptNames = listChildFiles(in: scriptsDirURL, matchingExtension: nil, fileManager: fileManager)
            .map(\.lastPathComponent)
        let referenceNames = listChildFiles(in: referencesDirURL, matchingExtension: nil, fileManager: fileManager)
            .map(\.lastPathComponent)

        let sourceDisplayPath = formatSourceDisplayPath(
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

    struct SkillFrontmatterResult {
        var name: String?
        var description: String?
        var compatibility: String?
        var allowedTools: [String] = []
        var isUserInvocable: Bool = true
        var isModelInvocationDisabled: Bool = false
        var argumentHint: String?
        var firstBodyParagraph: String = ParserTokens.emptyString
    }

    func parseSkillFrontmatterAndBody(from content: String) -> SkillFrontmatterResult {
        var result = SkillFrontmatterResult()
        let lines = content.components(separatedBy: .newlines)
        var bodyStartIndex = 0

        if let firstLine = lines.first?.trimmingCharacters(in: .whitespaces),
           firstLine == ParserTokens.yamlFrontmatterDelimiter {
            var closingIndex: Int?
            for index in 1..<lines.count {
                let candidate = lines[index].trimmingCharacters(in: .whitespaces)
                if candidate == ParserTokens.yamlFrontmatterDelimiter {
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
            let bodyLines = lines[bodyStartIndex...]
            for rawLine in bodyLines {
                let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmed.isEmpty || trimmed.hasPrefix(ParserTokens.markdownHeadingChar) || trimmed == ParserTokens.yamlFrontmatterDelimiter {
                    continue
                }
                result.firstBodyParagraph = trimmed
                break
            }
        }

        return result
    }

    func parseYAMLFrontmatterLines(
        _ lines: [String],
        into result: inout SkillFrontmatterResult
    ) {
        var index = 0
        while index < lines.count {
            let line = lines[index]
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed.hasPrefix(ParserTokens.yamlCommentPrefix) {
                index += 1
                continue
            }

            guard let colonRange = trimmed.range(of: ParserTokens.yamlKeyValueSeparator) else {
                index += 1
                continue
            }

            let key = String(trimmed[..<colonRange.lowerBound]).trimmingCharacters(in: .whitespaces)
            let rawValue = String(trimmed[colonRange.upperBound...]).trimmingCharacters(in: .whitespaces)

            switch key {
            case ParserTokens.yamlKeyName:
                let cleaned = stripSurroundingQuotes(from: rawValue)
                if !cleaned.isEmpty {
                    result.name = cleaned
                }
                index += 1

            case ParserTokens.yamlKeyDescription:
                let isBlockScalar = ParserTokens.yamlBlockScalarIndicators.contains(rawValue) || rawValue.isEmpty
                if isBlockScalar {
                    var blockParts: [String] = []
                    index += 1
                    while index < lines.count {
                        let nextLine = lines[index]
                        let isIndented = nextLine.hasPrefix(ParserTokens.spaceIndentation) || nextLine.hasPrefix(ParserTokens.tabIndentation)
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
                    let cleaned = stripSurroundingQuotes(from: rawValue)
                    if !cleaned.isEmpty {
                        result.description = cleaned
                    }
                    index += 1
                }

            case ParserTokens.yamlKeyCompatibility:
                let cleaned = stripSurroundingQuotes(from: rawValue)
                if !cleaned.isEmpty {
                    result.compatibility = cleaned
                }
                index += 1

            case ParserTokens.yamlKeyAllowedTools, ParserTokens.yamlKeyAllowedToolsSnake:
                if rawValue.isEmpty {
                    var listItems: [String] = []
                    index += 1
                    while index < lines.count {
                        let nextTrimmed = lines[index].trimmingCharacters(in: .whitespaces)
                        if nextTrimmed.hasPrefix(ParserTokens.yamlListItemPrefix) {
                            let item = String(nextTrimmed.dropFirst(ParserTokens.yamlListItemPrefix.count))
                                .trimmingCharacters(in: .whitespaces)
                            let cleaned = stripSurroundingQuotes(from: item)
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
                    let bracketStripped = rawValue
                        .trimmingCharacters(in: CharacterSet(charactersIn: ParserTokens.yamlBracketChars))
                    let separator: Character = bracketStripped.contains(ParserTokens.commaChar)
                        ? ParserTokens.commaChar
                        : ParserTokens.spaceChar
                    result.allowedTools = bracketStripped
                        .split(separator: separator)
                        .map { stripSurroundingQuotes(from: String($0).trimmingCharacters(in: .whitespaces)) }
                        .filter { !$0.isEmpty }
                    index += 1
                }

            case ParserTokens.yamlKeyUserInvocable, ParserTokens.yamlKeyUserInvocableSnake:
                if let parsedBool = parseYAMLBoolean(from: rawValue) {
                    result.isUserInvocable = parsedBool
                }
                index += 1

            case ParserTokens.yamlKeyDisableModelInvocation, ParserTokens.yamlKeyDisableModelInvocationSnake:
                if let parsedBool = parseYAMLBoolean(from: rawValue) {
                    result.isModelInvocationDisabled = parsedBool
                }
                index += 1

            case ParserTokens.yamlKeyArgumentHint, ParserTokens.yamlKeyArgumentHintSnake:
                let cleaned = stripSurroundingQuotes(from: rawValue)
                if !cleaned.isEmpty {
                    result.argumentHint = cleaned
                }
                index += 1

            default:
                index += 1
            }
        }
    }

    func parseYAMLBoolean(from text: String) -> Bool? {
        let cleaned = stripSurroundingQuotes(from: text)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        if cleaned == ParserTokens.yamlTrueLiteral || cleaned == ParserTokens.yamlYesLiteral {
            return true
        }
        if cleaned == ParserTokens.yamlFalseLiteral || cleaned == ParserTokens.yamlNoLiteral {
            return false
        }
        return nil
    }

}
