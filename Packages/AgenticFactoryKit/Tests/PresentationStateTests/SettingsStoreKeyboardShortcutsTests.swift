// ABOUTME: PresentationStateTests/SettingsStoreKeyboardShortcutsTests.swift
// ROLE: Модульные тесты реактивных мутаций горячих клавиш в SettingsStore и отката при ошибке SettingsActionPort.
// BOUNDARIES: Pure Foundation/Domain/PresentationState; без SwiftUI, AppKit и реального UserDefaults.
// CONTEXT: Верифицирует UDF-поток сохранения, валидации и rollback для KeyboardShortcutConfiguration в SettingsStore.

import Domain
import Foundation
import PresentationState
import Testing

@Suite("SettingsStore Keyboard Shortcuts")
@MainActor
struct SettingsStoreKeyboardShortcutsTests {
    private enum StubSaveError: Error {
        case writeFailed
    }

    @Test
    func `Мутации шорткатов сохраняются через порт и отклоняют невалидные сочетания`() async {
        var persistedConfigurations: [KeyboardShortcutConfiguration] = []
        let port = SettingsActionPort(
            saveKeyboardShortcuts: { config in
                persistedConfigurations.append(config)
            }
        )
        let store = SettingsStore(port: port)

        // Невалидное системное сочетание игнорируется
        let reserved = KeyboardShortcutChord(key: "q", modifiers: [.command])
        await store.addKeyboardShortcut(reserved, for: .newConversation)
        #expect(persistedConfigurations.isEmpty)

        // Валидное добавление сохраняется
        let custom = KeyboardShortcutChord(key: "k", modifiers: [.option, .command])
        await store.addKeyboardShortcut(custom, for: .newConversation)
        #expect(store.keyboardShortcuts.chords(for: .newConversation).contains(custom))
        #expect(persistedConfigurations.count == 1)

        // Замена и удаление
        let replacement = KeyboardShortcutChord(key: "j", modifiers: [.option, .command])
        await store.replaceKeyboardShortcut(at: 1, with: replacement, for: .newConversation)
        #expect(store.keyboardShortcuts.chords(for: .newConversation).contains(replacement))

        await store.removeKeyboardShortcut(at: 1, for: .newConversation)
        #expect(store.keyboardShortcuts.chords(for: .newConversation).count == 1)

        // Сброс
        await store.replaceKeyboardShortcut(at: 0, with: custom, for: .focusSearch)
        #expect(store.keyboardShortcuts.isCustomized(.focusSearch))
        await store.resetKeyboardShortcut(for: .focusSearch)
        #expect(!store.keyboardShortcuts.isCustomized(.focusSearch))
    }

    @Test
    func `Ошибка SettingsActionPort откатывает keyboardShortcuts и публикует lastErrorMessage`() async {
        let port = SettingsActionPort(
            saveKeyboardShortcuts: { _ in
                throw StubSaveError.writeFailed
            }
        )
        let store = SettingsStore(port: port)
        let custom = KeyboardShortcutChord(key: "k", modifiers: [.option, .command])

        await store.replaceKeyboardShortcut(at: 0, with: custom, for: .newConversation)

        #expect(store.keyboardShortcuts == .defaultValue)
        #expect(store.lastErrorMessage != nil)
    }
}
