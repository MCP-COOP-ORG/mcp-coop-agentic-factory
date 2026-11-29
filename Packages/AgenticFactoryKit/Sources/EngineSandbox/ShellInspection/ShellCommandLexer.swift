// ABOUTME: EngineSandbox/ShellInspection/ShellCommandLexer.swift
// ROLE: Детерминированный однопроходный O(N) лексер shell-строк с разбором кавычек, экранирования, конвейеров, редиректов и подоболочек.
// BOUNDARIES: Запрещены регулярные выражения, запуск подпроцессов и платформенные UI-зависимости.
// CONTEXT: Однопроходный лексер командной строки внутри EngineSandbox для статического анализа безопасности shell-вызовов.

/// Операторы управления потоком выполнения и конвейеризации команд в POSIX/zsh оболочке.
package enum ShellOperatorKind: String, Sendable, Equatable {
    case pipe = "|"
    case pipeStderr = "|&"
    case andIf = "&&"
    case orIf = "||"
    case semicolon = ";"
    case background = "&"
    case newline = "\n"
}

/// Классификация операторов перенаправления дескрипторов ввода-вывода.
package enum ShellRedirectionKind: Sendable, Equatable {
    case input
    case outputOverwrite
    case outputAppend
    case descriptorDuplicate

    /// Показывает, создаёт или перезаписывает ли редирект целевой файл на диске.
    var isMutatingFileRedirect: Bool {
        self == .outputOverwrite || self == .outputAppend
    }
}

/// Детерминированный токен разобранной shell-команды.
package enum ShellToken: Sendable, Equatable {
    case word(String)
    case controlOperator(ShellOperatorKind)
    case redirection(kind: ShellRedirectionKind, rawToken: String)
    case subshell(String)
}

/// Результат лексического разбора shell-строки с флагом незакрытых кавычек, подоболочек и раскрытия переменных.
package struct ShellLexResult: Sendable, Equatable {
    package let tokens: [ShellToken]
    package let hasUnterminatedConstruct: Bool
    package let hasVariableExpansion: Bool

    package init(
        tokens: [ShellToken],
        hasUnterminatedConstruct: Bool,
        hasVariableExpansion: Bool = false
    ) {
        self.tokens = tokens
        self.hasUnterminatedConstruct = hasUnterminatedConstruct
        self.hasVariableExpansion = hasVariableExpansion
    }
}

/// Конечный автомат токенизации shell-выражений без регулярных выражений.
package enum ShellCommandLexer: Sendable {
    private enum Syntax {
        static let singleQuote: Character = "'"
        static let doubleQuote: Character = "\""
        static let backtick: Character = "`"
        static let backslash: Character = "\\"
        static let dollar: Character = "$"
        static let openParen: Character = "("
        static let closeParen: Character = ")"
        static let pipe: Character = "|"
        static let ampersand: Character = "&"
        static let semicolon: Character = ";"
        static let lessThan: Character = "<"
        static let greaterThan: Character = ">"
        static let hash: Character = "#"
        static let dash: Character = "-"
        static let newline: Character = "\n"
        static let carriageReturn: Character = "\r"
        static let space: Character = " "
        static let tab: Character = "\t"
    }

    private enum OperatorLengths {
        static let pair = 2
        static let triple = 3
    }

    struct LexerCursor {
        let chars: [Character]
        var index = 0
        var tokens: [ShellToken] = []
        var currentWord = ""
        var hasWordContent = false
        var pendingSubshells: [String] = []
        var hasUnterminated = false
        var hasVariableExpansion = false

        var count: Int {
            chars.count
        }

        mutating func flushWord() {
            if hasWordContent {
                tokens.append(.word(currentWord))
                currentWord.removeAll(keepingCapacity: true)
                hasWordContent = false
            }
            for expr in pendingSubshells {
                tokens.append(.subshell(expr))
            }
            pendingSubshells.removeAll(keepingCapacity: true)
        }
    }

    package static func tokenize(_ commandLine: String) -> [ShellToken] {
        lex(commandLine).tokens
    }

    package static func lex(_ commandLine: String) -> ShellLexResult {
        var cursor = LexerCursor(chars: Array(commandLine))

        while cursor.index < cursor.count {
            let char = cursor.chars[cursor.index]
            if consumeWhitespaceOrComment(char, cursor: &cursor) {
                continue
            }
            if consumeQuotedOrEscaped(char, cursor: &cursor) {
                continue
            }
            if consumeSubshellOrOperator(char, cursor: &cursor) {
                continue
            }
            if char == Syntax.dollar, isVariableExpansionStart(in: cursor.chars, at: cursor.index) {
                cursor.hasVariableExpansion = true
            }
            cursor.hasWordContent = true
            cursor.currentWord.append(char)
            cursor.index += 1
        }

        cursor.flushWord()
        return ShellLexResult(
            tokens: cursor.tokens,
            hasUnterminatedConstruct: cursor.hasUnterminated,
            hasVariableExpansion: cursor.hasVariableExpansion
        )
    }

    private static func consumeWhitespaceOrComment(_ char: Character, cursor: inout LexerCursor) -> Bool {
        if char == Syntax.space || char == Syntax.tab || char == Syntax.carriageReturn {
            cursor.flushWord()
            cursor.index += 1
            return true
        }
        if char == Syntax.newline {
            cursor.flushWord()
            cursor.tokens.append(.controlOperator(.newline))
            cursor.index += 1
            return true
        }
        if char == Syntax.hash, !cursor.hasWordContent {
            while cursor.index < cursor.count, cursor.chars[cursor.index] != Syntax.newline {
                cursor.index += 1
            }
            return true
        }
        return false
    }

    private static func consumeQuotedOrEscaped(_ char: Character, cursor: inout LexerCursor) -> Bool {
        if char == Syntax.backslash {
            cursor.hasWordContent = true
            if cursor.index + 1 < cursor.count {
                if cursor.chars[cursor.index + 1] != Syntax.newline {
                    cursor.currentWord.append(cursor.chars[cursor.index + 1])
                }
                cursor.index += OperatorLengths.pair
            } else {
                cursor.hasUnterminated = true
                cursor.index += 1
            }
            return true
        }
        if char == Syntax.dollar,
           cursor.index + 1 < cursor.count,
           cursor.chars[cursor.index + 1] == Syntax.singleQuote {
            consumeANSICQuoted(cursor: &cursor)
            return true
        }
        if char == Syntax.singleQuote {
            consumeSingleQuoted(cursor: &cursor)
            return true
        }
        if char == Syntax.doubleQuote {
            consumeDoubleQuoted(cursor: &cursor)
            return true
        }
        return false
    }

    private static func consumeSingleQuoted(cursor: inout LexerCursor) {
        cursor.hasWordContent = true
        cursor.index += 1
        var closed = false
        while cursor.index < cursor.count {
            if cursor.chars[cursor.index] == Syntax.singleQuote {
                closed = true
                cursor.index += 1
                break
            }
            cursor.currentWord.append(cursor.chars[cursor.index])
            cursor.index += 1
        }
        if !closed {
            cursor.hasUnterminated = true
        }
    }

    private static func consumeDoubleQuoted(cursor: inout LexerCursor) {
        cursor.hasWordContent = true
        cursor.index += 1
        var closed = false
        while cursor.index < cursor.count {
            let inner = cursor.chars[cursor.index]
            if inner == Syntax.doubleQuote {
                closed = true
                cursor.index += 1
                break
            }
            if inner == Syntax.backslash, cursor.index + 1 < cursor.count {
                cursor.currentWord.append(cursor.chars[cursor.index + 1])
                cursor.index += OperatorLengths.pair
                continue
            }
            if inner == Syntax.dollar, cursor.index + 1 < cursor.count,
               cursor.chars[cursor.index + 1] == Syntax.openParen {
                let (subExpr, nextIdx, subClosed) = consumeBalancedParens(
                    in: cursor.chars,
                    from: cursor.index + OperatorLengths.pair
                )
                if !subClosed {
                    cursor.hasUnterminated = true
                }
                cursor.pendingSubshells.append(subExpr)
                cursor.currentWord.append("$(\(subExpr))")
                cursor.index = nextIdx
                continue
            }
            if inner == Syntax.dollar, isVariableExpansionStart(in: cursor.chars, at: cursor.index) {
                cursor.hasVariableExpansion = true
            }
            if inner == Syntax.backtick {
                let (subExpr, nextIdx, subClosed) = consumeBackticks(in: cursor.chars, from: cursor.index + 1)
                if !subClosed {
                    cursor.hasUnterminated = true
                }
                cursor.pendingSubshells.append(subExpr)
                cursor.currentWord.append("`\(subExpr)`")
                cursor.index = nextIdx
                continue
            }
            cursor.currentWord.append(inner)
            cursor.index += 1
        }
        if !closed {
            cursor.hasUnterminated = true
        }
    }

    private static func consumeSubshellOrOperator(_ char: Character, cursor: inout LexerCursor) -> Bool {
        if char == Syntax.openParen, !cursor.hasWordContent {
            let (inner, nextIndex, closed) = consumeBalancedParens(in: cursor.chars, from: cursor.index + 1)
            if !closed {
                cursor.hasUnterminated = true
            }
            cursor.tokens.append(.subshell(inner))
            cursor.index = nextIndex
            return true
        }
        if char == Syntax.dollar, cursor.index + 1 < cursor.count,
           cursor.chars[cursor.index + 1] == Syntax.openParen {
            let (subExpr, nextIndex, closed) = consumeBalancedParens(
                in: cursor.chars,
                from: cursor.index + OperatorLengths.pair
            )
            if !closed {
                cursor.hasUnterminated = true
            }
            appendInlineSubshell(subExpr, wrapped: "$(\(subExpr))", cursor: &cursor)
            cursor.index = nextIndex
            return true
        }
        if char == Syntax.backtick {
            let (subExpr, nextIndex, closed) = consumeBackticks(in: cursor.chars, from: cursor.index + 1)
            if !closed {
                cursor.hasUnterminated = true
            }
            appendInlineSubshell(subExpr, wrapped: "`\(subExpr)`", cursor: &cursor)
            cursor.index = nextIndex
            return true
        }
        if !cursor.hasWordContent, char.isWholeNumber,
           let (redirectToken, nextIndex) = matchDescriptorRedirection(in: cursor.chars, from: cursor.index) {
            cursor.tokens.append(redirectToken)
            cursor.index = nextIndex
            return true
        }
        if let (specialToken, nextIndex) = matchOperatorOrRedirection(in: cursor.chars, from: cursor.index) {
            cursor.flushWord()
            cursor.tokens.append(specialToken)
            cursor.index = nextIndex
            return true
        }
        return false
    }

    private static func appendInlineSubshell(_ subExpr: String, wrapped: String, cursor: inout LexerCursor) {
        if cursor.hasWordContent {
            cursor.currentWord.append(wrapped)
            cursor.pendingSubshells.append(subExpr)
        } else {
            cursor.tokens.append(.subshell(subExpr))
        }
    }

    // MARK: - Внутренние распознаватели операторов и подоболочек

    private static func matchDescriptorRedirection(in chars: [Character], from start: Int) -> (ShellToken, Int)? {
        var idx = start
        while idx < chars.count, chars[idx].isWholeNumber {
            idx += 1
        }
        guard idx < chars.count, chars[idx] == Syntax.greaterThan || chars[idx] == Syntax.lessThan else {
            return nil
        }
        return matchRedirection(in: chars, from: idx, prefix: String(chars[start ..< idx]))
    }

    private static func matchOperatorOrRedirection(in chars: [Character], from index: Int) -> (ShellToken, Int)? {
        let char = chars[index]
        let next: Character? = (index + 1 < chars.count) ? chars[index + 1] : nil
        if char == Syntax.semicolon {
            return (.controlOperator(.semicolon), index + 1)
        }
        if char == Syntax.pipe {
            if next == Syntax.pipe {
                return (.controlOperator(.orIf), index + 2)
            }
            if next == Syntax.ampersand {
                return (.controlOperator(.pipeStderr), index + 2)
            }
            return (.controlOperator(.pipe), index + 1)
        }
        if char == Syntax.ampersand {
            if next == Syntax.ampersand {
                return (.controlOperator(.andIf), index + 2)
            }
            if next == Syntax.greaterThan {
                if index + OperatorLengths.pair < chars.count,
                   chars[index + OperatorLengths.pair] == Syntax.greaterThan {
                    return (.redirection(kind: .outputAppend, rawToken: "&>>"), index + OperatorLengths.triple)
                }
                return (.redirection(kind: .outputOverwrite, rawToken: "&>"), index + OperatorLengths.pair)
            }
            return (.controlOperator(.background), index + 1)
        }
        if char == Syntax.greaterThan || char == Syntax.lessThan {
            return matchRedirection(in: chars, from: index, prefix: "")
        }
        return nil
    }

    private static func matchRedirection(in chars: [Character], from index: Int, prefix: String) -> (ShellToken, Int)? {
        let char = chars[index]
        let next: Character? = (index + 1 < chars.count) ? chars[index + 1] : nil
        if char == Syntax.lessThan {
            if next == Syntax.lessThan {
                let isHereStr = index + OperatorLengths.pair < chars.count
                    && chars[index + OperatorLengths.pair] == Syntax.lessThan
                return (
                    .redirection(kind: .input, rawToken: "\(prefix)\(isHereStr ? "<<<" : "<<")"),
                    index + (isHereStr ? OperatorLengths.triple : OperatorLengths.pair)
                )
            }
            if next == Syntax.ampersand {
                let (target, endIdx) = consumeNumericOrDash(in: chars, from: index + 2)
                return (.redirection(kind: .descriptorDuplicate, rawToken: "\(prefix)<&\(target)"), endIdx)
            }
            return (.redirection(kind: .input, rawToken: "\(prefix)<"), index + 1)
        }
        if char == Syntax.greaterThan {
            if next == Syntax.greaterThan {
                return (
                    .redirection(kind: .outputAppend, rawToken: "\(prefix)>>"),
                    index + 2
                )
            }
            if next == Syntax.pipe {
                return (.redirection(kind: .outputOverwrite, rawToken: "\(prefix)>|"), index + 2)
            }
            if next == Syntax.ampersand {
                let (target, endIdx) = consumeNumericOrDash(in: chars, from: index + 2)
                let kind: ShellRedirectionKind = target.isEmpty ? .outputOverwrite : .descriptorDuplicate
                return (.redirection(kind: kind, rawToken: "\(prefix)>&\(target)"), endIdx)
            }
            return (.redirection(kind: .outputOverwrite, rawToken: "\(prefix)>"), index + 1)
        }
        return nil
    }

    private static func consumeNumericOrDash(in chars: [Character], from start: Int) -> (String, Int) {
        guard start < chars.count else { return ("", start) }
        if chars[start] == Syntax.dash {
            return (String(Syntax.dash), start + 1)
        }
        var idx = start
        while idx < chars.count, chars[idx].isWholeNumber {
            idx += 1
        }
        return (String(chars[start ..< idx]), idx)
    }

    private static func consumeBalancedParens(in chars: [Character], from start: Int) -> (String, Int, Bool) {
        var idx = start, depth = 1, inSingle = false, inDouble = false, buffer = ""
        while idx < chars.count {
            let char = chars[idx]
            if char == Syntax.backslash, !inSingle, idx + 1 < chars.count {
                buffer.append(char)
                buffer.append(chars[idx + 1])
                idx += 2
                continue
            }
            if char == Syntax.singleQuote, !inDouble {
                inSingle.toggle()
            } else if char == Syntax.doubleQuote, !inSingle {
                inDouble.toggle()
            } else if !inSingle, !inDouble {
                if char == Syntax.openParen {
                    depth += 1
                } else if char == Syntax.closeParen {
                    depth -= 1
                    if depth == 0 {
                        return (buffer, idx + 1, true)
                    }
                }
            }
            buffer.append(char)
            idx += 1
        }
        return (buffer, idx, false)
    }

    private static func consumeBackticks(in chars: [Character], from start: Int) -> (String, Int, Bool) {
        var idx = start, buffer = ""
        while idx < chars.count {
            let char = chars[idx]
            if char == Syntax.backslash, idx + 1 < chars.count {
                let next = chars[idx + 1]
                if next == Syntax.backtick || next == Syntax.backslash || next == Syntax.dollar {
                    buffer.append(next)
                } else {
                    buffer.append(char)
                    buffer.append(next)
                }
                idx += 2
                continue
            }
            if char == Syntax.backtick {
                return (buffer, idx + 1, true)
            }
            buffer.append(char)
            idx += 1
        }
        return (buffer, idx, false)
    }
}
