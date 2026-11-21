// ABOUTME: EngineContext/SwiftAST/SwiftASTSymbolScanner.swift
// ROLE: Однопроходный лексический сканер Swift AST для извлечения символов, конформансов и import-зависимостей.
// BOUNDARIES: Запрещены тяжеловесные зависимости SwiftSyntax, обращения к UI-фреймворкам и AppStrings.
// CONTEXT: .context/entities/modules/mod-core-runtime.md

package import Domain
package import Foundation

/// Лексический сканер объявлений Swift верхнего уровня, членов типов и `import`-модулей с фильтрацией комментариев и
/// строковых литералов.
package struct SwiftASTSymbolScanner: Sendable {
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

    package init() {}

    /// Сканирует файл по указанному `URL` и возвращает извлечённые дескрипторы символов.
    package func scanFile(at fileURL: URL, relativeFilePath: String) -> [SwiftASTSymbolDescriptor] {
        scanFileWithImports(at: fileURL, relativeFilePath: relativeFilePath).symbols
    }

    /// Читает исходный файл и за единый лексический проход извлекает AST-символы вместе со списком импортированных
    /// модулей.
    package func scanFileWithImports(at fileURL: URL, relativeFilePath: String) -> SwiftFileASTScanResult {
        guard let source = try? String(contentsOf: fileURL, encoding: .utf8) else {
            return SwiftFileASTScanResult(symbols: [], importedModules: [])
        }
        return scanSymbolsAndImports(in: source, relativeFilePath: relativeFilePath)
    }

    /// Лексически анализирует исходный код Swift в памяти и возвращает список объявлений.
    package func scanSymbols(in source: String, relativeFilePath: String) -> [SwiftASTSymbolDescriptor] {
        scanSymbolsAndImports(in: source, relativeFilePath: relativeFilePath).symbols
    }

    /// Выполняет единый проход по строкам исходного кода, пропуская комментарии и строковые литералы.
    package func scanSymbolsAndImports(in source: String, relativeFilePath: String) -> SwiftFileASTScanResult {
        var symbols: [SwiftASTSymbolDescriptor] = []
        var importedSet: Set<String> = []
        var inBlockComment = false
        var inMultilineString = false
        var braceDepth = 0

        for (index, line) in source.components(separatedBy: .newlines).enumerated() {
            let sanitized = stripCommentsAndStrings(
                from: line,
                inBlockComment: &inBlockComment,
                inMultilineString: &inMultilineString
            )
            if let moduleName = extractImportedModule(from: sanitized) {
                importedSet.insert(moduleName)
                continue
            }
            if braceDepth <= Tokens.maxScannedBraceDepth,
               let symbol = extractDeclaration(from: sanitized, line: index + 1, path: relativeFilePath) {
                symbols.append(symbol)
            }
            braceDepth = max(0, braceDepth + countBraceDelta(in: sanitized))
        }
        return SwiftFileASTScanResult(symbols: symbols, importedModules: importedSet.sorted())
    }

    // MARK: - Приватные лексические примитивы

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
                while idx < line.endIndex, line[idx] != Tokens.doubleQuoteChar {
                    idx = (line[idx] == Tokens.escapeChar && line.index(after: idx) < line.endIndex)
                        ? line.index(idx, offsetBy: Tokens.escapedCharStep)
                        : line.index(after: idx)
                }
                if idx < line.endIndex {
                    idx = line.index(after: idx)
                }
            } else {
                output.append(line[idx])
                idx = line.index(after: idx)
            }
        }
        return output
    }

    private func countBraceDelta(in text: String) -> Int {
        text.reduce(0) { $0 + ($1 == Tokens.openBraceChar ? 1 : ($1 == Tokens.closeBraceChar ? -1 : 0)) }
    }

    private func extractImportedModule(from sanitizedLine: String) -> String? {
        let tokens = sanitizedLine.components(separatedBy: .whitespaces).filter { !$0.isEmpty }
        guard let importIdx = tokens.firstIndex(of: SwiftASTSyntaxTokens.importKeyword),
              importIdx + 1 < tokens.count else {
            return nil
        }
        let candidate = tokens.last ?? ""
        let rootModule = candidate.components(separatedBy: SwiftASTSyntaxTokens.dotSeparator).first ?? ""
        return rootModule.isEmpty || rootModule.hasPrefix(Tokens.attributePrefix) ? nil : rootModule
    }

    private func extractDeclaration(from line: String, line lineNumber: Int,
                                    path: String) -> SwiftASTSymbolDescriptor? {
        let tokens = line.components(separatedBy: .whitespaces).filter { !$0.isEmpty }
        for (idx, token) in tokens.enumerated() {
            guard let kind = SwiftASTDeclarationKind(rawValue: token), idx + 1 < tokens.count else {
                continue
            }
            let identifier = tokens[idx + 1].components(separatedBy: Tokens.identifierTerminators).first ?? ""
            guard !identifier.isEmpty, !identifier.contains(Tokens.attributePrefix) else {
                continue
            }
            var inheritance: [String] = []
            if kind != .functionDecl, let colonIdx = line.firstIndex(of: Tokens.colonChar) {
                let afterColon = line[line.index(after: colonIdx)...]
                let cleanInheritance = afterColon.components(separatedBy: Tokens.inheritanceTerminators).first ?? ""
                let rawList = cleanInheritance.components(separatedBy: Tokens.whereKeyword).first ?? ""
                inheritance = rawList.components(separatedBy: Tokens.commaSeparator)
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
            }
            return SwiftASTSymbolDescriptor(
                kind: kind,
                name: identifier,
                inheritanceTypes: inheritance,
                relativeFilePath: path,
                lineNumber: lineNumber
            )
        }
        return nil
    }
}
