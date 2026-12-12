// ABOUTME: PresentationState/SettingsStore+KeyboardShortcuts.swift
// ROLE: Реактивные мутации пользовательских горячих клавиш в SettingsStore с откатом при ошибке сохранения.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine*; только чистые операции над KeyboardShortcutConfiguration и SettingsActionPort.
// CONTEXT: Изолирует логику управления шорткатами от основного SettingsStore.swift по принципу SRP.

package import Domain
import Foundation

package extension SettingsStore {
    /// Добавляет новое сочетание клавиш к команде (с валидацией и защитой от дубля).
    func addKeyboardShortcut(
        _ chord: KeyboardShortcutChord,
        for command: AppShortcutCommandID
    ) async {
        guard chord.validate() == nil else { return }
        let updated = keyboardShortcuts.adding(chord, to: command)
        await applyKeyboardShortcutsUpdate(updated)
    }

    /// Переназначает существующее сочетание команды по индексу.
    func replaceKeyboardShortcut(
        at index: Int,
        with chord: KeyboardShortcutChord,
        for command: AppShortcutCommandID
    ) async {
        guard chord.validate() == nil else { return }
        let updated = keyboardShortcuts.replacing(at: index, with: chord, for: command)
        await applyKeyboardShortcutsUpdate(updated)
    }

    /// Удаляет сочетание клавиш команды по индексу.
    func removeKeyboardShortcut(
        at index: Int,
        for command: AppShortcutCommandID
    ) async {
        let updated = keyboardShortcuts.removing(at: index, for: command)
        await applyKeyboardShortcutsUpdate(updated)
    }

    /// Сбрасывает сочетания конкретной команды к значениям по умолчанию.
    func resetKeyboardShortcut(for command: AppShortcutCommandID) async {
        let updated = keyboardShortcuts.resetting(command)
        await applyKeyboardShortcutsUpdate(updated)
    }

    /// Сбрасывает все пользовательские переопределения горячих клавиш.
    func resetAllKeyboardShortcuts() async {
        let updated = keyboardShortcuts.resettingAll()
        await applyKeyboardShortcutsUpdate(updated)
    }

    private func applyKeyboardShortcutsUpdate(_ updated: KeyboardShortcutConfiguration) async {
        guard keyboardShortcuts != updated else { return }
        let previous = keyboardShortcuts
        keyboardShortcuts = updated
        await persistOrRollback(restore: { self.keyboardShortcuts = previous }) {
            try await self.port.saveKeyboardShortcuts(updated)
        }
    }
}
