// ABOUTME: EngineSandboxTests/AppProfileStoreShortcutsTests.swift
// ROLE: Модульный тест персистентности и сброса KeyboardShortcutConfiguration в AppProfileStore поверх изолированного UserDefaults.
// BOUNDARIES: Изолированный suiteName UserDefaults; без UI и побочных эффектов на стандартные настройки пользователя.
// CONTEXT: Верифицирует сохранность и сброс пользовательских горячих клавиш в EngineSandbox.AppProfileStore.

import Domain
import EngineSandbox
import Foundation
import Testing

@Suite("AppProfileStore Keyboard Shortcuts Persistence")
struct AppProfileStoreShortcutsTests {
    @Test
    func `AppProfileStore сохраняет и сбрасывает пользовательские keyboardShortcuts`() throws {
        let suiteName = "app.profile.shortcuts.test.\(UUID().uuidString)"
        let isolatedDefaults = try #require(UserDefaults(suiteName: suiteName))
        defer { isolatedDefaults.removePersistentDomain(forName: suiteName) }

        let store = AppProfileStore(userDefaults: isolatedDefaults)
        #expect(store.keyboardShortcuts == .defaultValue)

        let custom = KeyboardShortcutConfiguration.defaultValue.replacing(
            at: 0,
            with: KeyboardShortcutChord(key: "k", modifiers: [.option, .command]),
            for: .newConversation
        )
        store.keyboardShortcuts = custom

        let reloaded = AppProfileStore(userDefaults: isolatedDefaults)
        #expect(reloaded.keyboardShortcuts == custom)

        reloaded.resetToDefaults()
        #expect(reloaded.keyboardShortcuts == .defaultValue)
    }
}
