//
//  PromptComposerAutocompleteController.swift
//  MCP Coop: Agentic Factory
//  Features/PromptComposer/ViewModels
//  Единый контроллер палитр автодополнения Slash-команд (/) и @-меншенов (@):
//  гибридная навигация по категориям и кандидатам, UTF-16 безопасная замена токенов и двусторонняя синхронизация чипов (AC-1..AC-3, AC-8 / SRP / DRY / Zero Magic)
//

import Foundation
import Observation

// MARK: - Состояния закрытия палитр по клавише Escape (Zero Magic)

/// Описание состояния команды `/`, при котором палитра была явно закрыта пользователем.
public struct DismissedSlashState: Equatable, Sendable {
    public let slashUTF16Location: Int
    public let query: String

    public init(slashUTF16Location: Int, query: String) {
        self.slashUTF16Location = slashUTF16Location
        self.query = query
    }
}

/// Описание состояния меншена `@`, при котором палитра была явно закрыта пользователем.
public struct DismissedAtMentionState: Equatable, Sendable {
    public let atUTF16Location: Int
    public let query: String
    public let category: AtMentionCategoryKind?

    public init(
        atUTF16Location: Int,
        query: String,
        category: AtMentionCategoryKind?
    ) {
        self.atUTF16Location = atUTF16Location
        self.query = query
        self.category = category
    }
}

// MARK: - Единый контроллер автодополнения композера (PromptComposerAutocompleteController — SRP / DRY)

/// Изолированный контроллер состояния палитр автодополнения (`/` и `@`) в поле ввода `PromptComposer`.
/// Управляет:
/// 1. Взаимным исключением отображения палитр (активна максимум одна палитра по положению каретки).
/// 2. Гибридной навигацией по 7 контурам `@`-меншенов (категории, приоритетные элементы сессии, ранжированный поиск).
/// 3. Двусторонней реактивной синхронизацией: ручной ввод/удаление текста ↔ `pendingMentions`, и удаление чипа `×` ↔ вырезание токена из текста.
@Observable
@MainActor
public final class PromptComposerAutocompleteController {
    // MARK: - Состояние Slash-команд (/)

    public var availableSlashCommands: [SlashCommandDescriptor] = []
    public var selectedSlashCommandIndex: Int = 0
    var dismissedSlashState: DismissedSlashState? = nil

    // MARK: - Состояние @-меншенов (@)

    public var catalogSnapshot: AtMentionCatalogSnapshot = .empty
    public var selectedAtMentionCategory: AtMentionCategoryKind? = nil
    public var selectedAtMentionIndex: Int = 0
    var dismissedAtMentionState: DismissedAtMentionState? = nil
    public var pendingMentions: [AtMentionAttachment] = []

    public init(
        availableSlashCommands: [SlashCommandDescriptor] = [],
        catalogSnapshot: AtMentionCatalogSnapshot = .empty,
        pendingMentions: [AtMentionAttachment] = []
    ) {
        self.availableSlashCommands = availableSlashCommands
        self.catalogSnapshot = catalogSnapshot
        self.pendingMentions = pendingMentions
    }

    // MARK: - Сканирование активных триггеров

    /// Находит активный токен Slash-команды (`/запрос`) перед кареткой.
    public func activeSlashMatch(
        in text: String,
        caretUTF16Offset: Int?
    ) -> ActiveSlashAutocompleteMatch? {
        SlashCommandTokens.activeAutocompleteMatch(
            in: text,
            caretUTF16Offset: caretUTF16Offset
        )
    }

    /// Находит активный токен `@-меншена` перед кареткой.
    public func activeAtMentionMatch(
        in text: String,
        caretUTF16Offset: Int?
    ) -> ActiveAtMentionAutocompleteMatch? {
        AtMentionTokens.activeAutocompleteMatch(
            in: text,
            caretUTF16Offset: caretUTF16Offset
        )
    }

    // MARK: - Фильтрация элементов палитр

    /// Возвращает список отфильтрованных Slash-команд по активному запросу.
    public func filteredSlashCommands(
        for text: String,
        caretUTF16Offset: Int?
    ) -> [SlashCommandDescriptor] {
        guard let match = activeSlashMatch(in: text, caretUTF16Offset: caretUTF16Offset) else {
            return []
        }
        let query = match.query.trimmingCharacters(in: .whitespaces).lowercased()
        if query.isEmpty {
            return availableSlashCommands
        }
        var prefixMatches: [SlashCommandDescriptor] = []
        var otherMatches: [SlashCommandDescriptor] = []

        for command in availableSlashCommands {
            let slugLower = command.slug.lowercased()
            let titleLower = command.title.lowercased()

            if slugLower.hasPrefix(query) {
                prefixMatches.append(command)
            } else if slugLower.contains(query) || titleLower.contains(query) {
                otherMatches.append(command)
            }
        }
        return prefixMatches + otherMatches
    }

    /// Формирует плоский список элементов палитры `@`-меншенов (категории, приоритетные элементы или ранжированные кандидаты — `AC-2`).
    public func atMentionPaletteItems(
        for text: String,
        caretUTF16Offset: Int?
    ) -> [AtMentionPaletteItem] {
        guard let match = activeAtMentionMatch(in: text, caretUTF16Offset: caretUTF16Offset) else {
            return []
        }
        let activeQuery = match.query

        // 1. Режим выбранной категории: кандидаты только этой категории (даже при 0 совпадений для кнопки Back)
        if let selectedCategory = selectedAtMentionCategory {
            let candidates = catalogSnapshot.filterCandidates(
                query: activeQuery,
                selectedCategory: selectedCategory
            )
            return candidates.map { .candidate($0) }
        }

        // 2. Пустой запрос `@` в корне: сначала доступные категории, затем приоритетные элементы сессии
        let trimmedQuery = activeQuery.trimmingCharacters(in: .whitespaces)
        if trimmedQuery.isEmpty {
            var items: [AtMentionPaletteItem] = []
            let counts = catalogSnapshot.candidateCountsByCategory
            for category in catalogSnapshot.availableCategories {
                let count = counts[category] ?? 0
                items.append(.category(category: category, count: count))
            }
            for priorityItem in catalogSnapshot.priorityCandidates {
                items.append(.candidate(priorityItem))
            }
            return items
        }

        // 3. Непустой запрос `@запрос`: сквозной ранжированный поиск по всем активным контурам
        let candidates = catalogSnapshot.filterCandidates(
            query: activeQuery,
            selectedCategory: nil
        )
        return candidates.map { .candidate($0) }
    }

    // MARK: - Проверка видимости палитр

    /// Показывает, должна ли отображаться палитра Slash-команд.
    public func isSlashPalettePresented(
        in text: String,
        caretUTF16Offset: Int?
    ) -> Bool {
        guard let match = activeSlashMatch(in: text, caretUTF16Offset: caretUTF16Offset) else {
            return false
        }
        let commands = filteredSlashCommands(for: text, caretUTF16Offset: caretUTF16Offset)
        guard !commands.isEmpty else {
            return false
        }
        let candidateState = DismissedSlashState(
            slashUTF16Location: match.slashUTF16Location,
            query: match.query
        )
        if dismissedSlashState == candidateState {
            return false
        }
        return true
    }

    /// Показывает, должна ли отображаться палитра `@`-меншенов (AC-2).
    public func isAtMentionPalettePresented(
        in text: String,
        caretUTF16Offset: Int?
    ) -> Bool {
        guard let match = activeAtMentionMatch(in: text, caretUTF16Offset: caretUTF16Offset) else {
            return false
        }
        let candidateState = DismissedAtMentionState(
            atUTF16Location: match.atUTF16Location,
            query: match.query,
            category: selectedAtMentionCategory
        )
        if dismissedAtMentionState == candidateState {
            return false
        }
        return true
    }

    /// Показывает, активна ли любая палитра автодополнения (`/` или `@`).
    public func isAnyPalettePresented(
        in text: String,
        caretUTF16Offset: Int?
    ) -> Bool {
        isSlashPalettePresented(in: text, caretUTF16Offset: caretUTF16Offset) ||
        isAtMentionPalettePresented(in: text, caretUTF16Offset: caretUTF16Offset)
    }

    // MARK: - Обработка изменений текста и каретки

    /// Реактивно обновляет состояние палитр и синхронизирует меншены при изменении текста или позиции каретки (`AC-2, AC-3`).
    public func handleTextOrCaretChange(
        promptText: String,
        caretUTF16Offset: Int?,
        isSubmittingPrompt: Bool
    ) {
        clampSelectionIndices(promptText: promptText, caretUTF16Offset: caretUTF16Offset)

        // Сброс состояния dismissed для Slash при изменении запроса или положения
        if let match = activeSlashMatch(in: promptText, caretUTF16Offset: caretUTF16Offset) {
            if dismissedSlashState?.slashUTF16Location != match.slashUTF16Location ||
                dismissedSlashState?.query != match.query {
                dismissedSlashState = nil
            }
        } else {
            dismissedSlashState = nil
        }

        // Сброс состояния dismissed для At-Mentions при изменении запроса или положения
        if let match = activeAtMentionMatch(in: promptText, caretUTF16Offset: caretUTF16Offset) {
            if dismissedAtMentionState?.atUTF16Location != match.atUTF16Location ||
                dismissedAtMentionState?.query != match.query {
                dismissedAtMentionState = nil
            }
        } else {
            dismissedAtMentionState = nil
            if selectedAtMentionCategory != nil {
                selectedAtMentionCategory = nil
            }
        }

        // Двусторонняя синхронизация чипов меншенов с текстом промпта (только при обычном редактировании)
        if !isSubmittingPrompt {
            syncMentionsWithPromptText(promptText: promptText, caretUTF16Offset: caretUTF16Offset)
        }
    }

    /// Двусторонняя реактивная синхронизация `inline @token ↔ pendingMentions` (`AC-3`).
    private func syncMentionsWithPromptText(
        promptText: String,
        caretUTF16Offset: Int?
    ) {
        let standaloneMatches = AtMentionTokens.extractStandaloneMentions(in: promptText)

        // 1. Если пользователь стёр или изменил токен меншена, удаляем его из очереди
        pendingMentions.removeAll { mention in
            !standaloneMatches.contains { match in
                match.query.caseInsensitiveCompare(mention.insertionToken) == .orderedSame
            }
        }

        // 2. Если пользователь вручную впечатал точный завершённый `@<token>`, синхронизируем чип в очередь
        for match in standaloneMatches {
            guard let candidate = catalogSnapshot.findCandidate(matchingExactToken: match.query) else {
                continue
            }
            let isCompleted: Bool
            if match.tokenRange.upperBound < promptText.endIndex {
                let nextChar = promptText[match.tokenRange.upperBound]
                isCompleted = nextChar.isWhitespace || nextChar.isNewline
            } else if let caret = caretUTF16Offset {
                let matchEndUTF16 = match.tokenRange.upperBound.utf16Offset(in: promptText)
                let matchStartUTF16 = match.atUTF16Location
                isCompleted = (caret < matchStartUTF16 || caret > matchEndUTF16)
            } else {
                isCompleted = true
            }

            if isCompleted {
                let canonicalKey = candidate.target.canonicalTargetKey
                if !pendingMentions.contains(where: { $0.id == canonicalKey }) {
                    pendingMentions.append(AtMentionAttachment(candidate: candidate))
                }
            }
        }
    }

    private func clampSelectionIndices(promptText: String, caretUTF16Offset: Int?) {
        let slashCount = filteredSlashCommands(for: promptText, caretUTF16Offset: caretUTF16Offset).count
        if slashCount == 0 {
            selectedSlashCommandIndex = 0
        } else if selectedSlashCommandIndex >= slashCount {
            selectedSlashCommandIndex = max(0, slashCount - 1)
        }

        let atCount = atMentionPaletteItems(for: promptText, caretUTF16Offset: caretUTF16Offset).count
        if atCount == 0 {
            selectedAtMentionIndex = 0
        } else if selectedAtMentionIndex >= atCount {
            selectedAtMentionIndex = max(0, atCount - 1)
        }
    }
}
