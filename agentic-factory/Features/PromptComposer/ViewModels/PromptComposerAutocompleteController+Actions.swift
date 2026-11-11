//
//  PromptComposerAutocompleteController+Actions.swift
//  MCP Coop: Agentic Factory
//  Features/PromptComposer/ViewModels
//  Клавиатурные команды, навигация, подтверждение выбора и вставка токенов Slash и At-Mentions (AC-2, AC-3 / SRP / DRY / Zero Magic)
//

import Foundation

// MARK: - Навигация и клавиатурные команды палитр (AC-2)

extension PromptComposerAutocompleteController {
    public func moveSlashSelectionUp(promptText: String, caretUTF16Offset: Int?) {
        let count = filteredSlashCommands(for: promptText, caretUTF16Offset: caretUTF16Offset).count
        guard count > 0 else { return }
        selectedSlashCommandIndex = (selectedSlashCommandIndex - 1 + count) % count
    }

    public func moveSlashSelectionDown(promptText: String, caretUTF16Offset: Int?) {
        let count = filteredSlashCommands(for: promptText, caretUTF16Offset: caretUTF16Offset).count
        guard count > 0 else { return }
        selectedSlashCommandIndex = (selectedSlashCommandIndex + 1) % count
    }

    public func moveAtMentionSelectionUp(promptText: String, caretUTF16Offset: Int?) {
        let count = atMentionPaletteItems(for: promptText, caretUTF16Offset: caretUTF16Offset).count
        guard count > 0 else { return }
        selectedAtMentionIndex = (selectedAtMentionIndex - 1 + count) % count
    }

    public func moveAtMentionSelectionDown(promptText: String, caretUTF16Offset: Int?) {
        let count = atMentionPaletteItems(for: promptText, caretUTF16Offset: caretUTF16Offset).count
        guard count > 0 else { return }
        selectedAtMentionIndex = (selectedAtMentionIndex + 1) % count
    }

    public func moveAutocompleteSelectionUp(promptText: String, caretUTF16Offset: Int?) {
        if isSlashPalettePresented(in: promptText, caretUTF16Offset: caretUTF16Offset) {
            moveSlashSelectionUp(promptText: promptText, caretUTF16Offset: caretUTF16Offset)
        } else if isAtMentionPalettePresented(in: promptText, caretUTF16Offset: caretUTF16Offset) {
            moveAtMentionSelectionUp(promptText: promptText, caretUTF16Offset: caretUTF16Offset)
        }
    }

    public func moveAutocompleteSelectionDown(promptText: String, caretUTF16Offset: Int?) {
        if isSlashPalettePresented(in: promptText, caretUTF16Offset: caretUTF16Offset) {
            moveSlashSelectionDown(promptText: promptText, caretUTF16Offset: caretUTF16Offset)
        } else if isAtMentionPalettePresented(in: promptText, caretUTF16Offset: caretUTF16Offset) {
            moveAtMentionSelectionDown(promptText: promptText, caretUTF16Offset: caretUTF16Offset)
        }
    }

    public func dismissSlashPalette(promptText: String, caretUTF16Offset: Int?) {
        if let match = activeSlashMatch(in: promptText, caretUTF16Offset: caretUTF16Offset) {
            dismissedSlashState = DismissedSlashState(
                slashUTF16Location: match.slashUTF16Location,
                query: match.query
            )
        }
    }

    /// Обрабатывает нажатие Esc для `@`-меншенов: если выбрана категория — возвращает в корень без закрытия; если в корне — скрывает палитру (`AC-2`).
    public func handleAtMentionEscape(promptText: String, caretUTF16Offset: Int?) {
        if selectedAtMentionCategory != nil {
            selectedAtMentionCategory = nil
            selectedAtMentionIndex = 0
            return
        }
        if let match = activeAtMentionMatch(in: promptText, caretUTF16Offset: caretUTF16Offset) {
            dismissedAtMentionState = DismissedAtMentionState(
                atUTF16Location: match.atUTF16Location,
                query: match.query,
                category: nil
            )
        }
    }

    public func dismissAutocompletePalette(promptText: String, caretUTF16Offset: Int?) {
        if isSlashPalettePresented(in: promptText, caretUTF16Offset: caretUTF16Offset) {
            dismissSlashPalette(promptText: promptText, caretUTF16Offset: caretUTF16Offset)
        } else if isAtMentionPalettePresented(in: promptText, caretUTF16Offset: caretUTF16Offset) {
            handleAtMentionEscape(promptText: promptText, caretUTF16Offset: caretUTF16Offset)
        }
    }

    public func selectAtMentionCategory(_ category: AtMentionCategoryKind) {
        selectedAtMentionCategory = category
        selectedAtMentionIndex = 0
    }

    public func stepBackAtMentionCategory() {
        selectedAtMentionCategory = nil
        selectedAtMentionIndex = 0
    }

    // MARK: - Подтверждение выбора элементов (AC-2, AC-3)

    /// Подтверждает выбор активного элемента в открытой палитре (`Return` / `Tab`).
    @discardableResult
    public func confirmAutocompleteSelection(
        promptText: inout String,
        caretUTF16Offset: inout Int?
    ) -> Bool {
        if isSlashPalettePresented(in: promptText, caretUTF16Offset: caretUTF16Offset) {
            let commands = filteredSlashCommands(for: promptText, caretUTF16Offset: caretUTF16Offset)
            guard commands.indices.contains(selectedSlashCommandIndex) else {
                return false
            }
            selectSlashCommand(
                commands[selectedSlashCommandIndex],
                in: &promptText,
                caretUTF16Offset: &caretUTF16Offset
            )
            return true
        }

        if isAtMentionPalettePresented(in: promptText, caretUTF16Offset: caretUTF16Offset) {
            let items = atMentionPaletteItems(for: promptText, caretUTF16Offset: caretUTF16Offset)
            guard items.indices.contains(selectedAtMentionIndex) else {
                return false
            }
            switch items[selectedAtMentionIndex] {
            case let .category(category, _):
                selectAtMentionCategory(category)
                return true
            case let .candidate(candidate):
                selectAtMentionCandidate(
                    candidate,
                    in: &promptText,
                    caretUTF16Offset: &caretUTF16Offset
                )
                return true
            }
        }

        return false
    }

    // MARK: - Вставка Slash-команд и @-кандидатов (AC-3)

    /// Подставляет команду на место активного `/запроса` с пробелом и переносит каретку.
    public func selectSlashCommand(
        _ command: SlashCommandDescriptor,
        in promptText: inout String,
        caretUTF16Offset: inout Int?
    ) {
        let match = activeSlashMatch(in: promptText, caretUTF16Offset: caretUTF16Offset)
        if let match {
            let hasTrailingSpaceAlready = match.tokenRange.upperBound < promptText.endIndex
                && promptText[match.tokenRange.upperBound] == SlashCommandTokens.spaceCharacter
            let replacement = hasTrailingSpaceAlready
                ? command.displayCommand
                : "\(command.displayCommand)\(SlashCommandTokens.spaceSeparator)"

            var updatedPrompt = promptText
            updatedPrompt.replaceSubrange(match.tokenRange, with: replacement)

            let targetCaretOffset = hasTrailingSpaceAlready
                ? match.slashUTF16Location + replacement.utf16.count + SlashCommandTokens.spaceSeparator.utf16.count
                : match.slashUTF16Location + replacement.utf16.count

            dismissedSlashState = nil
            selectedSlashCommandIndex = 0
            promptText = updatedPrompt
            caretUTF16Offset = targetCaretOffset
        } else {
            let fallbackText = "\(command.displayCommand)\(SlashCommandTokens.spaceSeparator)"
            dismissedSlashState = nil
            selectedSlashCommandIndex = 0
            promptText = fallbackText
            caretUTF16Offset = fallbackText.utf16.count
        }
    }

    /// Подставляет меншен на место активного `@запроса` с пробелом, ставит каретку сразу за пробелом и добавляет чип (`AC-3`).
    public func selectAtMentionCandidate(
        _ candidate: AtMentionCandidateDescriptor,
        in promptText: inout String,
        caretUTF16Offset: inout Int?
    ) {
        let match = activeAtMentionMatch(in: promptText, caretUTF16Offset: caretUTF16Offset)
        let tokenToInsert = candidate.displayTokenWithAt

        if let match {
            let hasTrailingSpaceAlready = match.tokenRange.upperBound < promptText.endIndex
                && promptText[match.tokenRange.upperBound] == " "
            let replacement = hasTrailingSpaceAlready
                ? tokenToInsert
                : "\(tokenToInsert) "

            var updatedPrompt = promptText
            updatedPrompt.replaceSubrange(match.tokenRange, with: replacement)

            let targetCaretOffset = hasTrailingSpaceAlready
                ? match.atUTF16Location + replacement.utf16.count + 1
                : match.atUTF16Location + replacement.utf16.count

            promptText = updatedPrompt
            caretUTF16Offset = targetCaretOffset
        } else {
            let fallbackText = "\(tokenToInsert) "
            promptText = fallbackText
            caretUTF16Offset = fallbackText.utf16.count
        }

        let attachment = AtMentionAttachment(candidate: candidate)
        if !pendingMentions.contains(where: { $0.id == attachment.id }) {
            pendingMentions.append(attachment)
        }

        selectedAtMentionCategory = nil
        selectedAtMentionIndex = 0
        dismissedAtMentionState = nil
    }

    /// Удаляет чип меншена через «×» и аккуратно вырезает соответствующий `@токен` из текста промпта (`AC-3`).
    public func removePendingMention(
        id: String,
        in promptText: inout String,
        caretUTF16Offset: inout Int?
    ) {
        guard let index = pendingMentions.firstIndex(where: { $0.id == id }) else {
            return
        }
        let removed = pendingMentions.remove(at: index)

        let matches = AtMentionTokens.extractStandaloneMentions(in: promptText)
        if let targetMatch = matches.first(where: { $0.query.caseInsensitiveCompare(removed.insertionToken) == .orderedSame }) {
            let start = targetMatch.tokenRange.lowerBound
            let end = targetMatch.tokenRange.upperBound

            var deleteRange = targetMatch.tokenRange
            if end < promptText.endIndex && (promptText[end] == " " || promptText[end] == "\t") {
                deleteRange = start..<promptText.index(after: end)
            } else if start > promptText.startIndex {
                let before = promptText.index(before: start)
                if promptText[before] == " " || promptText[before] == "\t" {
                    deleteRange = before..<end
                }
            }

            let startUTF16 = deleteRange.lowerBound.utf16Offset(in: promptText)
            let deletedUTF16Count = deleteRange.upperBound.utf16Offset(in: promptText) - startUTF16

            promptText.removeSubrange(deleteRange)

            if let currentCaret = caretUTF16Offset {
                if currentCaret > startUTF16 {
                    caretUTF16Offset = max(startUTF16, currentCaret - deletedUTF16Count)
                }
                caretUTF16Offset = min(caretUTF16Offset ?? 0, promptText.utf16.count)
            }
        }
    }

    public func restorePendingMentions(_ mentions: [AtMentionAttachment]) {
        self.pendingMentions = mentions
    }

    public func clearPendingMentions() {
        self.pendingMentions.removeAll()
    }
}
