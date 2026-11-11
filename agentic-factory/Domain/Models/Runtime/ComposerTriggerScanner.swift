//
//  ComposerTriggerScanner.swift
//  MCP Coop: Agentic Factory
//  Domain/Models/Runtime
//  Универсальный чистый сканер триггеров композера (`/` для Slash-команд и `@` для At-Mentions):
//  проверка границ слов, учёт чётности обратных кавычек кодовых блоков и извлечение самостоятельных токенов (100% DRY / Clean Architecture / Swift 6 / Sendable / Zero Magic)
//

import Foundation

// MARK: - Результат совпадения активного триггера композера (Single Source of Truth / 100% DRY)

/// Неизменяемое описание активного совпадения триггера (`/` или `@`) в поле ввода композера.
/// Унифицирует обработку позиционирования палитры, фильтрации и точечной замены текста для Slash-команд и At-Mentions.
nonisolated public struct ActiveComposerTriggerMatch: Sendable, Equatable {
    /// Символ триггера (`/` или `@`).
    public let triggerCharacter: Character
    /// Диапазон всего токена от символа триггера до правой границы (для точечной замены при выборе кандидата).
    public let tokenRange: Range<String.Index>
    /// Поисковый префикс после символа триггера (до каретки или до конца токена).
    public let query: String
    /// Смещение символа триггера в UTF-16 кодовых единицах `NSTextView` (для вычисления фрейма всплывающей палитры).
    public let triggerUTF16Location: Int

    public init(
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

// MARK: - Универсальный синтаксический сканер триггеров композера (Zero Magic Strings & Numbers)

/// Высокопроизводительный чистый сканер строковых триггеров композера в слое `Domain`.
/// Гарантирует единую семантику для `/` и `@`:
/// 1. Не открывает палитру внутри инлайн-кода `` `...` `` и кодовых блоков.
/// 2. Требует чёткую границу слова слева (начало строки или пробел/перенос строки), исключая ложные срабатывания в email (`user@domain.com`) и путях (`foo/bar`).
/// 3. Безопасно выравнивает UTF-16 смещения каретки по границам `Character` (суррогатные пары, эмодзи, кириллица).
nonisolated public enum ComposerTriggerScanner: Sendable {
    public static let backtickCharacter: Character = "`"

    /// Безопасно сопоставляет UTF-16 смещение каретки `NSTextView` с индексом границы расширенного графемного кластера `String.Index`.
    public static func resolveCharacterBoundaryIndex(in text: String, caretUTF16Offset: Int?) -> String.Index {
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

    /// Находит активный токен `[trigger][query]` перед текущей позицией курсора для всплывающей палитры автодополнения.
    public static func activeMatch(
        in text: String,
        caretUTF16Offset: Int? = nil,
        triggerCharacter: Character,
        isValidQueryCharacter: (Character) -> Bool
    ) -> ActiveComposerTriggerMatch? {
        guard !text.isEmpty else {
            return nil
        }
        let caretIndex = resolveCharacterBoundaryIndex(in: text, caretUTF16Offset: caretUTF16Offset)

        // Игнорируем триггеры внутри инлайн- или блочного кода (`...`)
        var backtickCount = 0
        for character in text[..<caretIndex] where character == backtickCharacter {
            backtickCount += 1
        }
        guard backtickCount.isMultiple(of: 2) else {
            return nil
        }

        // Ищем начало текущего слова слева от курсора до начала текста или первого пробела/переноса строки
        var wordStart = caretIndex
        while wordStart > text.startIndex {
            let previousIndex = text.index(before: wordStart)
            let previousChar = text[previousIndex]
            if previousChar.isWhitespace || previousChar.isNewline {
                break
            }
            wordStart = previousIndex
        }

        // Токен обязан начинаться с указанного символа триггера (в начале сообщения или сразу после пробела)
        guard wordStart < caretIndex, text[wordStart] == triggerCharacter else {
            return nil
        }

        // Расширяем правую границу слова до следующего пробела/переноса строки на случай правки внутри слова
        var wordEnd = caretIndex
        while wordEnd < text.endIndex {
            let currentChar = text[wordEnd]
            if currentChar.isWhitespace || currentChar.isNewline || currentChar == backtickCharacter {
                break
            }
            wordEnd = text.index(after: wordEnd)
        }

        let afterTriggerStart = text.index(after: wordStart)
        let fullAfterTrigger = text[afterTriggerStart..<wordEnd]
        guard fullAfterTrigger.allSatisfy(isValidQueryCharacter) else {
            return nil
        }

        let querySlice = text[afterTriggerStart..<caretIndex]
        let triggerUTF16Location = wordStart.utf16Offset(in: text)
        return ActiveComposerTriggerMatch(
            triggerCharacter: triggerCharacter,
            tokenRange: wordStart..<wordEnd,
            query: String(querySlice),
            triggerUTF16Location: triggerUTF16Location
        )
    }

    /// За один линейный проход извлекает все валидные самостоятельные токены триггера в тексте вне обратных кавычек `` `...` ``.
    /// Используется для двусторонней синхронизации `inline @token ↔ чипы` и для резолвинга ручных ссылок при отправке сообщения.
    public static func extractStandaloneTokens(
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

            // Извлекаем токены только вне кодовых блоков
            if backtickCount.isMultiple(of: 2), character == triggerCharacter {
                let isAtWordBoundary: Bool
                if currentIndex == text.startIndex {
                    isAtWordBoundary = true
                } else {
                    let previousIndex = text.index(before: currentIndex)
                    let previousCharacter = text[previousIndex]
                    isAtWordBoundary = previousCharacter.isWhitespace || previousCharacter.isNewline
                }

                if isAtWordBoundary {
                    let afterTriggerIndex = text.index(after: currentIndex)
                    var wordEnd = afterTriggerIndex

                    while wordEnd < text.endIndex {
                        let nextChar = text[wordEnd]
                        if nextChar.isWhitespace || nextChar.isNewline || nextChar == backtickCharacter {
                            break
                        }
                        wordEnd = text.index(after: wordEnd)
                    }

                    var trimmedEnd = wordEnd
                    while trimmedEnd > afterTriggerIndex {
                        let lastIndex = text.index(before: trimmedEnd)
                        if trailingSentencePunctuation.contains(text[lastIndex]) {
                            trimmedEnd = lastIndex
                        } else {
                            break
                        }
                    }

                    // Самостоятельный токен обязан содержать хотя бы один символ после триггера
                    if trimmedEnd > afterTriggerIndex {
                        let candidateBody = text[afterTriggerIndex..<trimmedEnd]
                        if candidateBody.allSatisfy(isValidQueryCharacter) {
                            let location = currentIndex.utf16Offset(in: text)
                            let match = ActiveComposerTriggerMatch(
                                triggerCharacter: triggerCharacter,
                                tokenRange: currentIndex..<trimmedEnd,
                                query: String(candidateBody),
                                triggerUTF16Location: location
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

    /// Конечные знаки препинания естественного текста, отделяемые от самостоятельного `@токена` / `/токена` в предложении.
    private static let trailingSentencePunctuation: Set<Character> = [",", ";", "!", "?", ")", "]"]
}
