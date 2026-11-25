// ABOUTME: Domain/ValueObjects/TechStackDomainModels.swift
// ROLE: Чистые доменные модели сканера технологического стека проекта (@specfy/stack-analyser + linguist).
// BOUNDARIES: Запрещены файловые парсеры и детекторы сигнатур файловой системы.
// CONTEXT: Доменные дескрипторы и XML-токены технологического стека проекта.

import Foundation

/// Канонические константы и XML-маркеры детектора технологического стека.
package enum TechStackTokens: Sendable {
    package static let datasetSubdirectoryName = HarnessTokens.datasetSubdirectoryName
    package static let signaturesResourceName = "tech-stack-signatures"
    package static let jsonExtension = HarnessTokens.jsonExtension

    package static let filesEvidenceSuffix = " files"
    package static let singleFileEvidenceSuffix = " file"
    package static let importsEvidencePrefix = "import "
    package static let manifestEvidencePrefix = "manifest: "
    package static let packageResolvedName = "Package.resolved"
    package static let packageJSONName = "package.json"
    package static let pinsKey = "pins"
    package static let objectKey = "object"
    package static let identityKey = "identity"
    package static let locationKey = "location"
    package static let stateKey = "state"
    package static let versionKey = "version"
    package static let branchKey = "branch"
    package static let dependenciesKey = "dependencies"
    package static let devDependenciesKey = "devDependencies"
    package static let gitSuffix = ".git"
    package static let versionPrefix = "v"

    package static let xmlTechStackOpenTag = "  <tech_stack>"
    package static let xmlTechStackCloseTag = "  </tech_stack>"
    package static let xmlTechStackSummaryPrefix = "  <tech_stack items=\""
    package static let xmlTechStackSummarySuffix = "\" />"
    package static let xmlItemPrefix = "    <tech id=\""
    package static let xmlNameAttr = "\" name=\""
    package static let xmlEvidenceAttr = "\" evidence=\""

    /// Прямые манифесты проекта для детекции стека.
    package static let directManifestFileNames: Set<String> = [
        "Package.swift", "project.pbxproj",
        "package.json", "Cargo.toml", "pyproject.toml", "requirements.txt", "pubspec.yaml", "go.mod"
    ]

    /// Минимальная доля файлов языка в проекте (1 / 50 = 2%).
    package static let minLanguageShareReciprocal: Int = 50

    /// Низкоуровневые графические модули Apple SDK, не являющиеся отдельным UI-фреймворком.
    package static let lowLevelGraphicsRuleIDs: Set<String> = [
        "coregraphics", "coreimage", "coretext", "quartzcore", "apple-coregraphics", "apple-coreimage",
        "apple-coretext",
        "apple-quartzcore"
    ]
}

/// Канонические категории технологического стека.
package enum TechStackCategory: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case language
    case uiFramework = "ui_framework"
    case systemFramework = "system_framework"
    case dependency
    case testing
    case database
    case infraTool = "infra_tool"
    case agenticRuntime = "agentic_runtime"

    private enum SortOrder {
        static let language = 0
        static let uiFramework = 1
        static let systemFramework = 2
        static let dependency = 3
        static let database = 4
        static let testing = 5
        static let infraTool = 6
        static let agenticRuntime = 7
    }

    package var sortOrder: Int {
        switch self {
        case .language: SortOrder.language
        case .uiFramework: SortOrder.uiFramework
        case .systemFramework: SortOrder.systemFramework
        case .dependency: SortOrder.dependency
        case .database: SortOrder.database
        case .testing: SortOrder.testing
        case .infraTool: SortOrder.infraTool
        case .agenticRuntime: SortOrder.agenticRuntime
        }
    }

    /// Определяет, входит ли категория в высокоуровневый список технологий.
    package var isPrimaryStackCategory: Bool {
        switch self {
        case .language, .uiFramework, .dependency, .database, .testing:
            true
        case .systemFramework, .infraTool, .agenticRuntime:
            false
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
}

/// DTO встроенного каталога сигнатур технологического стека.
package struct TechStackCatalogDTO: Codable, Sendable, Equatable {
    package let version: String
    package let signatures: [TechStackSignatureRule]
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
