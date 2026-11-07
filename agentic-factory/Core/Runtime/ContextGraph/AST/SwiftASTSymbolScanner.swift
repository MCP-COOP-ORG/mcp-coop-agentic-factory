//
//  SwiftASTSymbolScanner.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/ContextGraph/AST
//  Zero-dependency лексический сканер Swift AST: извлечение типов, функций и конформансов (AC-2 / SRP / Sendable / Zero Magic)
//

import Foundation

/// Лексический сканер объявлений Swift верхнего уровня и членов типов (`AC-2`).
nonisolated public struct SwiftASTSymbolScanner: Sendable {
    private enum Tokens {
        static let lineCommentPrefix = "//"
        static let blockCommentOpen = "/*"
        static let blockCommentClose = "*/"
        static let multilineQuote = "\"\"\""
        static let doubleQuoteChar: Character = "\""
        static let escapeChar: Character = "\\"
        static let openBraceChar: Character = "{"
        static let closeBraceChar: Character = "}"
        static let colonChar: Character = ":"
        static let attributePrefix = "@"
        static let whereKeyword = "where"
        static let commaSeparator = ","
        static let identifierTerminators = CharacterSet(charactersIn: "(<:{")
        static let inheritanceTerminators = CharacterSet(charactersIn: "{")
        static let maxScannedBraceDepth: Int = 1
        static let blockCommentDelimiterLength: Int = 2
        static let multilineQuoteDelimiterLength: Int = 3
        static let escapedCharStep: Int = 2
    }

    public init() {}

    /// Сканирует файл по указанному URL и возвращает дескрипторы символов.
    public func scanFile(at fileURL: URL, relativeFilePath: String) -> [SwiftASTSymbolDescriptor] {
        guard let source = try? String(contentsOf: fileURL, encoding: .utf8) else { return [] }
        return scanSymbols(in: source, relativeFilePath: relativeFilePath)
    }

    /// Лексически анализирует исходный код Swift, пропуская комментарии и строковые литералы.
    public func scanSymbols(in source: String, relativeFilePath: String) -> [SwiftASTSymbolDescriptor] {
        var results: [SwiftASTSymbolDescriptor] = []
        var inBlockComment = false
        var inMultilineString = false
        var braceDepth = 0
        let lines = source.components(separatedBy: .newlines)

        for (index, line) in lines.enumerated() {
            let lineNumber = index + 1
            let sanitized = stripCommentsAndStrings(
                from: line,
                inBlockComment: &inBlockComment,
                inMultilineString: &inMultilineString
            )
            if braceDepth <= Tokens.maxScannedBraceDepth,
               let symbol = extractDeclaration(from: sanitized, line: lineNumber, path: relativeFilePath) {
                results.append(symbol)
            }
            braceDepth = max(0, braceDepth + countBraceDelta(in: sanitized))
        }
        return results
    }

    // MARK: - Private Lexical Helpers

    private func stripCommentsAndStrings(
        from line: String,
        inBlockComment: inout Bool,
        inMultilineString: inout Bool
    ) -> String {
        var output = ""
        var idx = line.startIndex
        while idx < line.endIndex {
            if inBlockComment {
                if line[idx...].hasPrefix(Tokens.blockCommentClose) {
                    inBlockComment = false
                    idx = line.index(idx, offsetBy: Tokens.blockCommentDelimiterLength)
                } else {
                    idx = line.index(after: idx)
                }
            } else if inMultilineString {
                if line[idx...].hasPrefix(Tokens.multilineQuote) {
                    inMultilineString = false
                    idx = line.index(idx, offsetBy: Tokens.multilineQuoteDelimiterLength)
                } else {
                    idx = line.index(after: idx)
                }
            } else if line[idx...].hasPrefix(Tokens.lineCommentPrefix) {
                break
            } else if line[idx...].hasPrefix(Tokens.blockCommentOpen) {
                inBlockComment = true
                idx = line.index(idx, offsetBy: Tokens.blockCommentDelimiterLength)
            } else if line[idx...].hasPrefix(Tokens.multilineQuote) {
                inMultilineString = true
                idx = line.index(idx, offsetBy: Tokens.multilineQuoteDelimiterLength)
            } else if line[idx] == Tokens.doubleQuoteChar {
                idx = line.index(after: idx)
                while idx < line.endIndex && line[idx] != Tokens.doubleQuoteChar {
                    if line[idx] == Tokens.escapeChar, line.index(after: idx) < line.endIndex {
                        idx = line.index(idx, offsetBy: Tokens.escapedCharStep)
                    } else {
                        idx = line.index(after: idx)
                    }
                }
                if idx < line.endIndex { idx = line.index(after: idx) }
            } else {
                output.append(line[idx])
                idx = line.index(after: idx)
            }
        }
        return output
    }

    private func countBraceDelta(in text: String) -> Int {
        var delta = 0
        for char in text {
            if char == Tokens.openBraceChar { delta += 1 }
            else if char == Tokens.closeBraceChar { delta -= 1 }
        }
        return delta
    }

    private func extractDeclaration(from line: String, line lineNumber: Int, path: String) -> SwiftASTSymbolDescriptor? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        let tokens = trimmed.components(separatedBy: .whitespaces).filter { !$0.isEmpty }

        for (idx, token) in tokens.enumerated() {
            guard let kind = SwiftASTDeclarationKind(rawValue: token), idx + 1 < tokens.count else { continue }
            let rawNameToken = tokens[idx + 1]
            let identifier = rawNameToken.components(separatedBy: Tokens.identifierTerminators).first ?? ""
            guard !identifier.isEmpty, !identifier.contains(Tokens.attributePrefix) else { continue }

            var inheritance: [String] = []
            if kind != .functionDecl, let colonIdx = line.firstIndex(of: Tokens.colonChar) {
                let afterColon = line[line.index(after: colonIdx)...]
                let cleanInheritance = afterColon.components(separatedBy: Tokens.inheritanceTerminators).first ?? ""
                let rawList = cleanInheritance.components(separatedBy: Tokens.whereKeyword).first ?? ""
                inheritance = rawList.components(separatedBy: Tokens.commaSeparator)
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
            }
            return SwiftASTSymbolDescriptor(kind: kind, name: identifier, inheritanceTypes: inheritance, relativeFilePath: path, lineNumber: lineNumber)
        }
        return nil
    }
}
