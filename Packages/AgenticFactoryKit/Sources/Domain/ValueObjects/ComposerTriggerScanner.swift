// ABOUTME: Domain/ValueObjects/ComposerTriggerScanner.swift
// ROLE: Детектор триггеров автодополнения промпта (@ и /) с диапазонами замены и префиксами.
// BOUNDARIES: Запрещены UI-компоненты NSTextView, AppKit и привязка к конкретному текстовому редактору.
// CONTEXT: Лексический анализатор текста ввода для обнаружения триггеров вызова слэш-команд и упоминаний.

import Foundation

/// Неизменяемое описание активного совпадения триггера (/ или @) в поле ввода композера.
package struct ActiveComposerTriggerMatch: Sendable, Equatable {
    /// Символ триггера (/ или @).
    package let triggerCharacter: Character
    /// Диапазон токена от символа триггера до правой границы.
    package let tokenRange: Range<String.Index>
    /// Поисковый префикс после символа триггера.
    package let query: String
    /// Смещение символа триггера в UTF-16 кодовых единицах.
    package let triggerUTF16Location: Int

    package init(
        triggerCharacter: Character,
        tokenRange: Range<String.Index>,
        query: String,
        triggerUTF16Location: Int
    ) {
        self.triggerCharacter = triggerCharacter
        self.tokenRange = tokenRange
        self.query = query
        self.triggerUTF16Location = triggerUTF16Location
    }
}

/// Чистый синтаксический сканер строковых триггеров композера.
package enum ComposerTriggerScanner: Sendable {
    package static let backtickCharacter: Character = "`"

    /// Безопасно сопоставляет UTF-16 смещение каретки с индексом String.Index.
    package static func resolveCharacterBoundaryIndex(in text: String, caretUTF16Offset: Int?) -> String.Index {
        guard let rawOffset = caretUTF16Offset else {
            return text.endIndex
        }
        let utf16View = text.utf16
        let clampedOffset = min(max(0, rawOffset), utf16View.count)
        let utf16Index = utf16View.index(utf16View.startIndex, offsetBy: clampedOffset)
        if let exactIndex = utf16Index.samePosition(in: text) {
            return exactIndex
        }
        if utf16Index > utf16View.startIndex {
            let previousUTF16 = utf16View.index(before: utf16Index)
            if let alignedIndex = previousUTF16.samePosition(in: text) {
                return alignedIndex
            }
        }
        return text.endIndex
    }

    /// Находит активный токен [trigger][query] перед текущей позицией курсора для всплывающей палитры.
    package static func activeMatch(
        in text: String,
        caretUTF16Offset: Int? = nil,
        triggerCharacter: Character,
        isValidQueryCharacter: (Character) -> Bool
    ) -> ActiveComposerTriggerMatch? {
        guard !text.isEmpty else {
            return nil
        }
        let caretIndex = resolveCharacterBoundaryIndex(in: text, caretUTF16Offset: caretUTF16Offset)

        var backtickCount = 0
        for character in text[..<caretIndex] where character == backtickCharacter {
            backtickCount += 1
        }
        guard backtickCount.isMultiple(of: 2) else {
            return nil
        }

        var wordStart = caretIndex
        while wordStart > text.startIndex {
            let previousIndex = text.index(before: wordStart)
            let previousChar = text[previousIndex]
            if previousChar.isWhitespace || previousChar.isNewline {
                break
            }
            wordStart = previousIndex
        }

        guard wordStart < caretIndex, text[wordStart] == triggerCharacter else {
            return nil
        }

        var wordEnd = caretIndex
        while wordEnd < text.endIndex {
            let currentChar = text[wordEnd]
            if currentChar.isWhitespace || currentChar.isNewline || currentChar == backtickCharacter {
                break
            }
            wordEnd = text.index(after: wordEnd)
        }

        let afterTriggerStart = text.index(after: wordStart)
        let fullAfterTrigger = text[afterTriggerStart ..< wordEnd]
        guard fullAfterTrigger.allSatisfy(isValidQueryCharacter) else {
            return nil
        }

        let querySlice = text[afterTriggerStart ..< caretIndex]
        let triggerUTF16Location = wordStart.utf16Offset(in: text)
        return ActiveComposerTriggerMatch(
            triggerCharacter: triggerCharacter,
            tokenRange: wordStart ..< wordEnd,
            query: String(querySlice),
            triggerUTF16Location: triggerUTF16Location
        )
    }

    /// Извлекает все валидные самостоятельные токены триггера в тексте вне кодовых блоков.
    package static func extractStandaloneTokens(
        in text: String,
        triggerCharacter: Character,
        isValidQueryCharacter: (Character) -> Bool
    ) -> [ActiveComposerTriggerMatch] {
        guard !text.isEmpty else {
            return []
        }

        var matches: [ActiveComposerTriggerMatch] = []
        var currentIndex = text.startIndex
        var backtickCount = 0

        while currentIndex < text.endIndex {
            let character = text[currentIndex]

            if character == backtickCharacter {
                backtickCount += 1
                currentIndex = text.index(after: currentIndex)
                continue
            }

            if backtickCount.isMultiple(of: 2), character == triggerCharacter {
                let isWordStart: Bool
                if currentIndex == text.startIndex {
                    isWordStart = true
                } else {
                    let previousChar = text[text.index(before: currentIndex)]
                    isWordStart = previousChar.isWhitespace || previousChar.isNewline
                }

                if isWordStart {
                    let wordStart = currentIndex
                    let afterTrigger = text.index(after: wordStart)
                    var wordEnd = afterTrigger

                    while wordEnd < text.endIndex {
                        let nextChar = text[wordEnd]
                        if nextChar.isWhitespace || nextChar.isNewline || nextChar == backtickCharacter {
                            break
                        }
                        wordEnd = text.index(after: wordEnd)
                    }

                    if wordEnd > afterTrigger {
                        let candidateQuery = text[afterTrigger ..< wordEnd]
                        if candidateQuery.allSatisfy(isValidQueryCharacter) {
                            let match = ActiveComposerTriggerMatch(
                                triggerCharacter: triggerCharacter,
                                tokenRange: wordStart ..< wordEnd,
                                query: String(candidateQuery),
                                triggerUTF16Location: wordStart.utf16Offset(in: text)
                            )
                            matches.append(match)
                            currentIndex = wordEnd
                            continue
                        }
                    }
                }
            }

            currentIndex = text.index(after: currentIndex)
        }

        return matches
    }
}
