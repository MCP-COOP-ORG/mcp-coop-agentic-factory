// ABOUTME: Domain/ValueObjects/TechStackDomainModels.swift
// ROLE: Чистые доменные модели сканера технологического стека проекта (@specfy/stack-analyser + linguist).
// BOUNDARIES: Запрещены файловые парсеры и детекторы сигнатур файловой системы.
// CONTEXT: .context/entities/modules/mod-domain.md

import Foundation

/// Канонические константы и XML-маркеры детектора технологического стека.
package enum TechStackTokens: Sendable {
    package static let datasetSubdirectoryName = "Dataset"
    package static let signaturesResourceName = "tech-stack-signatures"
    package static let jsonExtension = "json"

    package static let stackChipLabel = "Stack"
    package static let tooltipStackHeader = "\n\nTech Stack: "
    package static let commaSeparator = ", "

    package static let filesEvidenceSuffix = " files"
    package static let singleFileEvidenceSuffix = " file"
    package static let importsEvidencePrefix = "import "
    package static let manifestEvidencePrefix = "manifest: "
    package static let packageResolvedName = "Package.resolved"
    package static let packageJSONName = "package.json"
    package static let pinsKey = "pins", objectKey = "object", identityKey = "identity"
    package static let locationKey = "location", stateKey = "state", versionKey = "version", branchKey = "branch"
    package static let dependenciesKey = "dependencies", devDependenciesKey = "devDependencies"
    package static let gitSuffix = ".git", versionPrefix = "v"

    package static let xmlTechStackOpenTag = "  <tech_stack>"
    package static let xmlTechStackCloseTag = "  </tech_stack>"
    package static let xmlTechStackSummaryPrefix = "  <tech_stack items=\""
    package static let xmlTechStackSummarySuffix = "\" />"
    package static let xmlItemPrefix = "    <tech id=\""
    package static let xmlNameAttr = "\" name=\"", xmlCategoryAttr = "\" category=\""
    package static let xmlEvidenceAttr = "\" evidence=\"", xmlItemSelfClose = "\" />"

    /// Прямые манифесты проекта для детекции стека.
    package static let directManifestFileNames: Set<String> = [
        "Package.swift", "project.pbxproj",
        "package.json", "Cargo.toml", "pyproject.toml", "requirements.txt", "pubspec.yaml", "go.mod"
    ]

    /// Минимальная доля файлов языка в проекте (1 / 50 = 2%).
    package static let minLanguageShareReciprocal: Int = 50

    /// Низкоуровневые графические модули Apple SDK, не являющиеся отдельным UI-фреймворком.
    package static let lowLevelGraphicsRuleIDs: Set<String> = [
        "coregraphics", "coreimage", "coretext", "quartzcore", "apple-coregraphics", "apple-coreimage", "apple-coretext", "apple-quartzcore"
    ]
}

/// Канонические категории технологического стека.
package enum TechStackCategory: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case language = "language"
    case uiFramework = "ui_framework"
    case systemFramework = "system_framework"
    case dependency = "dependency"
    case testing = "testing"
    case database = "database"
    case infraTool = "infra_tool"
    case agenticRuntime = "agentic_runtime"

    package var sortOrder: Int {
        switch self {
        case .language: return 0
        case .uiFramework: return 1
        case .systemFramework: return 2
        case .dependency: return 3
        case .database: return 4
        case .testing: return 5
        case .infraTool: return 6
        case .agenticRuntime: return 7
        }
    }

    /// Определяет, входит ли категория в высокоуровневый список технологий.
    package var isPrimaryStackCategory: Bool {
        switch self {
        case .language, .uiFramework, .dependency, .database, .testing:
            return true
        case .systemFramework, .infraTool, .agenticRuntime:
            return false
        }
    }
}

/// Декларативное правило сигнатуры технологического стека.
package struct TechStackSignatureRule: Codable, Sendable, Equatable, Hashable, Identifiable {
    package let id: String
    package let name: String
    package let category: TechStackCategory
    package let extensions: [String]
    package let filenames: [String]
    package let pathSuffixes: [String]
    package let imports: [String]
    package let packageKeywords: [String]

    package init(
        id: String,
        name: String,
        category: TechStackCategory,
        extensions: [String] = [],
        filenames: [String] = [],
        pathSuffixes: [String] = [],
        imports: [String] = [],
        packageKeywords: [String] = []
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

/// DTO встроенного каталога сигнатур технологического стека.
package struct TechStackCatalogDTO: Codable, Sendable, Equatable {
    package let version: String
    package let signatures: [TechStackSignatureRule]

    package init(version: String, signatures: [TechStackSignatureRule]) {
        self.version = version
        self.signatures = signatures
    }
}

/// Дескриптор обнаруженной технологии проекта.
package struct TechStackItemDescriptor: Codable, Sendable, Equatable, Hashable, Identifiable {
    package let id: String
    package let name: String
    package let category: TechStackCategory
    package let evidenceSummary: String

    package init(
        id: String,
        name: String,
        category: TechStackCategory,
        evidenceSummary: String
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.evidenceSummary = evidenceSummary
    }

    /// Название технологии для чипа Stack.
    package var formattedChipLine: String {
        name
    }
}
