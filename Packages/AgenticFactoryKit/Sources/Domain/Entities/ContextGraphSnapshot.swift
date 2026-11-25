// ABOUTME: Domain/Entities/ContextGraphSnapshot.swift
// ROLE: Дескриптор узла и иммутабельный in-memory слепок графа контекста (.context/ v3.0) с генерацией Stage-0 карты промпта.
// BOUNDARIES: Запрещены дисковый I/O, парсинг YAML и зависимости от инфраструктурных/UI модулей.
// CONTEXT: Доменная модель слепка графа .context/ и канонические XML-атрибуты сериализации срезов.

import Foundation

/// Общие XML-маркеры сериализации индекса и срезов `.context/` между `Domain`, `EngineContext` и `EngineRuntime`.
package enum ContextGraphXMLTokens: Sendable {
    package static let rootAttr = " root=\""
    package static let closeQuote = "\">"
    package static let nodePrefix = "  <node id=\""
    package static let kindAttr = "\" kind=\""
    package static let layerAttr = "\" layer=\""
    package static let executionAttr = "\" execution=\""
    package static let titleAttr = "\" title=\""
    package static let summaryAttr = "\" summary=\""
    package static let statusAttr = "\" status=\""
    package static let fileItemPrefix = "    <file path=\""
    package static let itemSelfClose = "\" />"
}

/// Дескриптор узла графа контекста в оперативной памяти.
package struct ContextGraphNodeDescriptor: Codable, Sendable, Equatable, Hashable, Identifiable {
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
    package let missingSourceFiles: [String]
    package let testFiles: [String]
    package let missingTestFiles: [String]
    package let boundary: ContextModuleBoundaryPassport?
    package let workspaceManifest: ContextWorkspaceManifest?
    package let treeDepth: Int
    package let parentNodeID: String?
    package let relations: [ContextRelationEdge]
    package let astSymbols: [SwiftASTSymbolDescriptor]
    package let validationIssues: [ContextValidationIssue]
    package let canonicalFilePath: String
    package let relativeDisplayPath: String
    package let markdownTokens: Int
    package let querySliceTokens: Int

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
        missingSourceFiles: [String],
        testFiles: [String] = [],
        missingTestFiles: [String] = [],
        boundary: ContextModuleBoundaryPassport? = nil,
        workspaceManifest: ContextWorkspaceManifest? = nil,
        treeDepth: Int = 0,
        parentNodeID: String? = nil,
        relations: [ContextRelationEdge],
        astSymbols: [SwiftASTSymbolDescriptor],
        validationIssues: [ContextValidationIssue],
        canonicalFilePath: String,
        relativeDisplayPath: String,
        markdownTokens: Int = 0,
        querySliceTokens: Int = 0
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
        self.missingSourceFiles = missingSourceFiles
        self.testFiles = testFiles
        self.missingTestFiles = missingTestFiles
        self.boundary = boundary
        self.workspaceManifest = workspaceManifest
        self.treeDepth = max(0, treeDepth)
        self.parentNodeID = parentNodeID
        self.relations = relations
        self.astSymbols = astSymbols
        self.validationIssues = validationIssues
        self.canonicalFilePath = canonicalFilePath
        self.relativeDisplayPath = relativeDisplayPath
        self.markdownTokens = max(0, markdownTokens)
        self.querySliceTokens = max(0, querySliceTokens)
    }

    package func withTokenEstimates(markdownTokens: Int, querySliceTokens: Int) -> ContextGraphNodeDescriptor {
        ContextGraphNodeDescriptor(
            id: id,
            fileStem: fileStem,
            kind: kind,
            layer: layer,
            title: title,
            summaryText: summaryText,
            markdownBody: markdownBody,
            updatedAt: updatedAt,
            tags: tags,
            sourceFiles: sourceFiles,
            missingSourceFiles: missingSourceFiles,
            testFiles: testFiles,
            missingTestFiles: missingTestFiles,
            boundary: boundary,
            workspaceManifest: workspaceManifest,
            treeDepth: treeDepth,
            parentNodeID: parentNodeID,
            relations: relations,
            astSymbols: astSymbols,
            validationIssues: validationIssues,
            canonicalFilePath: canonicalFilePath,
            relativeDisplayPath: relativeDisplayPath,
            markdownTokens: markdownTokens,
            querySliceTokens: querySliceTokens
        )
    }

    package var worstValidationStatus: InfoTileStatus? {
        if validationIssues.contains(where: { $0.severity == .error }) {
            return .error
        }
        if validationIssues.contains(where: { $0.severity == .warning }) {
            return .warning
        }
        return nil
    }
}

/// Иммутабельный слепок графа контекста в оперативной памяти.
package struct ContextGraphSnapshot: Codable, Sendable, Equatable {
    package static let empty = ContextGraphSnapshot()

    package let rootIndexNode: ContextGraphNodeDescriptor?
    package let nodesByID: [String: ContextGraphNodeDescriptor]
    package let orderedNodes: [ContextGraphNodeDescriptor]
    package let untrackedSwiftRelativePaths: [String]
    package let unindexedNodeIDs: [String]
    package let techStack: [TechStackItemDescriptor]
    package let systemPromptIndexTokens: Int
    package let indexMarkdownTokens: Int
    package let totalMarkdownTokens: Int

    package init(
        rootIndexNode: ContextGraphNodeDescriptor? = nil,
        nodesByID: [String: ContextGraphNodeDescriptor] = [:],
        orderedNodes: [ContextGraphNodeDescriptor] = [],
        untrackedSwiftRelativePaths: [String] = [],
        unindexedNodeIDs: [String] = [],
        techStack: [TechStackItemDescriptor] = [],
        systemPromptIndexTokens: Int = 0,
        indexMarkdownTokens: Int = 0,
        totalMarkdownTokens: Int = 0
    ) {
        self.rootIndexNode = rootIndexNode
        self.nodesByID = nodesByID
        self.orderedNodes = orderedNodes
        self.untrackedSwiftRelativePaths = untrackedSwiftRelativePaths
        self.unindexedNodeIDs = unindexedNodeIDs
        self.techStack = techStack
        self.systemPromptIndexTokens = max(0, systemPromptIndexTokens)
        self.indexMarkdownTokens = max(0, indexMarkdownTokens)
        self.totalMarkdownTokens = max(0, totalMarkdownTokens)
    }

    package var isEmpty: Bool {
        rootIndexNode == nil && orderedNodes.isEmpty
    }

    package var totalASTSymbolCount: Int {
        orderedNodes.reduce(0) { $0 + $1.astSymbols.count }
    }

    package func resolveNode(matching query: String) -> ContextGraphNodeDescriptor? {
        let cleaned = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return rootIndexNode }
        if let direct = nodesByID[cleaned] {
            return direct
        }
        if let root = rootIndexNode, root.id == cleaned || root.fileStem == cleaned {
            return root
        }
        return orderedNodes.first {
            $0.fileStem.caseInsensitiveCompare(cleaned) == .orderedSame ||
                $0.id.caseInsensitiveCompare(cleaned) == .orderedSame
        }
    }

    private enum IndexXMLTokens {
        static let statusError = "ERROR"
        static let statusWarn = "WARN"
        static let statusOK = "OK"
    }

    /// Строит компактную карту Хода 0 (`Stage 0`, только `treeDepth <= 2` для `GraphIndex`, `System` и верхних
    /// `Module`).
    package func systemPromptIndexXMLBlock(tocInstruction: String) -> String {
        guard !isEmpty else { return "" }
        var lines: [String] = [
            AgentToolTokens.contextGraphIndexOpenTag,
            tocInstruction
        ]
        if !techStack.isEmpty {
            let names = techStack
                .map { HarnessTokens.escapeXML($0.name) }
                .joined(separator: HarnessTokens.commaSeparator)
            lines
                .append(
                    "\(TechStackTokens.xmlTechStackSummaryPrefix)\(names)\(TechStackTokens.xmlTechStackSummarySuffix)"
                )
        }
        for node in orderedNodes
            where node.treeDepth <= ContextGraphTokens.maxTurnZeroTreeDepth && node.kind.isTurnZeroIndexEligible {
            let status: String = switch node.worstValidationStatus {
            case .error: IndexXMLTokens.statusError
            case .warning: IndexXMLTokens.statusWarn
            case .none: IndexXMLTokens.statusOK
            }
            let escapedID = HarnessTokens.escapeXML(node.id)
            let escapedTitle = HarnessTokens.escapeXML(node.title)
            let executionPart = (node.boundary?.execution).flatMap {
                $0.isEmpty ? nil : "\(ContextGraphXMLTokens.executionAttr)\(HarnessTokens.escapeXML($0))"
            } ?? ""
            let summaryPart = node.summaryText.isEmpty
                ? ""
                : "\(ContextGraphXMLTokens.summaryAttr)\(HarnessTokens.escapeXML(node.summaryText))"
            lines.append(
                "\(ContextGraphXMLTokens.nodePrefix)\(escapedID)\(ContextGraphXMLTokens.kindAttr)\(node.kind.rawValue)\(ContextGraphXMLTokens.layerAttr)\(node.layer.rawValue)\(executionPart)\(ContextGraphXMLTokens.titleAttr)\(escapedTitle)\(summaryPart)\(ContextGraphXMLTokens.statusAttr)\(status)\(ContextGraphXMLTokens.itemSelfClose)"
            )
        }
        lines.append(AgentToolTokens.contextGraphIndexCloseTag)
        return lines.joined(separator: AgentToolTokens.newlineString)
    }
}
