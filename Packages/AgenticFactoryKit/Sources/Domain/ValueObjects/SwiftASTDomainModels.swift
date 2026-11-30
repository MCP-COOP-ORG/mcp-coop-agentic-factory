// ABOUTME: Domain/ValueObjects/SwiftASTDomainModels.swift
// ROLE: Доменные модели синтаксического AST-слепка Swift-файлов для графа контекста.
// BOUNDARIES: Запрещены лексические сканеры (SwiftASTSymbolScanner) и файловые I/O операции.
// CONTEXT: Доменные структуры синтаксических узлов и деклараций Swift-файлов для построения индекса проекта.

import Foundation

/// Синтаксические константы для разбора и форматирования Swift AST объявлений.
package enum SwiftASTSyntaxTokens: Sendable {
    package static let lineAnchorPrefix = "#L"
    package static let signatureColonSeparator = ": "
    package static let inheritanceListSeparator = ", "
    package static let locationOpenParen = " ("
    package static let locationCloseParen = ")"
    package static let idComponentSeparator = ":"
    package static let importKeyword = "import"
    package static let dotSeparator = "."
}

/// Канонический тип ключевого слова объявления в исходном коде Swift.
package enum SwiftASTDeclarationKind: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case structDecl = "struct"
    case classDecl = "class"
    case actorDecl = "actor"
    case enumDecl = "enum"
    case protocolDecl = "protocol"
    case extensionDecl = "extension"
    case functionDecl = "func"
}

/// Дескриптор объявления верхнего уровня или члена типа, извлечённого из AST Swift-файла.
package struct SwiftASTSymbolDescriptor: Codable, Sendable, Equatable, Hashable, Identifiable {
    package let kind: SwiftASTDeclarationKind
    package let name: String
    package let inheritanceTypes: [String]
    package let relativeFilePath: String
    package let lineNumber: Int

    package var id: String {
        "\(relativeFilePath)\(SwiftASTSyntaxTokens.lineAnchorPrefix)\(lineNumber)\(SwiftASTSyntaxTokens.idComponentSeparator)\(kind.rawValue)\(SwiftASTSyntaxTokens.idComponentSeparator)\(name)"
    }

    package init(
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

    /// Компактная сигнатура символа с номером строки для тултипов и XML-срезов.
    package var formattedSignature: String {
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

/// Результат лексического сканирования одного Swift-файла: символы и импорты.
package struct SwiftFileASTScanResult: Codable, Sendable, Equatable, Hashable {
    package let symbols: [SwiftASTSymbolDescriptor]
    package let importedModules: [String]

    package init(symbols: [SwiftASTSymbolDescriptor], importedModules: [String]) {
        self.symbols = symbols
        self.importedModules = importedModules
    }
}
