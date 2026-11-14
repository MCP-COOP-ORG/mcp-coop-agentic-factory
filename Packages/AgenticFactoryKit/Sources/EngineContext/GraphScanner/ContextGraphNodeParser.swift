// ABOUTME: EngineContext/GraphScanner/ContextGraphNodeParser.swift
// ROLE: Построчный синтаксический анализатор Markdown-узлов графа контекста (.context/): YAML frontmatter, wikilinks и summary.
// BOUNDARIES: Запрещены обходы директорий проекта, валидация целостности и обращения к UI-слою.
// CONTEXT: .context/entities/modules/mod-core-runtime.md

package import Domain
package import Foundation

/// Промежуточная направленная связь из YAML frontmatter или Markdown wikilink до разрешения целевого узла.
package struct RawRelationItem: Sendable, Equatable {
    package let kind: ContextRelationKind
    package let target: String

    package init(kind: ContextRelationKind, target: String) {
        self.kind = kind
        self.target = target
    }
}

/// Сырой распарсенный узел графа контекста до 4-контурной валидации связей и исходных файлов.
package struct ParsedRawContextNode: Sendable, Equatable {
    package let id: String
    package let fileStem: String
    package let kind: ContextEntityKind
    package let layer: ContextArchitectureLayer
    package let title: String
    package let summaryText: String
    package let markdownBody: String
    package let updatedAt: String
    package let tags: [String]
    package let sourceFiles: [String]
    package let rawRelations: [RawRelationItem]
    package let canonicalFilePath: String
    package let relativeDisplayPath: String

    package init(
        id: String,
        fileStem: String,
        kind: ContextEntityKind,
        layer: ContextArchitectureLayer,
        title: String,
        summaryText: String,
        markdownBody: String,
        updatedAt: String,
        tags: [String],
        sourceFiles: [String],
        rawRelations: [RawRelationItem],
        canonicalFilePath: String,
        relativeDisplayPath: String
    ) {
        self.id = id
        self.fileStem = fileStem
        self.kind = kind
        self.layer = layer
        self.title = title
        self.summaryText = summaryText
        self.markdownBody = markdownBody
        self.updatedAt = updatedAt
        self.tags = tags
        self.sourceFiles = sourceFiles
        self.rawRelations = rawRelations
        self.canonicalFilePath = canonicalFilePath
        self.relativeDisplayPath = relativeDisplayPath
    }
}

/// Синтаксический парсер узлов онтологии `.context/` по строгой схеме YAML frontmatter (`SCHEMA.md`).
package struct ContextGraphNodeParser: Sendable {
    private enum Tokens {
        static let frontmatterDelimiter = "---"
        static let newline = "\n"
        static let idPrefix = "id:"
        static let entityTypePrefix = "entityType:"
        static let layerPrefix = "layer:"
        static let titlePrefix = "title:"
        static let updatedAtPrefix = "updated_at:"
        static let tagsPrefix = "tags:"
        static let sourceFilesPrefix = "source_files:"
        static let relationsPrefix = "relations:"
        static let listItemPrefix = "-"
        static let relationTypePrefix = "- type:"
        static let relationTargetPrefix = "target:"
        static let headingPrefix = "#"
        static let blockquotePrefix = ">"
        static let wikilinkPattern = "\\[\\[([a-zA-Z0-9_\\-\\.]+)\\]\\]"
        static let quoteTrimSet = CharacterSet(charactersIn: " \"'")
        static let tagSeparators = CharacterSet(charactersIn: ",[]\"'")
    }

    private enum ParseListMode {
        case none
        case sourceFiles
        case relations
    }

    package init() {}

    package func parseNodeFile(at fileURL: URL, relativeDisplayPath: String) -> ParsedRawContextNode? {
        guard let content = try? String(contentsOf: fileURL, encoding: .utf8) else {
            return nil
        }
        return parseNodeContent(
            content,
            fileStem: fileURL.deletingPathExtension().lastPathComponent,
            canonicalFilePath: fileURL.path,
            relativeDisplayPath: relativeDisplayPath
        )
    }

    package func parseNodeContent(
        _ content: String,
        fileStem: String,
        canonicalFilePath: String,
        relativeDisplayPath: String
    ) -> ParsedRawContextNode? {
        let (frontmatter, markdownBody) = splitFrontmatter(from: content)
        guard !frontmatter.isEmpty else { return nil }

        var rawID: String?
        var rawKind: ContextEntityKind?
        var rawLayer: ContextArchitectureLayer?
        var rawTitle: String?
        var updatedAt = ""
        var tags: [String] = []
        var sourceFiles: [String] = []
        var relations: [RawRelationItem] = []

        parseFrontmatter(
            frontmatter,
            id: &rawID,
            kind: &rawKind,
            layer: &rawLayer,
            title: &rawTitle,
            updatedAt: &updatedAt,
            tags: &tags,
            sourceFiles: &sourceFiles,
            relations: &relations
        )

        guard let id = rawID, !id.isEmpty,
              let kind = rawKind,
              let layer = rawLayer,
              let title = rawTitle, !title.isEmpty else {
            return nil
        }

        extractWikilinks(from: markdownBody, into: &relations)

        return ParsedRawContextNode(
            id: id,
            fileStem: fileStem,
            kind: kind,
            layer: layer,
            title: title,
            summaryText: extractSummary(from: markdownBody),
            markdownBody: markdownBody,
            updatedAt: updatedAt,
            tags: tags,
            sourceFiles: sourceFiles,
            rawRelations: relations,
            canonicalFilePath: canonicalFilePath,
            relativeDisplayPath: relativeDisplayPath
        )
    }

    private func splitFrontmatter(from content: String) -> (String, String) {
        guard content.hasPrefix(Tokens.frontmatterDelimiter) else {
            return ("", content)
        }
        var fmLines: [String] = []
        var bodyLines: [String] = []
        var isFm = false
        var closedFm = false

        for (idx, line) in content.components(separatedBy: .newlines).enumerated() {
            if idx == 0, line.trimmingCharacters(in: .whitespaces) == Tokens.frontmatterDelimiter {
                isFm = true
                continue
            }
            if isFm {
                if line.trimmingCharacters(in: .whitespaces) == Tokens.frontmatterDelimiter {
                    isFm = false
                    closedFm = true
                } else {
                    fmLines.append(line)
                }
            } else {
                bodyLines.append(line)
            }
        }
        guard closedFm else { return ("", content) }
        return (fmLines.joined(separator: Tokens.newline), bodyLines.joined(separator: Tokens.newline))
    }

    private func parseFrontmatter(
        _ text: String,
        id: inout String?,
        kind: inout ContextEntityKind?,
        layer: inout ContextArchitectureLayer?,
        title: inout String?,
        updatedAt: inout String,
        tags: inout [String],
        sourceFiles: inout [String],
        relations: inout [RawRelationItem]
    ) {
        var mode: ParseListMode = .none
        var currentRelKind: ContextRelationKind?

        for line in text.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix(Tokens.idPrefix) {
                id = unquote(trimmed.dropFirst(Tokens.idPrefix.count))
                mode = .none
            } else if trimmed.hasPrefix(Tokens.entityTypePrefix) {
                kind = ContextEntityKind(rawValue: unquote(trimmed.dropFirst(Tokens.entityTypePrefix.count)))
                mode = .none
            } else if trimmed.hasPrefix(Tokens.layerPrefix) {
                layer = ContextArchitectureLayer(rawValue: unquote(trimmed.dropFirst(Tokens.layerPrefix.count)))
                mode = .none
            } else if trimmed.hasPrefix(Tokens.titlePrefix) {
                title = unquote(trimmed.dropFirst(Tokens.titlePrefix.count))
                mode = .none
            } else if trimmed.hasPrefix(Tokens.updatedAtPrefix) {
                updatedAt = unquote(trimmed.dropFirst(Tokens.updatedAtPrefix.count))
                mode = .none
            } else if trimmed.hasPrefix(Tokens.tagsPrefix) {
                tags = unquote(trimmed.dropFirst(Tokens.tagsPrefix.count))
                    .components(separatedBy: Tokens.tagSeparators)
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                    .filter { !$0.isEmpty }
                mode = .none
            } else if trimmed.hasPrefix(Tokens.sourceFilesPrefix) {
                mode = .sourceFiles
            } else if trimmed.hasPrefix(Tokens.relationsPrefix) {
                mode = .relations
            } else if mode == .sourceFiles, trimmed.hasPrefix(Tokens.listItemPrefix) {
                sourceFiles.append(unquote(trimmed.dropFirst(Tokens.listItemPrefix.count)))
            } else if mode == .relations, trimmed.hasPrefix(Tokens.relationTypePrefix) {
                currentRelKind = ContextRelationKind(rawValue: unquote(trimmed.dropFirst(Tokens.relationTypePrefix.count)))
            } else if mode == .relations, trimmed.hasPrefix(Tokens.relationTargetPrefix) {
                let target = unquote(trimmed.dropFirst(Tokens.relationTargetPrefix.count))
                if let relKind = currentRelKind {
                    relations.append(RawRelationItem(kind: relKind, target: target))
                    currentRelKind = nil
                }
            }
        }
    }

    private func unquote(_ raw: Substring) -> String {
        raw.trimmingCharacters(in: Tokens.quoteTrimSet)
    }

    private func extractWikilinks(from body: String, into relations: inout [RawRelationItem]) {
        guard let regex = try? NSRegularExpression(pattern: Tokens.wikilinkPattern) else { return }
        let matches = regex.matches(in: body, range: NSRange(body.startIndex..., in: body))
        let prefixes = [
            ContextGraphTokens.moduleFilePrefix,
            ContextGraphTokens.contractFilePrefix,
            ContextGraphTokens.decisionFilePrefix,
            ContextGraphTokens.domainFilePrefix
        ]
        for match in matches {
            guard let range = Range(match.range(at: 1), in: body) else { continue }
            let link = String(body[range])
            if prefixes.contains(where: { link.hasPrefix($0) }),
               !relations.contains(where: { $0.target == link }) {
                relations.append(RawRelationItem(kind: .dependsOn, target: link))
            }
        }
    }

    private func extractSummary(from body: String) -> String {
        for line in body.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, !trimmed.hasPrefix(Tokens.headingPrefix) else { continue }
            return trimmed.hasPrefix(Tokens.blockquotePrefix)
                ? trimmed.dropFirst().trimmingCharacters(in: .whitespaces)
                : trimmed
        }
        return ""
    }
}
