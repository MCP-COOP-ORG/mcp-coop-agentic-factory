// ABOUTME: Domain/Entities/ContextGraphDomainModels.swift
// ROLE: Закрытая онтология графа контекста (.context/ SCHEMA.md v3.0), перечисления слоёв/связей, паспорта границ и модели валидации.
// BOUNDARIES: Запрещены файловое сканирование WorkspaceContextGraphScanner, AST-парсеры и UI-модели.
// CONTEXT: Базовые модели и токены графа контекста (.context/ v3.0) в слое Domain.

package import Foundation

/// Токены графа контекста (.context/ v3.0) и опциональной интеграции с Obsidian.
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
    package static let entitiesFolderName = "entities"
    package static let systemsFolderName = "systems"
    package static let modulesFolderName = "modules"
    package static let contractsFolderName = "contracts"
    package static let workflowsFolderName = "workflows"
    package static let decisionsFolderName = "decisions"
    package static let entitySubfolders: [String] = [
        systemsFolderName,
        modulesFolderName,
        contractsFolderName,
        workflowsFolderName,
        decisionsFolderName
    ]
    package static let obsidianFolderName = ".obsidian"
    package static let obsidianGraphConfigFileName = "graph.json"
    package static let obsidianOpenURLPrefix = "obsidian://open?path="

    package static let indexNodeDefaultID = "graph:index"
    package static let indexFileStem = "index"

    package static let badgeIndex = "INDEX"
    package static let badgeSystem = "SYS"
    package static let badgeModule = "MOD"
    package static let badgeContract = "CON"
    package static let badgeWorkflow = "FLOW"
    package static let badgeDecision = "DEC"

    package static let missingFileSuffix = " [MISSING]"
    package static let brokenRelationSuffix = " [BROKEN]"
    package static let untrackedFilePrefix = "[UNTRACKED] "
    package static let relationArrow = " → "

    package static let defaultQueryDepth: Int = 1
    package static let minQueryDepth: Int = 1
    package static let maxQueryDepth: Int = 2
    package static let maxContainsChildren: Int = 10
    package static let maxLeafSourceFiles: Int = 64
    package static let maxBodyNonEmptyLines: Int = 50
    package static let maxTurnZeroTreeDepth: Int = 2

    /// Формирует канонический Deep Link `obsidian://open?path=...` для абсолютного пути файла узла контекста.
    package static func obsidianOpenURL(forCanonicalFilePath path: String) -> URL? {
        guard !path.isEmpty,
              let encoded = path.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
            return nil
        }
        return URL(string: "\(obsidianOpenURLPrefix)\(encoded)")
    }
}

/// Закрытая онтология типов узлов графа контекста по спецификации `SCHEMA.md v3.0`.
package enum ContextEntityKind: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case index = "GraphIndex"
    case system = "System"
    case module = "Module"
    case contract = "Contract"
    case workflow = "Workflow"
    case decision = "DecisionLog"

    package var codeBadge: String {
        switch self {
        case .index: ContextGraphTokens.badgeIndex
        case .system: ContextGraphTokens.badgeSystem
        case .module: ContextGraphTokens.badgeModule
        case .contract: ContextGraphTokens.badgeContract
        case .workflow: ContextGraphTokens.badgeWorkflow
        case .decision: ContextGraphTokens.badgeDecision
        }
    }

    package var isTurnZeroIndexEligible: Bool {
        switch self {
        case .index, .system, .module: true
        case .contract, .workflow, .decision: false
        }
    }
}

/// Универсальный архитектурный слой узла контекста (`SCHEMA.md v3.0`).
package enum ContextArchitectureLayer: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case domain = "Domain"
    case infrastructure = "Infrastructure"
    case presentation = "Presentation"
    case features = "Features"
    case composition = "Composition"
    case crossCutting = "CrossCutting"

    private enum SortOrder {
        static let domain = 0
        static let infrastructure = 1
        static let presentation = 2
        static let features = 3
        static let composition = 4
        static let crossCutting = 5
    }

    package var sortOrder: Int {
        switch self {
        case .domain: SortOrder.domain
        case .infrastructure: SortOrder.infrastructure
        case .presentation: SortOrder.presentation
        case .features: SortOrder.features
        case .composition: SortOrder.composition
        case .crossCutting: SortOrder.crossCutting
        }
    }
}

/// Двухуровневая система направленных связей графа контекста (`Tier A` дерево `CONTAINS` и `Tier B` логические рёбра).
package enum ContextRelationKind: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case contains = "CONTAINS"
    case implements = "IMPLEMENTS"
    case uses = "USES"
    case routesTo = "ROUTES_TO"
    case supersedes = "SUPERSEDES"

    package var isTierASpanningTree: Bool {
        self == .contains
    }

    /// Проверяет допустимость направленного ребра `sourceKind -> targetKind` по матрице `SCHEMA.md v3.0`.
    package func allowsEdge(from sourceKind: ContextEntityKind, to targetKind: ContextEntityKind) -> Bool {
        switch (sourceKind, self) {
        case (.index, .contains):
            targetKind == .system || targetKind == .decision
        case (.system, .contains):
            targetKind == .module || targetKind == .workflow || targetKind == .decision
        case (.system, .uses):
            targetKind == .system
        case (.module, .contains):
            targetKind == .module || targetKind == .contract || targetKind == .workflow || targetKind == .decision
        case (.module, .implements):
            targetKind == .contract
        case (.module, .uses):
            targetKind == .module || targetKind == .contract
        case (.workflow, .routesTo), (.workflow, .uses):
            targetKind == .module || targetKind == .contract
        case (.decision, .supersedes):
            targetKind == .decision
        default:
            false
        }
    }
}

/// Направленное ребро связи графа контекста с признаком синтаксиса скобок `[[...]]`.
package struct ContextRelationEdge: Codable, Sendable, Equatable, Hashable {
    package let kind: ContextRelationKind
    package let rawTarget: String
    package let resolvedNodeID: String?
    package let isBroken: Bool
    package let hasWikilinkBrackets: Bool

    package init(
        kind: ContextRelationKind,
        rawTarget: String,
        resolvedNodeID: String?,
        isBroken: Bool,
        hasWikilinkBrackets: Bool = false
    ) {
        self.kind = kind
        self.rawTarget = rawTarget
        self.resolvedNodeID = resolvedNodeID
        self.isBroken = isBroken
        self.hasWikilinkBrackets = hasWikilinkBrackets
    }

    package var formattedTooltipLine: String {
        let base = "\(kind.rawValue)\(ContextGraphTokens.relationArrow)\(rawTarget)"
        return isBroken ? "\(base)\(ContextGraphTokens.brokenRelationSuffix)" : base
    }
}

/// Проектный манифест `workspace` из `index.md` (`0` токенов в системном промпте).
package struct ContextWorkspaceManifest: Codable, Sendable, Equatable, Hashable {
    package let sourceRoots: [String]
    package let testRoots: [String]
    package let codeExtensions: [String]
    package let ignoredDirs: [String]
    package let forbiddenTags: [String]

    package init(
        sourceRoots: [String] = [],
        testRoots: [String] = [],
        codeExtensions: [String] = [],
        ignoredDirs: [String] = [],
        forbiddenTags: [String] = []
    ) {
        self.sourceRoots = sourceRoots
        self.testRoots = testRoots
        self.codeExtensions = codeExtensions
        self.ignoredDirs = ignoredDirs
        self.forbiddenTags = forbiddenTags
    }
}

/// Универсальный паспорт границ сборочной единицы (`Module` в `SCHEMA.md v3.0`).
package struct ContextModuleBoundaryPassport: Codable, Sendable, Equatable, Hashable {
    package let unit: String
    package let execution: String
    package let visibility: String
    package let constraints: [String]
    package let allowedDeps: [String]

    package init(
        unit: String = "",
        execution: String = "",
        visibility: String = "",
        constraints: [String] = [],
        allowedDeps: [String] = []
    ) {
        self.unit = unit
        self.execution = execution
        self.visibility = visibility
        self.constraints = constraints
        self.allowedDeps = allowedDeps
    }

    package var isEmpty: Bool {
        unit.isEmpty && execution.isEmpty && visibility.isEmpty && constraints.isEmpty && allowedDeps.isEmpty
    }
}

/// Категория проблемы 7-контурной валидации целостности графа контекста (`SCHEMA.md v3.0`).
package enum ContextValidationIssueKind: String, Codable, Sendable, Equatable, Hashable {
    case missingFile
    case brokenRelation
    case spanningTreeViolation
    case forbiddenBodySyntaxOrBloat
    case fileOwnershipViolation
    case untrackedProjectFile
    case obsidianConfigDrift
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

/// Режим использования графа контекста когнитивным пайплайном агента.
package enum AgentContextGraphMode: String, CaseIterable, Identifiable, Sendable, Equatable, Hashable, Codable {
    case enabled
    case disabled

    package var id: String {
        rawValue
    }

    package var isEnabled: Bool {
        self == .enabled
    }
}
