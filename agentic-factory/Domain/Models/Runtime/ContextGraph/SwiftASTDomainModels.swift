//
//  SwiftASTDomainModels.swift
//  MCP Coop: Agentic Factory
//  Domain/Models/Runtime/ContextGraph
//  Чистые доменные модели нативного синтаксического AST-слепка Swift-файлов для графа контекста (SDD AC-2, AC-5, AC-7 / Clean Architecture / SRP / Sendable / Zero Magic)
//

import Foundation

// MARK: - Канонические токены форматирования AST-символов (Zero Magic Strings)

/// Синтаксические константы для разбора и форматирования Swift AST объявлений (`AC-2`).
nonisolated public enum SwiftASTSyntaxTokens: Sendable {
    public static let lineAnchorPrefix = "#L"
    public static let signatureColonSeparator = ": "
    public static let inheritanceListSeparator = ", "
    public static let locationOpenParen = " ("
    public static let locationCloseParen = ")"
    public static let idComponentSeparator = ":"
    public static let swiftFileExtension = "swift"
    public static let importKeyword = "import"
    public static let dotSeparator = "."
}

// MARK: - Тип синтаксического объявления Swift (SwiftASTDeclarationKind — AC-2)

/// Канонический тип ключевого слова объявления в исходном коде Swift (`AC-2`).
nonisolated public enum SwiftASTDeclarationKind: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case structDecl = "struct"
    case classDecl = "class"
    case actorDecl = "actor"
    case enumDecl = "enum"
    case protocolDecl = "protocol"
    case extensionDecl = "extension"
    case functionDecl = "func"
}

// MARK: - Дескриптор извлечённого AST-символа (SwiftASTSymbolDescriptor — AC-2, AC-5, AC-7)

/// Дескриптор одного объявления верхнего уровня или члена типа, извлечённого лексическим сканером `SwiftASTSymbolScanner` (`AC-2`).
nonisolated public struct SwiftASTSymbolDescriptor: Codable, Sendable, Equatable, Hashable, Identifiable {
    public let kind: SwiftASTDeclarationKind
    public let name: String
    public let inheritanceTypes: [String]
    public let relativeFilePath: String
    public let lineNumber: Int

    public var id: String {
        "\(relativeFilePath)\(SwiftASTSyntaxTokens.lineAnchorPrefix)\(lineNumber)\(SwiftASTSyntaxTokens.idComponentSeparator)\(kind.rawValue)\(SwiftASTSyntaxTokens.idComponentSeparator)\(name)"
    }

    public init(
        kind: SwiftASTDeclarationKind,
        name: String,
        inheritanceTypes: [String] = [],
        relativeFilePath: String,
        lineNumber: Int
    ) {
        self.kind = kind
        self.name = name
        self.inheritanceTypes = inheritanceTypes
        self.relativeFilePath = relativeFilePath
        self.lineNumber = max(1, lineNumber)
    }

    /// Компактная сигнатура символа с номером строки для тултипов чипа `Symbols (N)` и XML-среза `query_context` (`"struct SystemHarnessPromptCompiler: Sendable (#L12)"`).
    public var formattedSignature: String {
        let baseDeclaration = "\(kind.rawValue) \(name)"
        let withInheritance: String
        if inheritanceTypes.isEmpty {
            withInheritance = baseDeclaration
        } else {
            let joinedInheritance = inheritanceTypes.joined(separator: SwiftASTSyntaxTokens.inheritanceListSeparator)
            withInheritance = "\(baseDeclaration)\(SwiftASTSyntaxTokens.signatureColonSeparator)\(joinedInheritance)"
        }
        return "\(withInheritance)\(SwiftASTSyntaxTokens.locationOpenParen)\(SwiftASTSyntaxTokens.lineAnchorPrefix)\(lineNumber)\(SwiftASTSyntaxTokens.locationCloseParen)"
    }
}

/// Результат лексического сканирования одного Swift-файла: AST-символы и импортированные модули за единый проход (`0` лишнего I/O).
nonisolated public struct SwiftFileASTScanResult: Codable, Sendable, Equatable, Hashable {
    public let symbols: [SwiftASTSymbolDescriptor]
    public let importedModules: [String]

    public init(symbols: [SwiftASTSymbolDescriptor], importedModules: [String]) {
        self.symbols = symbols
        self.importedModules = importedModules
    }
}
