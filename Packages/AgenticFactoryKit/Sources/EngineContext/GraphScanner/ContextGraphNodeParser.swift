// ABOUTME: EngineContext/GraphScanner/ContextGraphNodeParser.swift
// ROLE: Компактный парсер YAML frontmatter v3.0 узлов графа контекста (.context/) без чтения prose-ссылок.
// BOUNDARIES: nonisolated; запрещены обходы директорий проекта, валидация целостности, извлечение body-wikilinks и UI-слой.
// CONTEXT: Преобразует Markdown-узлы в ParsedRawContextNode для WorkspaceContextGraphScanner и ContextGraphIntegrityValidator.

package import Domain
package import Foundation

/// Промежуточная направленная связь из YAML `relations` до разрешения целевого узла и валидации матрицы типов.
package struct RawRelationItem: Sendable, Equatable {
    package let rawType: String
    package let kind: ContextRelationKind?
    package let target: String
    package let hasWikilinkBrackets: Bool

    package init(rawType: String, kind: ContextRelationKind?, target: String, hasWikilinkBrackets: Bool) {
        self.rawType = rawType
        self.kind = kind
        self.target = target
        self.hasWikilinkBrackets = hasWikilinkBrackets
    }
}

/// Сырой распарсенный узел графа контекста до 7-контурной валидации связей и исходных файлов.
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
    package let testFiles: [String]
    package let boundary: ContextModuleBoundaryPassport?
    package let workspaceManifest: ContextWorkspaceManifest?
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
        testFiles: [String] = [],
        boundary: ContextModuleBoundaryPassport? = nil,
        workspaceManifest: ContextWorkspaceManifest? = nil,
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
        self.testFiles = testFiles
        self.boundary = boundary
        self.workspaceManifest = workspaceManifest
        self.rawRelations = rawRelations
        self.canonicalFilePath = canonicalFilePath
        self.relativeDisplayPath = relativeDisplayPath
    }
}

/// Синтаксический парсер узлов онтологии `.context/` по строгой схеме YAML frontmatter (`SCHEMA.md v3.0`).
package struct ContextGraphNodeParser: Sendable {
    private enum Keys {
        static let delimiter = "---"
        static let id = "id"
        static let entityType = "entityType"
        static let layer = "layer"
        static let title = "title"
        static let summary = "summary"
        static let status = "status"
        static let updatedAt = "updated_at"
        static let unit = "unit"
        static let execution = "execution"
        static let visibility = "visibility"
        static let tags = "tags"
        static let constraints = "constraints"
        static let allowedDeps = "allowed_deps"
        static let sourceFiles = "source_files"
        static let testFiles = "test_files"
        static let workspace = "workspace"
        static let relations = "relations"
        static let sourceRoots = "source_roots"
        static let testRoots = "test_roots"
        static let codeExtensions = "code_extensions"
        static let ignoredDirs = "ignored_dirs"
        static let forbiddenTags = "forbidden_tags"
        static let allowedStatuses: Set<String> = ["active", "deprecated", "superseded"]
        static let topLevelListKeys: Set<String> = [tags, constraints, allowedDeps, sourceFiles, testFiles]
        static let workspaceListKeys: Set<String> = [sourceRoots, testRoots, codeExtensions, ignoredDirs, forbiddenTags]
        static let quoteTrimSet = CharacterSet(charactersIn: " \"'")
    }

    package init() {}

    package func parseNodeFile(at fileURL: URL, relativeDisplayPath: String) -> ParsedRawContextNode? {
        guard let content = try? String(contentsOf: fileURL, encoding: .utf8) else { return nil }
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
        guard let (fmLines, markdownBody) = splitFrontmatter(from: content) else { return nil }
        let parsed = parseFrontmatterLines(fmLines)

        guard let id = parsed.scalars[Keys.id], !id.isEmpty,
              let rawType = parsed.scalars[Keys.entityType], let kind = ContextEntityKind(rawValue: rawType),
              let rawLayer = parsed.scalars[Keys.layer], let layer = ContextArchitectureLayer(rawValue: rawLayer),
              let title = parsed.scalars[Keys.title], !title.isEmpty else {
            return nil
        }
        if let status = parsed.scalars[Keys.status], !status.isEmpty, !Keys.allowedStatuses.contains(status) {
            return nil
        }

        let explicitSummary = parsed.scalars[Keys.summary] ?? ""
        let passport = ContextModuleBoundaryPassport(
            unit: parsed.scalars[Keys.unit] ?? "",
            execution: parsed.scalars[Keys.execution] ?? "",
            visibility: parsed.scalars[Keys.visibility] ?? "",
            constraints: parsed.lists[Keys.constraints] ?? [],
            allowedDeps: parsed.lists[Keys.allowedDeps] ?? []
        )
        let workspace: ContextWorkspaceManifest? = parsed.hasWorkspace
            ? ContextWorkspaceManifest(
                sourceRoots: parsed.wsLists[Keys.sourceRoots] ?? [],
                testRoots: parsed.wsLists[Keys.testRoots] ?? [],
                codeExtensions: parsed.wsLists[Keys.codeExtensions] ?? [],
                ignoredDirs: parsed.wsLists[Keys.ignoredDirs] ?? [],
                forbiddenTags: parsed.wsLists[Keys.forbiddenTags] ?? []
            )
            : nil

        return ParsedRawContextNode(
            id: id,
            fileStem: fileStem,
            kind: kind,
            layer: layer,
            title: title,
            summaryText: explicitSummary.isEmpty ? extractFallbackSummary(from: markdownBody) : explicitSummary,
            markdownBody: markdownBody,
            updatedAt: parsed.scalars[Keys.updatedAt] ?? "",
            tags: parsed.lists[Keys.tags] ?? [],
            sourceFiles: parsed.lists[Keys.sourceFiles] ?? [],
            testFiles: parsed.lists[Keys.testFiles] ?? [],
            boundary: (kind == .module && !passport.isEmpty) ? passport : nil,
            workspaceManifest: workspace,
            rawRelations: parsed.relations,
            canonicalFilePath: canonicalFilePath,
            relativeDisplayPath: relativeDisplayPath
        )
    }

    private struct ParsedFrontmatter {
        var scalars: [String: String] = [:]
        var lists: [String: [String]] = [:]
        var wsLists: [String: [String]] = [:]
        var relations: [RawRelationItem] = []
        var hasWorkspace = false
    }

    private func parseFrontmatterLines(_ fmLines: [String]) -> ParsedFrontmatter {
        var state = ParsedFrontmatter()
        var activeSection: String?
        var activeListKey: String?
        var pendingRelType: String?

        for line in fmLines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }
            let isTopLevel = line.first != " " && line.first != "\t"

            if isTopLevel {
                pendingRelType = nil
                activeListKey = nil
                applyTopLevelFrontmatterLine(
                    trimmed,
                    state: &state,
                    activeSection: &activeSection,
                    activeListKey: &activeListKey
                )
                continue
            }

            applyNestedFrontmatterLine(
                trimmed,
                state: &state,
                activeSection: activeSection,
                activeListKey: &activeListKey,
                pendingRelType: &pendingRelType
            )
        }
        return state
    }

    private func applyTopLevelFrontmatterLine(
        _ trimmed: String,
        state: inout ParsedFrontmatter,
        activeSection: inout String?,
        activeListKey: inout String?
    ) {
        guard let (key, rawVal) = splitKeyValue(trimmed) else {
            activeSection = nil
            return
        }
        if key == Keys.workspace {
            state.hasWorkspace = true
            activeSection = Keys.workspace
        } else if key == Keys.relations {
            activeSection = rawVal == "[]" ? nil : Keys.relations
        } else if Keys.topLevelListKeys.contains(key) {
            activeSection = nil
            if let inline = parseInlineList(rawVal) {
                state.lists[key] = inline
            } else {
                activeListKey = key
            }
        } else {
            activeSection = nil
            state.scalars[key] = unquote(rawVal[...])
        }
    }

    private func applyNestedFrontmatterLine(
        _ trimmed: String,
        state: inout ParsedFrontmatter,
        activeSection: String?,
        activeListKey: inout String?,
        pendingRelType: inout String?
    ) {
        if activeSection == Keys.relations {
            if trimmed.hasPrefix("- type:") {
                pendingRelType = unquote(trimmed.dropFirst("- type:".count))
            } else if trimmed.hasPrefix("target:"), let rawType = pendingRelType {
                let target = unquote(trimmed.dropFirst("target:".count))
                state.relations.append(
                    RawRelationItem(
                        rawType: rawType,
                        kind: ContextRelationKind(rawValue: rawType),
                        target: target,
                        hasWikilinkBrackets: isWikilinkBracketed(target)
                    )
                )
                pendingRelType = nil
            }
        } else if activeSection == Keys.workspace {
            if trimmed.hasPrefix("-"), let listKey = activeListKey {
                let item = unquote(trimmed.dropFirst())
                if !item.isEmpty {
                    state.wsLists[listKey, default: []].append(item)
                }
            } else if let (subKey, rawVal) = splitKeyValue(trimmed), Keys.workspaceListKeys.contains(subKey) {
                if let inline = parseInlineList(rawVal) {
                    state.wsLists[subKey] = inline
                    activeListKey = nil
                } else {
                    activeListKey = subKey
                }
            }
        } else if trimmed.hasPrefix("-"), let listKey = activeListKey {
            let item = unquote(trimmed.dropFirst())
            if !item.isEmpty {
                state.lists[listKey, default: []].append(item)
            }
        }
    }

    private func splitFrontmatter(from content: String) -> ([String], String)? {
        let allLines = content.components(separatedBy: .newlines)
        guard let first = allLines.first, first.trimmingCharacters(in: .whitespaces) == Keys.delimiter else {
            return nil
        }
        for idx in 1 ..< allLines.count where allLines[idx].trimmingCharacters(in: .whitespaces) == Keys.delimiter {
            let fm = Array(allLines[1 ..< idx])
            let body = allLines[(idx + 1)...].joined(separator: "\n")
            return (fm, body)
        }
        return nil
    }

    private func splitKeyValue(_ line: String) -> (String, String)? {
        guard let colon = line.firstIndex(of: ":") else { return nil }
        let key = line[..<colon].trimmingCharacters(in: .whitespaces)
        let val = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        return key.isEmpty ? nil : (key, val)
    }

    private func parseInlineList(_ rawVal: String) -> [String]? {
        if rawVal.isEmpty {
            return nil
        }
        if rawVal == "[]" {
            return []
        }
        guard rawVal.hasPrefix("["), rawVal.hasSuffix("]") else {
            let single = unquote(rawVal[...])
            return single.isEmpty ? [] : [single]
        }
        return rawVal.dropFirst().dropLast()
            .split(separator: ",")
            .map { unquote($0) }
            .filter { !$0.isEmpty }
    }

    private static let wikilinkMinLength = 4

    private func isWikilinkBracketed(_ target: String) -> Bool {
        guard target.hasPrefix("[["), target.hasSuffix("]]"), target.count > Self.wikilinkMinLength else {
            return false
        }
        let inner = target.dropFirst(2).dropLast(2)
        return !inner.contains("[") && !inner.contains("]")
    }

    private func unquote(_ raw: Substring) -> String {
        raw.trimmingCharacters(in: Keys.quoteTrimSet)
    }

    private func extractFallbackSummary(from body: String) -> String {
        for line in body.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, !trimmed.hasPrefix("#") else { continue }
            return trimmed.hasPrefix(">") ? trimmed.dropFirst().trimmingCharacters(in: .whitespaces) : trimmed
        }
        return ""
    }
}
