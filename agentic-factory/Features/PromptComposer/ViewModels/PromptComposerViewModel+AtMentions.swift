//
//  PromptComposerViewModel+AtMentions.swift
//  MCP Coop: Agentic Factory
//  Features/PromptComposer/ViewModels
//  Расширение PromptComposerViewModel для поддержки @-меншенов (At-Mentions):
//  навигация по палитре 7 контуров, выбор кандидатов, откат чекпоинтов Undo и диспетчеризация автодополнения (AC-1..AC-3, AC-8 / SRP / DRY / Zero Magic)
//

import Foundation

// MARK: - Публичный API @-меншенов и единой палитры автодополнения (AC-1..AC-3, AC-8)

extension PromptComposerViewModel {
    /// Показывает, должна ли отображаться всплывающая палитра `@`-меншенов над карточкой композера (`AC-2`).
    public var isAtMentionPalettePresented: Bool {
        autocompleteController.isAtMentionPalettePresented(
            in: promptText,
            caretUTF16Offset: caretUTF16Offset
        )
    }

    /// Список элементов плоской структуры для отображения в `AtMentionPaletteView` (категории, приоритетные элементы, кандидаты — `AC-2`).
    public var atMentionPaletteItems: [AtMentionPaletteItem] {
        autocompleteController.atMentionPaletteItems(
            for: promptText,
            caretUTF16Offset: caretUTF16Offset
        )
    }

    /// Показывает, открыта ли в данный момент любая палитра автодополнения (`/` или `@`).
    public var isAnyAutocompletePalettePresented: Bool {
        isSlashPalettePresented || isAtMentionPalettePresented
    }

    // MARK: - Навигация и выбор в палитре @-меншенов (AC-2)

    /// Перемещает курсор выбора в палитре меншенов вверх (с циклическим переходом).
    public func moveAtMentionSelectionUp() {
        autocompleteController.moveAtMentionSelectionUp(
            promptText: promptText,
            caretUTF16Offset: caretUTF16Offset
        )
        syncStateFromAutocompleteController()
    }

    /// Перемещает курсор выбора в палитре меншенов вниз (с циклическим переходом).
    public func moveAtMentionSelectionDown() {
        autocompleteController.moveAtMentionSelectionDown(
            promptText: promptText,
            caretUTF16Offset: caretUTF16Offset
        )
        syncStateFromAutocompleteController()
    }

    /// Выбирает категорию контура в палитре `@`, переключая отображение на список её кандидатов без закрытия палитры (`AC-2`).
    public func selectAtMentionCategory(_ category: AtMentionCategoryKind) {
        autocompleteController.selectAtMentionCategory(category)
        syncStateFromAutocompleteController()
    }

    /// Возвращает из режима категории в корневой список категорий палитры `@` (`AC-2`).
    public func stepBackAtMentionCategory() {
        autocompleteController.stepBackAtMentionCategory()
        syncStateFromAutocompleteController()
    }

    /// Закрывает палитру меншенов или шагает назад по категориям при нажатии Esc (`AC-2`).
    public func dismissAtMentionPalette() {
        autocompleteController.handleAtMentionEscape(
            promptText: promptText,
            caretUTF16Offset: caretUTF16Offset
        )
        syncStateFromAutocompleteController()
    }

    /// Подставляет выбранного кандидата на место активного `@запроса`, добавляет чип в очередь и переносит курсор за пробел (`AC-3`).
    public func selectAtMentionCandidate(_ candidate: AtMentionCandidateDescriptor) {
        var updatedText = promptText
        var updatedCaret = caretUTF16Offset

        autocompleteController.selectAtMentionCandidate(
            candidate,
            in: &updatedText,
            caretUTF16Offset: &updatedCaret
        )

        updateTextAndCaretPreservingPosition(
            newText: updatedText,
            newCaret: updatedCaret
        )
        syncStateFromAutocompleteController()
    }

    /// Удаляет чип меншена через «×», вырезает соответствующий `@токен` из текста и корректирует каретку (`AC-3`).
    public func removePendingMention(id: String) {
        var updatedText = promptText
        var updatedCaret = caretUTF16Offset

        autocompleteController.removePendingMention(
            id: id,
            in: &updatedText,
            caretUTF16Offset: &updatedCaret
        )

        updateTextAndCaretPreservingPosition(
            newText: updatedText,
            newCaret: updatedCaret
        )
        syncStateFromAutocompleteController()
    }

    /// Восстанавливает очередь меншенов (например, при подтверждении отката диалога к чекпоинту `Undo` — `AC-8`).
    public func restorePendingMentions(_ mentions: [AtMentionAttachment]) {
        autocompleteController.restorePendingMentions(mentions)
        syncStateFromAutocompleteController()
    }

    /// Очищает очередь меншенов в композере после отправки сообщения.
    public func clearPendingMentions() {
        autocompleteController.clearPendingMentions()
        syncStateFromAutocompleteController()
    }

    // MARK: - Единые методы диспетчеризации клавиатуры AppKit (/ и @ — 100% DRY)

    /// Перемещает курсор выбора в активной палитре автодополнения вверх.
    public func moveAutocompleteSelectionUp() {
        if isSlashPalettePresented {
            moveSlashSelectionUp()
        } else if isAtMentionPalettePresented {
            moveAtMentionSelectionUp()
        }
    }

    /// Перемещает курсор выбора в активной палитре автодополнения вниз.
    public func moveAutocompleteSelectionDown() {
        if isSlashPalettePresented {
            moveSlashSelectionDown()
        } else if isAtMentionPalettePresented {
            moveAtMentionSelectionDown()
        }
    }

    /// Подтверждает выбор активного элемента в открытой палитре (`Return` / `Tab`). Возвращает `true`, если выбор был применён.
    @discardableResult
    public func confirmAutocompleteSelection() -> Bool {
        if isSlashPalettePresented {
            return confirmSelectedSlashCommand()
        }
        if isAtMentionPalettePresented {
            let items = atMentionPaletteItems
            guard items.indices.contains(selectedAtMentionIndex) else {
                return false
            }
            switch items[selectedAtMentionIndex] {
            case let .category(category, _):
                selectAtMentionCategory(category)
                return true
            case let .candidate(candidate):
                selectAtMentionCandidate(candidate)
                return true
            }
        }
        return false
    }

    /// Скрывает активную палитру автодополнения при нажатии Esc без потери фокуса ввода.
    public func dismissAutocompletePalette() {
        if isSlashPalettePresented {
            dismissSlashPalette()
        } else if isAtMentionPalettePresented {
            dismissAtMentionPalette()
        }
    }
}
