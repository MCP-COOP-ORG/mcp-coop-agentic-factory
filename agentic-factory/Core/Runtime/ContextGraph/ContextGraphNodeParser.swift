//
//  ContextGraphNodeParser.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/ContextGraph
//  Парсер Markdown-узлов графа онтологии .context/: YAML frontmatter, wikilinks и summary (AC-1, AC-8 / SRP / Sendable / Zero Magic)
//

import Foundation

/// Промежуточный элемент связи из YAML или wikilink (`AC-1`, `AC-8`).
nonisolated public struct RawRelationItem: Sendable, Equatable {
    public let kind: ContextRelationKind
    public let target: String
    public init(kind: ContextRelationKind, target: String) {
        self.kind = kind
        self.target = target
    }
}

/// Сырой дескриптор распарсенного узла графа до валидации связей (`AC-1`).
nonisolated public struct ParsedRawContextNode: Sendable {
    public let id: String
    public let fileStem: String
    public let kind: ContextEntityKind
    public let layer: ContextArchitectureLayer
    public let title: String
    public let summaryText: String
    public let markdownBody: String
    public let updatedAt: String
    public let tags: [String]
    public let sourceFiles: [String]
    public let rawRelations: [RawRelationItem]
    public let canonicalFilePath: String
    public let relativeDisplayPath: String
}

/// Построчный синтаксический анализатор узлов графа контекста (`AC-1`, `AC-8`).
nonisolated public struct ContextGraphNodeParser: Sendable {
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
        case none, sourceFiles, relations
    }

    public init() {}

    public func parseNodeFile(at fileURL: URL, relativeDisplayPath: String) -> ParsedRawContextNode? {
        guard let content = try? String(contentsOf: fileURL, encoding: .utf8) else { return nil }
        let fileStem = fileURL.deletingPathExtension().lastPathComponent
        let (frontmatter, markdownBody) = splitFrontmatter(from: content)
        guard !frontmatter.isEmpty else { return nil }

        var rawID: String?
        var rawKind: ContextEntityKind?
        var rawLayer: ContextArchitectureLayer?
        var rawTitle: String?
        var updatedAt = "", tags: [String] = [], sourceFiles: [String] = [], relations: [RawRelationItem] = []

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
            id: id, fileStem: fileStem, kind: kind, layer: layer, title: title,
            summaryText: extractSummary(from: markdownBody), markdownBody: markdownBody, updatedAt: updatedAt,
            tags: tags, sourceFiles: sourceFiles, rawRelations: relations,
            canonicalFilePath: fileURL.path, relativeDisplayPath: relativeDisplayPath
        )
    }

    private func splitFrontmatter(from content: String) -> (String, String) {
        guard content.hasPrefix(Tokens.frontmatterDelimiter) else { return ("", content) }
        var fmLines: [String] = [], bodyLines: [String] = [], isFm = false, closedFm = false
        for (idx, line) in content.components(separatedBy: .newlines).enumerated() {
            if idx == 0, line.trimmingCharacters(in: .whitespaces) == Tokens.frontmatterDelimiter { isFm = true; continue }
            if isFm {
                if line.trimmingCharacters(in: .whitespaces) == Tokens.frontmatterDelimiter {
                    isFm = false
                    closedFm = true
                } else {
                    fmLines.append(line)
                }
            } else { bodyLines.append(line) }
        }
        guard closedFm else { return ("", content) }
        return (fmLines.joined(separator: Tokens.newline), bodyLines.joined(separator: Tokens.newline))
    }

    private func parseFrontmatter(_ text: String, id: inout String?, kind: inout ContextEntityKind?, layer: inout ContextArchitectureLayer?, title: inout String?, updatedAt: inout String, tags: inout [String], sourceFiles: inout [String], relations: inout [RawRelationItem]) {
        var mode: ParseListMode = .none
        var currentRelKind: ContextRelationKind?
        for line in text.components(separatedBy: .newlines) {
            let t = line.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix(Tokens.idPrefix) { id = unquote(t.dropFirst(Tokens.idPrefix.count)); mode = .none }
            else if t.hasPrefix(Tokens.entityTypePrefix) { kind = ContextEntityKind(rawValue: unquote(t.dropFirst(Tokens.entityTypePrefix.count))); mode = .none }
            else if t.hasPrefix(Tokens.layerPrefix) { layer = ContextArchitectureLayer(rawValue: unquote(t.dropFirst(Tokens.layerPrefix.count))); mode = .none }
            else if t.hasPrefix(Tokens.titlePrefix) { title = unquote(t.dropFirst(Tokens.titlePrefix.count)); mode = .none }
            else if t.hasPrefix(Tokens.updatedAtPrefix) { updatedAt = unquote(t.dropFirst(Tokens.updatedAtPrefix.count)); mode = .none }
            else if t.hasPrefix(Tokens.tagsPrefix) { tags = unquote(t.dropFirst(Tokens.tagsPrefix.count)).components(separatedBy: Tokens.tagSeparators).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }; mode = .none }
            else if t.hasPrefix(Tokens.sourceFilesPrefix) { mode = .sourceFiles }
            else if t.hasPrefix(Tokens.relationsPrefix) { mode = .relations }
            else if mode == .sourceFiles, t.hasPrefix(Tokens.listItemPrefix) { sourceFiles.append(unquote(t.dropFirst(Tokens.listItemPrefix.count))) }
            else if mode == .relations, t.hasPrefix(Tokens.relationTypePrefix) { currentRelKind = ContextRelationKind(rawValue: unquote(t.dropFirst(Tokens.relationTypePrefix.count))) }
            else if mode == .relations, t.hasPrefix(Tokens.relationTargetPrefix) {
                let tgt = unquote(t.dropFirst(Tokens.relationTargetPrefix.count))
                if let rk = currentRelKind { relations.append(RawRelationItem(kind: rk, target: tgt)); currentRelKind = nil }
            }
        }
    }

    private func unquote(_ raw: Substring) -> String {
        raw.trimmingCharacters(in: Tokens.quoteTrimSet)
    }

    private func extractWikilinks(from body: String, into relations: inout [RawRelationItem]) {
        guard let regex = try? NSRegularExpression(pattern: Tokens.wikilinkPattern) else { return }
        let matches = regex.matches(in: body, range: NSRange(body.startIndex..., in: body))
        let prefixes = [ContextGraphTokens.moduleFilePrefix, ContextGraphTokens.contractFilePrefix, ContextGraphTokens.decisionFilePrefix, ContextGraphTokens.domainFilePrefix]
        for match in matches {
            guard let range = Range(match.range(at: 1), in: body) else { continue }
            let link = String(body[range])
            if prefixes.contains(where: { link.hasPrefix($0) }), !relations.contains(where: { $0.target == link }) {
                relations.append(RawRelationItem(kind: .dependsOn, target: link))
            }
        }
    }

    private func extractSummary(from body: String) -> String {
        for line in body.components(separatedBy: .newlines) {
            let t = line.trimmingCharacters(in: .whitespaces)
            guard !t.isEmpty, !t.hasPrefix(Tokens.headingPrefix) else { continue }
            return t.hasPrefix(Tokens.blockquotePrefix) ? t.dropFirst().trimmingCharacters(in: .whitespaces) : t
        }
        return ""
    }
}
