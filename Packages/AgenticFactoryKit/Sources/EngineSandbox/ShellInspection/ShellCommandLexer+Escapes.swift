// ABOUTME: EngineSandbox/ShellInspection/ShellCommandLexer+Escapes.swift
// ROLE: Разбор ANSI-C строк ($'...') с hex/escape-последовательностями и детектор раскрытия shell-переменных ($VAR/${VAR}).
// BOUNDARIES: Запрещены регулярные выражения, запуск подпроцессов и платформенные UI-зависимости.
// CONTEXT: Расширение лексера ShellCommandLexer в модуле EngineSandbox для защиты от обфускации путей.

extension ShellCommandLexer {
    private enum ANSICEscapeTokens {
        static let singleQuote: Character = "'"
        static let doubleQuote: Character = "\""
        static let backslash: Character = "\\"
        static let dollar: Character = "$"
        static let openBrace: Character = "{"
        static let underscore: Character = "_"
        static let newline: Character = "\n"
        static let carriageReturn: Character = "\r"
        static let tab: Character = "\t"
        static let nChar: Character = "n"
        static let tChar: Character = "t"
        static let rChar: Character = "r"
        static let xChar: Character = "x"
        static let uLowerChar: Character = "u"
        static let uUpperChar: Character = "U"
        static let octalZeroChar: Character = "0"
        static let octalSevenChar: Character = "7"
        static let octalRadix = 8
        static let octalMaxDigits = 3
        static let hexRadix = 16
        static let hexByteMaxDigits = 2
        static let unicodeHex4Digits = 4
        static let unicodeHex8Digits = 8
        static let pairLength = 2
        static let specialParamChars: Set<Character> = ["?", "#", "*", "@", "$", "!", "-"]
    }

    static func isVariableExpansionStart(in chars: [Character], at index: Int) -> Bool {
        let nextIndex = index + 1
        guard index < chars.count,
              chars[index] == ANSICEscapeTokens.dollar,
              nextIndex < chars.count else {
            return false
        }
        let next = chars[nextIndex]
        return next == ANSICEscapeTokens.openBrace
            || next.isLetter
            || next == ANSICEscapeTokens.underscore
            || next.isWholeNumber
            || ANSICEscapeTokens.specialParamChars.contains(next)
    }

    static func consumeANSICQuoted(cursor: inout LexerCursor) {
        cursor.hasWordContent = true
        cursor.index += ANSICEscapeTokens.pairLength
        var closed = false
        while cursor.index < cursor.count {
            let current = cursor.chars[cursor.index]
            if current == ANSICEscapeTokens.singleQuote {
                closed = true
                cursor.index += 1
                break
            }
            if current == ANSICEscapeTokens.backslash, cursor.index + 1 < cursor.count {
                let (decoded, nextIndex, isKnown) = decodeANSICEscape(in: cursor.chars, from: cursor.index + 1)
                if !isKnown {
                    cursor.hasVariableExpansion = true
                }
                cursor.currentWord.append(decoded)
                cursor.index = nextIndex
                continue
            }
            cursor.currentWord.append(current)
            cursor.index += 1
        }
        if !closed {
            cursor.hasUnterminated = true
        }
    }

    private static func decodeANSICEscape(
        in chars: [Character],
        from escapeIndex: Int
    ) -> (character: Character, nextIndex: Int, isKnown: Bool) {
        let escapeChar = chars[escapeIndex]
        switch escapeChar {
        case ANSICEscapeTokens.nChar:
            return (ANSICEscapeTokens.newline, escapeIndex + 1, true)
        case ANSICEscapeTokens.tChar:
            return (ANSICEscapeTokens.tab, escapeIndex + 1, true)
        case ANSICEscapeTokens.rChar:
            return (ANSICEscapeTokens.carriageReturn, escapeIndex + 1, true)
        case ANSICEscapeTokens.backslash, ANSICEscapeTokens.singleQuote, ANSICEscapeTokens.doubleQuote:
            return (escapeChar, escapeIndex + 1, true)
        case ANSICEscapeTokens.xChar:
            return decodeRadixScalar(
                in: chars,
                startIndex: escapeIndex + 1,
                maxDigits: ANSICEscapeTokens.hexByteMaxDigits,
                radix: ANSICEscapeTokens.hexRadix,
                fallback: escapeChar
            )
        case ANSICEscapeTokens.uLowerChar:
            return decodeRadixScalar(
                in: chars,
                startIndex: escapeIndex + 1,
                maxDigits: ANSICEscapeTokens.unicodeHex4Digits,
                radix: ANSICEscapeTokens.hexRadix,
                fallback: escapeChar
            )
        case ANSICEscapeTokens.uUpperChar:
            return decodeRadixScalar(
                in: chars,
                startIndex: escapeIndex + 1,
                maxDigits: ANSICEscapeTokens.unicodeHex8Digits,
                radix: ANSICEscapeTokens.hexRadix,
                fallback: escapeChar
            )
        case ANSICEscapeTokens.octalZeroChar ... ANSICEscapeTokens.octalSevenChar:
            return decodeRadixScalar(
                in: chars,
                startIndex: escapeIndex,
                maxDigits: ANSICEscapeTokens.octalMaxDigits,
                radix: ANSICEscapeTokens.octalRadix,
                fallback: escapeChar
            )
        default:
            return (escapeChar, escapeIndex + 1, false)
        }
    }

    private static func decodeRadixScalar(
        in chars: [Character],
        startIndex: Int,
        maxDigits: Int,
        radix: Int,
        fallback: Character
    ) -> (character: Character, nextIndex: Int, isKnown: Bool) {
        var endIndex = startIndex
        let limit = min(chars.count, startIndex + maxDigits)
        while endIndex < limit, Int(String(chars[endIndex]), radix: radix) != nil {
            endIndex += 1
        }
        guard endIndex > startIndex,
              let codePoint = UInt32(String(chars[startIndex ..< endIndex]), radix: radix),
              let scalar = UnicodeScalar(codePoint) else {
            return (fallback, min(chars.count, startIndex + 1), false)
        }
        return (Character(scalar), endIndex, true)
    }
}
