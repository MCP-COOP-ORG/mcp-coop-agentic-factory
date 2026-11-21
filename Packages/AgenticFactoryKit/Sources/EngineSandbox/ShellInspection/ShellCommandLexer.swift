// ABOUTME: EngineSandbox/ShellInspection/ShellCommandLexer.swift
// ROLE: Детерминированный однопроходный O(N) лексер shell-строк с разбором кавычек, экранирования, конвейеров, редиректов и подоболочек.
// BOUNDARIES: Запрещены регулярные выражения, запуск подпроцессов и платформенные UI-зависимости.
// CONTEXT: .context/entities/modules/mod-core-sandbox.md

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
    package var isMutatingFileRedirect: Bool {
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

/// Результат лексического разбора shell-строки с флагом незакрытых кавычек или подоболочек.
package struct ShellLexResult: Sendable, Equatable {
    package let tokens: [ShellToken]
    package let hasUnterminatedConstruct: Bool

    package init(tokens: [ShellToken], hasUnterminatedConstruct: Bool) {
        self.tokens = tokens
        self.hasUnterminatedConstruct = hasUnterminatedConstruct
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

    package static func tokenize(_ commandLine: String) -> [ShellToken] {
        lex(commandLine).tokens
    }

    package static func lex(_ commandLine: String) -> ShellLexResult {
        let chars = Array(commandLine)
        let count = chars.count
        var index = 0
        var tokens: [ShellToken] = []
        var currentWord = ""
        var hasWordContent = false
        var pendingSubshells: [String] = []
        var hasUnterminated = false

        func flushWord() {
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

        while index < count {
            let char = chars[index]
            if char == Syntax.space || char == Syntax.tab || char == Syntax.carriageReturn {
                flushWord()
                index += 1
                continue
            }
            if char == Syntax.newline {
                flushWord()
                tokens.append(.controlOperator(.newline))
                index += 1
                continue
            }
            if char == Syntax.hash, !hasWordContent {
                while index < count, chars[index] != Syntax.newline {
                    index += 1
                }
                continue
            }
            if char == Syntax.openParen, !hasWordContent {
                let (inner, nextIndex, closed) = consumeBalancedParens(in: chars, from: index + 1)
                if !closed {
                    hasUnterminated = true
                }
                tokens.append(.subshell(inner))
                index = nextIndex
                continue
            }
            if char == Syntax.backslash {
                hasWordContent = true
                if index + 1 < count {
                    if chars[index + 1] != Syntax.newline {
                        currentWord.append(chars[index + 1])
                    }
                    index += 2
                } else {
                    hasUnterminated = true
                    index += 1
                }
                continue
            }
            if char == Syntax.singleQuote {
                hasWordContent = true
                index += 1
                var closed = false
                while index < count {
                    if chars[index] == Syntax.singleQuote {
                        closed = true
                        index += 1
                        break
                    }
                    currentWord.append(chars[index])
                    index += 1
                }
                if !closed {
                    hasUnterminated = true
                }
                continue
            }
            if char == Syntax.doubleQuote {
                hasWordContent = true
                index += 1
                var closed = false
                while index < count {
                    let inner = chars[index]
                    if inner == Syntax.doubleQuote {
                        closed = true
                        index += 1
                        break
                    }
                    if inner == Syntax.backslash, index + 1 < count {
                        currentWord.append(chars[index + 1])
                        index += 2
                        continue
                    }
                    if inner == Syntax.dollar, index + 1 < count, chars[index + 1] == Syntax.openParen {
                        let (subExpr, nextIdx, subClosed) = consumeBalancedParens(in: chars, from: index + 2)
                        if !subClosed {
                            hasUnterminated = true
                        }
                        pendingSubshells.append(subExpr)
                        currentWord.append("$(\(subExpr))")
                        index = nextIdx
                        continue
                    }
                    if inner == Syntax.backtick {
                        let (subExpr, nextIdx, subClosed) = consumeBackticks(in: chars, from: index + 1)
                        if !subClosed {
                            hasUnterminated = true
                        }
                        pendingSubshells.append(subExpr)
                        currentWord.append("`\(subExpr)`")
                        index = nextIdx
                        continue
                    }
                    currentWord.append(inner)
                    index += 1
                }
                if !closed {
                    hasUnterminated = true
                }
                continue
            }
            if char == Syntax.dollar, index + 1 < count, chars[index + 1] == Syntax.openParen {
                let (subExpr, nextIndex, closed) = consumeBalancedParens(in: chars, from: index + 2)
                if !closed {
                    hasUnterminated = true
                }
                if hasWordContent {
                    currentWord.append("$(\(subExpr))")
                    pendingSubshells.append(subExpr)
                } else {
                    tokens.append(.subshell(subExpr))
                }
                index = nextIndex
                continue
            }
            if char == Syntax.backtick {
                let (subExpr, nextIndex, closed) = consumeBackticks(in: chars, from: index + 1)
                if !closed {
                    hasUnterminated = true
                }
                if hasWordContent {
                    currentWord.append("`\(subExpr)`")
                    pendingSubshells.append(subExpr)
                } else {
                    tokens.append(.subshell(subExpr))
                }
                index = nextIndex
                continue
            }
            if !hasWordContent, char.isWholeNumber,
               let (redirectToken, nextIndex) = matchDescriptorRedirection(in: chars, from: index) {
                tokens.append(redirectToken)
                index = nextIndex
                continue
            }
            if let (specialToken, nextIndex) = matchOperatorOrRedirection(in: chars, from: index) {
                flushWord()
                tokens.append(specialToken)
                index = nextIndex
                continue
            }
            hasWordContent = true
            currentWord.append(char)
            index += 1
        }

        flushWord()
        return ShellLexResult(tokens: tokens, hasUnterminatedConstruct: hasUnterminated)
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
                if index + 2 < chars.count, chars[index + 2] == Syntax.greaterThan {
                    return (.redirection(kind: .outputAppend, rawToken: "&>>"), index + 3)
                }
                return (.redirection(kind: .outputOverwrite, rawToken: "&>"), index + 2)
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
                let isHereStr = index + 2 < chars.count && chars[index + 2] == Syntax.lessThan
                return (
                    .redirection(kind: .input, rawToken: "\(prefix)\(isHereStr ? "<<<" : "<<")"),
                    index + (isHereStr ? 3 : 2)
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
