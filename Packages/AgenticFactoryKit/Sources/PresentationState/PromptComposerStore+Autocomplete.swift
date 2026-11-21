// ABOUTME: PresentationState/PromptComposerStore+Autocomplete.swift
// ROLE: Стейт-машина автодополнения / и @, клавиатурной навигации, каскадного подменю и ранжирования кандидатов.
// BOUNDARIES: Чистый @MainActor-слой поверх Domain без импортов SwiftUI, AppKit или Engine*.
// CONTEXT: Расширение PromptComposerStore (PresentationState) для гибридного меню/подменю и работы по реальной каретке.

package import Domain
import Foundation

private enum AutocompleteNavigationTokens {
    static let maxPriorityRootItems = 5
    static let slashSignaturePrefix = "slash:"
    static let atSignaturePrefix = "at:"
    static let separator = ":"
    static let exactMatchRank = 0
    static let prefixMatchRank = 1
    static let boundaryMatchRank = 2
    static let substringMatchRank = 3
    static let noMatchRank = 99
    static let boundaryDelimiters = CharacterSet(charactersIn: "/._:-# ")
}

package extension PromptComposerStore {
    /// Признак видимости всплывающей палитры автодополнения `/` или `@`.
    var isAutocompletePaletteVisible: Bool {
        activeSlashMatch != nil || activeAtMentionMatch != nil
    }

    /// Признак пустого запроса `@` (режим гибридного меню категорий + приоритетных элементов).
    var isAtMentionQueryEmpty: Bool {
        activeAtMentionMatch?.query.trimmedNonEmpty == nil
    }

    /// Только реально доступные в текущем каталоге категории `@` (скрывает пустые контуры в `Scratch` и при отключённом
    /// графе).
    var availableAtMentionCategories: [AtMentionCategoryKind] {
        let present = Set(atMentionCatalog.map(\.category))
        return AtMentionCategoryKind.allCases.filter { present.contains($0) }
    }

    /// Приоритетные элементы текущей сессии (изменённые файлы и свежие артефакты) для корневого `@`-меню.
    var priorityAtMentionCandidates: [AtMentionCandidateDescriptor] {
        guard activeAtMentionMatch != nil, isAtMentionQueryEmpty else { return [] }
        return Array(
            atMentionCatalog
                .filter(\.isPrioritySessionItem)
                .prefix(AutocompleteNavigationTokens.maxPriorityRootItems)
        )
    }

    /// Кандидаты открытого каскадного подменю для выбранной категории `@`.
    var submenuAtMentionCandidates: [AtMentionCandidateDescriptor] {
        guard let openSubmenuCategory, activeAtMentionMatch != nil, isAtMentionQueryEmpty else {
            return []
        }
        let matching = atMentionCatalog.filter { $0.category == openSubmenuCategory }
        let sorted = matching.sorted(by: compareAtMentionPriority)
        return Array(sorted.prefix(AtMentionTokens.maxFuzzyResults))
    }

    /// Общее число интерактивных строк в основном окне палитры.
    var primaryAutocompleteItemCount: Int {
        if activeSlashMatch != nil {
            return filteredSlashCommands.count
        }
        if activeAtMentionMatch != nil {
            if isAtMentionQueryEmpty {
                return availableAtMentionCategories.count + priorityAtMentionCandidates.count
            }
            return filteredAtMentions.count
        }
        return 0
    }

    /// Обновляет позицию UTF-16 каретки при перемещении курсора и пересчитывает активный триггер.
    func updateCursorUTF16Offset(_ offset: Int) {
        let clamped = min(max(0, offset), draftText.utf16.count)
        guard cursorUTF16Offset != clamped else { return }
        cursorUTF16Offset = clamped
        recomputeAutocompleteMatches()
    }

    // MARK: - Клавиатурная навигация (`↑`, `↓`, `→`, `←`, `Tab`, `Return`, `Esc`)

    func moveAutocompleteSelectionUp() {
        if openSubmenuCategory != nil {
            let count = submenuAtMentionCandidates.count
            guard count > 0 else { return }
            highlightedSubmenuIndex = (highlightedSubmenuIndex - 1 + count) % count
            keyboardScrollNonce &+= 1
            return
        }
        let count = primaryAutocompleteItemCount
        guard count > 0 else { return }
        highlightedPrimaryIndex = (highlightedPrimaryIndex - 1 + count) % count
        keyboardScrollNonce &+= 1
    }

    func moveAutocompleteSelectionDown() {
        if openSubmenuCategory != nil {
            let count = submenuAtMentionCandidates.count
            guard count > 0 else { return }
            highlightedSubmenuIndex = (highlightedSubmenuIndex + 1) % count
            keyboardScrollNonce &+= 1
            return
        }
        let count = primaryAutocompleteItemCount
        guard count > 0 else { return }
        highlightedPrimaryIndex = (highlightedPrimaryIndex + 1) % count
        keyboardScrollNonce &+= 1
    }

    /// Открывает каскадное подменю (`→`), если активен пустой `@` и выделена строка категории.
    @discardableResult
    func openAutocompleteSubmenu() -> Bool {
        guard activeAtMentionMatch != nil, isAtMentionQueryEmpty else { return false }
        let categories = availableAtMentionCategories
        guard categories.indices.contains(highlightedPrimaryIndex) else { return false }
        openSubmenuCategory = categories[highlightedPrimaryIndex]
        highlightedSubmenuIndex = 0
        return true
    }

    /// Закрывает открытое каскадное подменю (`←` или первый `Esc`), возвращая фокус в основное меню.
    @discardableResult
    func closeAutocompleteSubmenu() -> Bool {
        guard openSubmenuCategory != nil else { return false }
        openSubmenuCategory = nil
        highlightedSubmenuIndex = 0
        return true
    }

    /// Подтверждает выделенный элемент (`Tab` / `Return`) либо раскрывает выделенную категорию в подменю.
    @discardableResult
    func confirmAutocompleteSelection() -> Bool {
        if activeSlashMatch != nil {
            guard filteredSlashCommands.indices.contains(highlightedPrimaryIndex) else { return false }
            applySlashCandidate(filteredSlashCommands[highlightedPrimaryIndex])
            return true
        }

        guard activeAtMentionMatch != nil else { return false }

        if openSubmenuCategory != nil {
            let items = submenuAtMentionCandidates
            guard items.indices.contains(highlightedSubmenuIndex) else { return false }
            applyAtMentionCandidate(items[highlightedSubmenuIndex])
            return true
        }

        if isAtMentionQueryEmpty {
            let categories = availableAtMentionCategories
            if categories.indices.contains(highlightedPrimaryIndex) {
                return openAutocompleteSubmenu()
            }
            let priorityIndex = highlightedPrimaryIndex - categories.count
            let priorityItems = priorityAtMentionCandidates
            guard priorityItems.indices.contains(priorityIndex) else { return false }
            applyAtMentionCandidate(priorityItems[priorityIndex])
            return true
        }

        guard filteredAtMentions.indices.contains(highlightedPrimaryIndex) else { return false }
        applyAtMentionCandidate(filteredAtMentions[highlightedPrimaryIndex])
        return true
    }

    /// Закрывает сначала подменю, а при повторном вызове — всю палитру с подавлением текущего триггера (`Esc`).
    func dismissAutocompletePalette() {
        if closeAutocompleteSubmenu() {
            return
        }
        dismissedTriggerSignature = currentTriggerSignature()
        clearAutocompleteState()
    }

    /// Синхронизирует наведение/клик мышью по строке категории с открытием подменю.
    func selectSubmenuCategory(_ category: AtMentionCategoryKind?) {
        guard activeAtMentionMatch != nil, isAtMentionQueryEmpty else {
            openSubmenuCategory = nil
            return
        }
        if let category, let index = availableAtMentionCategories.firstIndex(of: category) {
            highlightedPrimaryIndex = index
            if openSubmenuCategory != category {
                openSubmenuCategory = category
                highlightedSubmenuIndex = 0
            }
        } else {
            openSubmenuCategory = nil
            highlightedSubmenuIndex = 0
        }
    }

    func highlightPrimaryIndex(_ index: Int) {
        let count = primaryAutocompleteItemCount
        guard count > 0 else { return }
        highlightedPrimaryIndex = min(max(0, index), count - 1)
        if isAtMentionQueryEmpty, highlightedPrimaryIndex >= availableAtMentionCategories.count {
            openSubmenuCategory = nil
            highlightedSubmenuIndex = 0
        }
    }

    func highlightSubmenuIndex(_ index: Int) {
        let count = submenuAtMentionCandidates.count
        guard count > 0 else { return }
        highlightedSubmenuIndex = min(max(0, index), count - 1)
    }

    // MARK: - Внутренний пересчёт и ранжирование (`ComposerTriggerScanner`)

    internal func recomputeAutocompleteMatches() {
        if let slashTrigger = ComposerTriggerScanner.activeMatch(
            in: draftText,
            caretUTF16Offset: cursorUTF16Offset,
            triggerCharacter: SlashCommandTokens.leadingSlashCharacter,
            isValidQueryCharacter: SlashCommandTokens.isValidAutocompleteQueryCharacter
        ) {
            applySlashAutocompleteMatch(slashTrigger)
            return
        }

        if let mentionTrigger = ComposerTriggerScanner.activeMatch(
            in: draftText,
            caretUTF16Offset: cursorUTF16Offset,
            triggerCharacter: AtMentionTokens.leadingAtCharacter,
            isValidQueryCharacter: AtMentionTokens.isValidAutocompleteQueryCharacter
        ) {
            applyAtMentionAutocompleteMatch(mentionTrigger)
            return
        }

        dismissedTriggerSignature = nil
        clearAutocompleteState()
    }

    private func applySlashAutocompleteMatch(_ slashTrigger: ActiveComposerTriggerMatch) {
        let signature = makeTriggerSignature(
            prefix: AutocompleteNavigationTokens.slashSignaturePrefix,
            location: slashTrigger.triggerUTF16Location,
            query: slashTrigger.query
        )
        if dismissedTriggerSignature == signature {
            clearAutocompleteState()
            return
        }
        dismissedTriggerSignature = nil
        let match = ActiveSlashAutocompleteMatch(
            tokenRange: slashTrigger.tokenRange,
            query: slashTrigger.query,
            slashUTF16Location: slashTrigger.triggerUTF16Location
        )
        activeSlashMatch = match
        activeAtMentionMatch = nil
        filteredSlashCommands = filterSlashCatalog(query: match.query)
        filteredAtMentions = []
        openSubmenuCategory = nil
        highlightedSubmenuIndex = 0
        clampHighlightedPrimaryIndex()
    }

    private func applyAtMentionAutocompleteMatch(_ mentionTrigger: ActiveComposerTriggerMatch) {
        let signature = makeTriggerSignature(
            prefix: AutocompleteNavigationTokens.atSignaturePrefix,
            location: mentionTrigger.triggerUTF16Location,
            query: mentionTrigger.query
        )
        if dismissedTriggerSignature == signature {
            clearAutocompleteState()
            return
        }
        dismissedTriggerSignature = nil
        let match = ActiveAtMentionAutocompleteMatch(
            tokenRange: mentionTrigger.tokenRange,
            query: mentionTrigger.query,
            atUTF16Location: mentionTrigger.triggerUTF16Location
        )
        activeAtMentionMatch = match
        activeSlashMatch = nil
        filteredSlashCommands = []
        filteredAtMentions = filterAtMentionCatalog(query: match.query)
        if match.query.trimmedNonEmpty != nil {
            openSubmenuCategory = nil
            highlightedSubmenuIndex = 0
        } else if let open = openSubmenuCategory, !availableAtMentionCategories.contains(open) {
            openSubmenuCategory = nil
            highlightedSubmenuIndex = 0
        }
        clampHighlightedPrimaryIndex()
    }

    internal func clearAutocompleteState() {
        activeSlashMatch = nil
        activeAtMentionMatch = nil
        filteredSlashCommands = []
        filteredAtMentions = []
        highlightedPrimaryIndex = 0
        openSubmenuCategory = nil
        highlightedSubmenuIndex = 0
    }

    private func clampHighlightedPrimaryIndex() {
        let count = primaryAutocompleteItemCount
        if count == 0 {
            highlightedPrimaryIndex = 0
        } else if highlightedPrimaryIndex >= count {
            highlightedPrimaryIndex = 0
        }
    }

    private func currentTriggerSignature() -> String? {
        if let match = activeSlashMatch {
            return makeTriggerSignature(
                prefix: AutocompleteNavigationTokens.slashSignaturePrefix,
                location: match.slashUTF16Location,
                query: match.query
            )
        }
        if let match = activeAtMentionMatch {
            return makeTriggerSignature(
                prefix: AutocompleteNavigationTokens.atSignaturePrefix,
                location: match.atUTF16Location,
                query: match.query
            )
        }
        return nil
    }

    private func makeTriggerSignature(prefix: String, location: Int, query: String) -> String {
        prefix + String(location) + AutocompleteNavigationTokens.separator + query
    }

    private func filterSlashCatalog(query: String) -> [SlashCommandDescriptor] {
        guard let needle = query.trimmedNonEmpty else {
            return slashCatalog
        }
        return slashCatalog.filter { descriptor in
            descriptor.slug.localizedStandardContains(needle)
                || descriptor.title.localizedStandardContains(needle)
        }
    }

    private func filterAtMentionCatalog(query: String) -> [AtMentionCandidateDescriptor] {
        guard let needle = query.trimmedNonEmpty else {
            return Array(
                atMentionCatalog
                    .sorted(by: compareAtMentionPriority)
                    .prefix(AtMentionTokens.maxFuzzyResults)
            )
        }

        let lowerNeedle = needle.lowercased()
        let ranked: [(candidate: AtMentionCandidateDescriptor, rank: Int)] = atMentionCatalog.compactMap { candidate in
            let rank = fuzzyMatchRank(for: candidate, lowerNeedle: lowerNeedle)
            guard rank < AutocompleteNavigationTokens.noMatchRank else { return nil }
            return (candidate, rank)
        }

        let sorted = ranked.sorted { lhs, rhs in
            if lhs.rank != rhs.rank {
                return lhs.rank < rhs.rank
            }
            return compareAtMentionPriority(lhs.candidate, rhs.candidate)
        }
        return Array(sorted.prefix(AtMentionTokens.maxFuzzyResults).map(\.candidate))
    }

    private func compareAtMentionPriority(
        _ lhs: AtMentionCandidateDescriptor,
        _ rhs: AtMentionCandidateDescriptor
    ) -> Bool {
        if lhs.isPrioritySessionItem != rhs.isPrioritySessionItem {
            return lhs.isPrioritySessionItem && !rhs.isPrioritySessionItem
        }
        return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
    }

    private func fuzzyMatchRank(for candidate: AtMentionCandidateDescriptor, lowerNeedle: String) -> Int {
        let lowerTitle = candidate.title.lowercased()
        let lowerToken = candidate.insertionToken.lowercased()
        if lowerTitle == lowerNeedle || lowerToken == lowerNeedle {
            return AutocompleteNavigationTokens.exactMatchRank
        }
        if lowerTitle.hasPrefix(lowerNeedle) || lowerToken.hasPrefix(lowerNeedle) {
            return AutocompleteNavigationTokens.prefixMatchRank
        }
        let segments = lowerToken.components(separatedBy: AutocompleteNavigationTokens.boundaryDelimiters)
        if segments.contains(where: { $0.hasPrefix(lowerNeedle) }) {
            return AutocompleteNavigationTokens.boundaryMatchRank
        }
        if lowerTitle.contains(lowerNeedle)
            || lowerToken.contains(lowerNeedle)
            || (candidate.subtitle?.lowercased().contains(lowerNeedle) == true) {
            return AutocompleteNavigationTokens.substringMatchRank
        }
        return AutocompleteNavigationTokens.noMatchRank
    }
}
