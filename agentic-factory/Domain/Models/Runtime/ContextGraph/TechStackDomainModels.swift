//
//  TechStackDomainModels.swift
//  MCP Coop: Agentic Factory
//  Domain/Models/Runtime/ContextGraph
//  Чистые доменные модели гибридного сканера технологического стека (@specfy/stack-analyser + linguist + Open-World Discovery) (Clean Architecture / OCP / SRP / Sendable / Zero Magic)
//

import Foundation

// MARK: - Канонические токены детектора технологического стека (Zero Magic Strings & Numbers)

nonisolated public enum TechStackTokens: Sendable {
    public static let datasetSubdirectoryName = "Dataset"
    public static let signaturesResourceName = "tech-stack-signatures"
    public static let jsonExtension = "json"

    public static let stackChipLabel = "Stack"
    public static let tooltipStackHeader = "\n\nTech Stack: "
    public static let commaSeparator = ", "
    public static let evidenceOpenParen = " ("
    public static let evidenceCloseParen = ")"
    public static let categoryPrefixSeparator = ": "

    public static let filesEvidenceSuffix = " files"
    public static let singleFileEvidenceSuffix = " file"
    public static let importsEvidencePrefix = "import "
    public static let manifestEvidencePrefix = "manifest: "
    public static let pathEvidencePrefix = "path: "
    public static let packageResolvedName = "Package.resolved"
    public static let packageJSONName = "package.json"
    public static let pinsKey = "pins", objectKey = "object", identityKey = "identity"
    public static let locationKey = "location", stateKey = "state", versionKey = "version", branchKey = "branch"
    public static let dependenciesKey = "dependencies", devDependenciesKey = "devDependencies"
    public static let gitSuffix = ".git", versionPrefix = "v"
    public static let packageIDPrefix = "pkg:", importIDPrefix = "import:"
    public static let bulletSeparator = " • ", underscoreMarker = "_"

    public static let xmlTechStackOpenTag = "  <tech_stack>"
    public static let xmlTechStackCloseTag = "  </tech_stack>"
    public static let xmlTechStackSummaryPrefix = "  <tech_stack items=\""
    public static let xmlTechStackSummarySuffix = "\" />"
    public static let xmlItemPrefix = "    <tech id=\""
    public static let xmlNameAttr = "\" name=\"", xmlCategoryAttr = "\" category=\""
    public static let xmlEvidenceAttr = "\" evidence=\"", xmlItemSelfClose = "\" />"

    public static let manifestFileNames: Set<String> = [
        "Package.swift", "Package.resolved", "project.pbxproj",
        "package.json", "Cargo.toml", "pyproject.toml", "requirements.txt", "pubspec.yaml", "go.mod"
    ]
}

// MARK: - Канонические категории технологического стека (TechStackCategory — OCP)

nonisolated public enum TechStackCategory: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case language = "language"
    case uiFramework = "ui_framework"
    case systemFramework = "system_framework"
    case dependency = "dependency"
    case testing = "testing"
    case database = "database"
    case infraTool = "infra_tool"
    case agenticRuntime = "agentic_runtime"

    public var sortOrder: Int {
        switch self {
        case .language: 0
        case .uiFramework: 1
        case .systemFramework: 2
        case .dependency: 3
        case .testing: 4
        case .database: 5
        case .infraTool: 6
        case .agenticRuntime: 7
        }
    }

    public var displayTitle: String {
        switch self {
        case .language: "Language"
        case .uiFramework: "UI"
        case .systemFramework: "System"
        case .dependency: "Package"
        case .testing: "Testing"
        case .database: "Database"
        case .infraTool: "Infra"
        case .agenticRuntime: "Agentic"
        }
    }
}

// MARK: - Декларативное правило сигнатуры (@specfy/stack-analyser + linguist DTO)

nonisolated public struct TechStackSignatureRule: Codable, Sendable, Equatable, Hashable, Identifiable {
    public let id: String
    public let name: String
    public let category: TechStackCategory
    public let extensions: [String]
    public let filenames: [String]
    public let pathSuffixes: [String]
    public let imports: [String]
    public let packageKeywords: [String]

    public init(
        id: String, name: String, category: TechStackCategory,
        extensions: [String] = [], filenames: [String] = [], pathSuffixes: [String] = [],
        imports: [String] = [], packageKeywords: [String] = []
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.extensions = extensions
        self.filenames = filenames
        self.pathSuffixes = pathSuffixes
        self.imports = imports
        self.packageKeywords = packageKeywords
    }
}

nonisolated public struct TechStackCatalogDTO: Codable, Sendable, Equatable {
    public let version: String
    public let signatures: [TechStackSignatureRule]
}

// MARK: - Дескриптор обнаруженной технологии проекта (TechStackItemDescriptor)

nonisolated public struct TechStackItemDescriptor: Codable, Sendable, Equatable, Hashable, Identifiable {
    public let id: String
    public let name: String
    public let category: TechStackCategory
    public let evidenceSummary: String

    public init(id: String, name: String, category: TechStackCategory, evidenceSummary: String) {
        self.id = id
        self.name = name
        self.category = category
        self.evidenceSummary = evidenceSummary
    }

    public var formattedChipLine: String {
        "\(category.displayTitle)\(TechStackTokens.categoryPrefixSeparator)\(name)\(TechStackTokens.evidenceOpenParen)\(evidenceSummary)\(TechStackTokens.evidenceCloseParen)"
    }
}
