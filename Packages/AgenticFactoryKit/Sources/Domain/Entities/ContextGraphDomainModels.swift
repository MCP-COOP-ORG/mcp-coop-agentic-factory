// ABOUTME: Domain/Entities/ContextGraphDomainModels.swift
// ROLE: Доменные сущности и онтология графа контекста (.context/), валидация и слепок графа в памяти.
// BOUNDARIES: Запрещены файловое сканирование WorkspaceContextGraphScanner, AST-парсеры и UI-модели.
// CONTEXT: .context/entities/modules/mod-domain.md

import Foundation

/// Токены графа контекста и интеграции с Obsidian.
package enum ContextGraphTokens: Sendable {
    package static let contextDirectoryName = ".context"
    package static let candidateContextRelativePaths: [String] = [
        contextDirectoryName,
        ".mcp-coop/context",
        ".agents/context",
        "docs/context",
        "context"
    ]
    package static let indexFileName = "index.md"
    package static let schemaFileName = "SCHEMA.md"
    package static let entitiesFolderName = "entities"
    package static let modulesFolderName = "modules"
    package static let contractsFolderName = "contracts"
    package static let decisionsFolderName = "decisions"
    package static let obsidianFolderName = ".obsidian"
    package static let obsidianGraphConfigFileName = "graph.json"
    package static let obsidianOpenURLPrefix = "obsidian://open?path="

    package static let indexNodeDefaultID = "graph:index"
    package static let indexFileStem = "index"
    package static let moduleFilePrefix = "mod-"
    package static let contractFilePrefix = "con-"
    package static let decisionFilePrefix = "dec-"
    package static let domainFilePrefix = "dom-"

    package static let badgeIndex = "INDEX"
    package static let badgeModule = "MOD"
    package static let badgeContract = "CON"
    package static let badgeDecision = "DEC"
    package static let badgeDomain = "DOM"

    package static let missingFileSuffix = " [MISSING]"
    package static let brokenRelationSuffix = " [BROKEN]"
    package static let untrackedFilePrefix = "[UNTRACKED] "
    package static let relationArrow = " → "
    package static let defaultQueryDepth: Int = 1
    package static let minQueryDepth: Int = 1
    package static let maxQueryDepth: Int = 2
}

/// Канонические перечисления онтологии .context/ по спецификации SCHEMA.md.
package enum ContextEntityKind: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case index = "GraphIndex"
    case module = "Module"
    case contract = "Contract"
    case decision = "DecisionLog"
    case domainEntity = "DomainEntity"

    package var codeBadge: String {
        switch self {
        case .index: ContextGraphTokens.badgeIndex
        case .module: ContextGraphTokens.badgeModule
        case .contract: ContextGraphTokens.badgeContract
        case .decision: ContextGraphTokens.badgeDecision
        case .domainEntity: ContextGraphTokens.badgeDomain
        }
    }
}

/// Архитектурный слой узла контекста.
package enum ContextArchitectureLayer: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case appShell = "AppShell"
    case core = "Core"
    case domain = "Domain"
    case features = "Features"
    case tests = "Tests"
    case crossCutting = "CrossCutting"

    package var sortOrder: Int {
        switch self {
        case .appShell: 0
        case .core: 1
        case .domain: 2
        case .features: 3
        case .tests: 4
        case .crossCutting: 5
        }
    }
}

/// Тип связи между узлами графа контекста.
package enum ContextRelationKind: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case dependsOn = "DEPENDS_ON"
    case exposes = "EXPOSES"
    case implements = "IMPLEMENTS"
    case governedBy = "GOVERNED_BY"
    case testedBy = "TESTED_BY"
    case supersedes = "SUPERSEDES"
}

/// Направленное ребро связи графа контекста.
package struct ContextRelationEdge: Codable, Sendable, Equatable, Hashable {
    package let kind: ContextRelationKind
    package let rawTarget: String
    package let resolvedNodeID: String?
    package let isBroken: Bool

    package init(kind: ContextRelationKind, rawTarget: String, resolvedNodeID: String?, isBroken: Bool) {
        self.kind = kind
        self.rawTarget = rawTarget
        self.resolvedNodeID = resolvedNodeID
        self.isBroken = isBroken
    }

    package var formattedTooltipLine: String {
        let base = "\(kind.rawValue)\(ContextGraphTokens.relationArrow)\(rawTarget)"
        return isBroken ? "\(base)\(ContextGraphTokens.brokenRelationSuffix)" : base
    }
}

/// Категория проблемы валидации графа контекста.
package enum ContextValidationIssueKind: String, Codable, Sendable, Equatable, Hashable {
    case missingSourceFile
    case brokenRelation
    case untrackedProjectFile
    case indexDrift
}

/// Запись проблемы валидации графа контекста.
package struct ContextValidationIssue: Codable, Sendable, Equatable, Hashable {
    package let kind: ContextValidationIssueKind
    package let severity: InfoTileStatus
    package let message: String

    package init(kind: ContextValidationIssueKind, severity: InfoTileStatus, message: String) {
        self.kind = kind
        self.severity = severity
        self.message = message
    }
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
        if validationIssues.contains(where: { $0.severity == .error }) { return .error }
        if validationIssues.contains(where: { $0.severity == .warning }) { return .warning }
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

    package var isEmpty: Bool { rootIndexNode == nil && orderedNodes.isEmpty }
    package var totalASTSymbolCount: Int { orderedNodes.reduce(0) { $0 + $1.astSymbols.count } }

    package func resolveNode(matching query: String) -> ContextGraphNodeDescriptor? {
        let cleaned = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return rootIndexNode }
        if let direct = nodesByID[cleaned] { return direct }
        if let root = rootIndexNode, root.id == cleaned || root.fileStem == cleaned { return root }
        return orderedNodes.first {
            $0.fileStem.caseInsensitiveCompare(cleaned) == .orderedSame ||
            $0.id.caseInsensitiveCompare(cleaned) == .orderedSame
        }
    }

    private enum IndexXMLTokens {
        static let statusError = "ERROR"
        static let statusWarn = "WARN"
        static let statusOK = "OK"
        static let nodePrefix = "  <node id=\""
        static let kindAttr = "\" kind=\""
        static let layerAttr = "\" layer=\""
        static let titleAttr = "\" title=\""
        static let filesAttr = "\" files=\""
        static let statusAttr = "\" status=\""
        static let selfClosingSuffix = "\" />"
    }

    /// Строит компактный XML-индекс для инъекции в системный промпт.
    package func systemPromptIndexXMLBlock(tocInstruction: String) -> String {
        guard !isEmpty else { return "" }
        var lines: [String] = [
            AgentToolTokens.contextGraphIndexOpenTag,
            tocInstruction
        ]
        if !techStack.isEmpty {
            let names = techStack
                .map { HarnessTokens.escapeXML($0.name) }
                .joined(separator: TechStackTokens.commaSeparator)
            lines.append("\(TechStackTokens.xmlTechStackSummaryPrefix)\(names)\(TechStackTokens.xmlTechStackSummarySuffix)")
        }
        for node in orderedNodes {
            let status: String = switch node.worstValidationStatus {
            case .error: IndexXMLTokens.statusError
            case .warning: IndexXMLTokens.statusWarn
            case .none: IndexXMLTokens.statusOK
            }
            let escapedID = HarnessTokens.escapeXML(node.id)
            let escapedTitle = HarnessTokens.escapeXML(node.title)
            lines.append(
                "\(IndexXMLTokens.nodePrefix)\(escapedID)\(IndexXMLTokens.kindAttr)\(node.kind.rawValue)\(IndexXMLTokens.layerAttr)\(node.layer.rawValue)\(IndexXMLTokens.titleAttr)\(escapedTitle)\(IndexXMLTokens.filesAttr)\(node.sourceFiles.count)\(IndexXMLTokens.statusAttr)\(status)\(IndexXMLTokens.selfClosingSuffix)"
            )
        }
        lines.append(AgentToolTokens.contextGraphIndexCloseTag)
        return lines.joined(separator: AgentToolTokens.newlineString)
    }
}

/// Режим использования графа контекста когнитивным пайплайном агента.
package enum AgentContextGraphMode: String, CaseIterable, Identifiable, Sendable, Equatable, Hashable, Codable {
    case enabled = "enabled"
    case disabled = "disabled"

    package var id: String { rawValue }

    package var isEnabled: Bool {
        self == .enabled
    }
}
