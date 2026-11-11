//
//  ContextGraphDomainModels.swift
//  MCP Coop: Agentic Factory
//  Domain/Models/Runtime/ContextGraph
//  Чистые доменные модели и контракты In-Memory Context Graph, 4-контурной валидации и моста Obsidian (SDD AC-1..AC-8 / Clean Architecture / SRP / Sendable / Zero Magic)
//

import Foundation

// MARK: - Токены графа контекста и интеграции с Obsidian (Zero Magic Strings & Numbers)

nonisolated public enum ContextGraphTokens: Sendable {
    public static let contextDirectoryName = SandboxTokens.contextDirectoryName
    public static let candidateContextRelativePaths: [String] = [
        SandboxTokens.contextDirectoryName,
        ".mcp-coop/context",
        ".agents/context",
        "docs/context",
        "context"
    ]
    public static let indexFileName = SandboxTokens.contextIndexFileName
    public static let schemaFileName = "SCHEMA.md"
    public static let entitiesFolderName = "entities"
    public static let modulesFolderName = "modules"
    public static let contractsFolderName = "contracts"
    public static let decisionsFolderName = "decisions"
    public static let obsidianFolderName = ".obsidian"
    public static let obsidianGraphConfigFileName = "graph.json"
    public static let obsidianOpenURLPrefix = "obsidian://open?path="

    public static let indexNodeDefaultID = "graph:index"
    public static let indexFileStem = "index"
    public static let moduleFilePrefix = "mod-"
    public static let contractFilePrefix = "con-"
    public static let decisionFilePrefix = "dec-"
    public static let domainFilePrefix = "dom-"

    public static let badgeIndex = "INDEX"
    public static let badgeModule = "MOD"
    public static let badgeContract = "CON"
    public static let badgeDecision = "DEC"
    public static let badgeDomain = "DOM"

    public static let missingFileSuffix = " [MISSING]"
    public static let brokenRelationSuffix = " [BROKEN]"
    public static let untrackedFilePrefix = "[UNTRACKED] "
    public static let relationArrow = " → "
    public static let defaultQueryDepth: Int = 1
    public static let minQueryDepth: Int = 1
    public static let maxQueryDepth: Int = 2
}

// MARK: - Канонические перечисления онтологии .context/ (SCHEMA.md — AC-1, AC-4)

nonisolated public enum ContextEntityKind: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case index = "GraphIndex"
    case module = "Module"
    case contract = "Contract"
    case decision = "DecisionLog"
    case domainEntity = "DomainEntity"

    public var codeBadge: String {
        switch self {
        case .index: ContextGraphTokens.badgeIndex
        case .module: ContextGraphTokens.badgeModule
        case .contract: ContextGraphTokens.badgeContract
        case .decision: ContextGraphTokens.badgeDecision
        case .domainEntity: ContextGraphTokens.badgeDomain
        }
    }
}

nonisolated public enum ContextArchitectureLayer: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case appShell = "AppShell"
    case core = "Core"
    case domain = "Domain"
    case features = "Features"
    case tests = "Tests"
    case crossCutting = "CrossCutting"

    public var sortOrder: Int {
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

nonisolated public enum ContextRelationKind: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case dependsOn = "DEPENDS_ON"
    case exposes = "EXPOSES"
    case implements = "IMPLEMENTS"
    case governedBy = "GOVERNED_BY"
    case testedBy = "TESTED_BY"
    case supersedes = "SUPERSEDES"
}

// MARK: - Направленное ребро и запись валидации (AC-3, AC-5)

nonisolated public struct ContextRelationEdge: Codable, Sendable, Equatable, Hashable {
    public let kind: ContextRelationKind
    public let rawTarget: String
    public let resolvedNodeID: String?
    public let isBroken: Bool

    public init(kind: ContextRelationKind, rawTarget: String, resolvedNodeID: String?, isBroken: Bool) {
        self.kind = kind
        self.rawTarget = rawTarget
        self.resolvedNodeID = resolvedNodeID
        self.isBroken = isBroken
    }

    public var formattedTooltipLine: String {
        let base = "\(kind.rawValue)\(ContextGraphTokens.relationArrow)\(rawTarget)"
        return isBroken ? "\(base)\(ContextGraphTokens.brokenRelationSuffix)" : base
    }
}

nonisolated public enum ContextValidationIssueKind: String, Codable, Sendable, Equatable, Hashable {
    case missingSourceFile
    case brokenRelation
    case untrackedProjectFile
    case indexDrift
}

nonisolated public struct ContextValidationIssue: Codable, Sendable, Equatable, Hashable {
    public let kind: ContextValidationIssueKind
    public let severity: InfoTileStatus
    public let message: String

    public init(kind: ContextValidationIssueKind, severity: InfoTileStatus, message: String) {
        self.kind = kind
        self.severity = severity
        self.message = message
    }
}

// MARK: - Дескриптор узла и иммутабельный слепок графа в оперативной памяти (AC-1..AC-7)

nonisolated public struct ContextGraphNodeDescriptor: Codable, Sendable, Equatable, Hashable, Identifiable {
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
    public let missingSourceFiles: [String]
    public let relations: [ContextRelationEdge]
    public let astSymbols: [SwiftASTSymbolDescriptor]
    public let validationIssues: [ContextValidationIssue]
    public let canonicalFilePath: String
    public let relativeDisplayPath: String
    /// Оценка веса самого `.md`-файла узла в токенах при прямом чтении (`read_file` — `AC-1`).
    public let markdownTokens: Int
    /// Оценка веса среза графа при запросе через `query_context(node_id, depth: 1, include_ast: true)` (`AC-1`).
    public let querySliceTokens: Int

    public init(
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

    public func withTokenEstimates(markdownTokens: Int, querySliceTokens: Int) -> ContextGraphNodeDescriptor {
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

    public var worstValidationStatus: InfoTileStatus? {
        if validationIssues.contains(where: { $0.severity == .error }) { return .error }
        if validationIssues.contains(where: { $0.severity == .warning }) { return .warning }
        return nil
    }
}

nonisolated public struct ContextGraphSnapshot: Codable, Sendable, Equatable {
    public static let empty = ContextGraphSnapshot()

    public let rootIndexNode: ContextGraphNodeDescriptor?
    public let nodesByID: [String: ContextGraphNodeDescriptor]
    public let orderedNodes: [ContextGraphNodeDescriptor]
    public let untrackedSwiftRelativePaths: [String]
    public let unindexedNodeIDs: [String]
    public let techStack: [TechStackItemDescriptor]
    /// Вес компактной XML-шапки `<context_graph_index>` в системном промпте (`AC-1`).
    public let systemPromptIndexTokens: Int
    /// Вес корневого файла `index.md` при прямом чтении (`AC-1`).
    public let indexMarkdownTokens: Int
    /// Суммарный вес всех `.md`-файлов графа `.context/` (`AC-1`).
    public let totalMarkdownTokens: Int

    public init(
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

    public var isEmpty: Bool { rootIndexNode == nil && orderedNodes.isEmpty }
    public var totalASTSymbolCount: Int { orderedNodes.reduce(0) { $0 + $1.astSymbols.count } }

    public func resolveNode(matching query: String) -> ContextGraphNodeDescriptor? {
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

    /// Строит компактный XML-индекс `<context_graph_index>` в чистом слое `Domain` для переиспользования в `SystemHarness` и `Core/Runtime` (`100% DRY`, `DIP`).
    public func systemPromptIndexXMLBlock(tocInstruction: String) -> String {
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

nonisolated public protocol WorkspaceContextGraphScanning: Sendable {
    func scanContextGraph(workspaceAuthority: WorkspaceAuthority?) -> ContextGraphSnapshot
}

// MARK: - AC-11: Режим использования графа контекста когнитивным пайплайном агента (Enabled vs Disabled)

/// Режим использования графа контекста `.context/` когнитивным пайплайном агента (`SDD AC-11`):
/// - `.enabled`: `<context_graph_index>` инжектится в системный промпт, а инструмент `query_context` доступен агенту.
/// - `.disabled`: полная изоляция для A/B-тестирования без графа контекста (`<context_graph_index>` и `query_context` отключены для агента, UI-колонка `Workspace -> Context` продолжает работать).
nonisolated public enum AgentContextGraphMode: String, CaseIterable, Identifiable, Sendable, Equatable, Hashable, Codable {
    case enabled = "enabled"
    case disabled = "disabled"

    public var id: String { rawValue }

    public var isEnabled: Bool {
        self == .enabled
    }
}
