// ABOUTME: DomainTests/KeyboardShortcutConfigurationTests.swift
// ROLE: Модульные тесты доменной модели горячих клавиш: дефолты, валидация, конфликты, дедупликация и Codable round-trip.
// BOUNDARIES: Запрещены системные вызовы, UI-фреймворки и зависимости соседних таргетов.
// CONTEXT: Тестовый сьют DomainTests для SSOT-конфигурации KeyboardShortcutConfiguration.

import Domain
import Foundation
import Testing

@Suite("Keyboard Shortcut Configuration")
struct KeyboardShortcutConfigurationTests {
    @Test
    func `Дефолтные сочетания для всех 5 команд валидны и не конфликтуют между собой`() {
        let config = KeyboardShortcutConfiguration.defaultValue
        #expect(!config.hasAnyOverrides)
        #expect(config.primaryChord(for: .newConversation) == KeyboardShortcutChord(key: "n", modifiers: [.command]))
        #expect(config.primaryChord(for: .newProject) == KeyboardShortcutChord(key: "n", modifiers: [.shift, .command]))
        #expect(config.primaryChord(for: .focusSearch) == KeyboardShortcutChord(key: "f", modifiers: [.command]))
        #expect(config.primaryChord(for: .togglePinSession) == KeyboardShortcutChord(
            key: "p",
            modifiers: [.option, .command]
        ))
        #expect(config.primaryChord(for: .toggleArchiveSession) == KeyboardShortcutChord(
            key: "a",
            modifiers: [.option, .command]
        ))

        for command in AppShortcutCommandID.allCases {
            for chord in config.chords(for: command) {
                #expect(chord.validate() == nil)
                #expect(config.conflictingCommands(for: chord, excluding: command).isEmpty)
            }
        }
    }

    @Test
    func `Валидация отклоняет клавиши без модификатора и системные сочетания macOS`() {
        let bareKey = KeyboardShortcutChord(key: "n", modifiers: [])
        #expect(bareKey.validate() == .missingModifier)

        let shiftOnly = KeyboardShortcutChord(key: "n", modifiers: [.shift])
        #expect(shiftOnly.validate() == .missingModifier)

        let quitShortcut = KeyboardShortcutChord(key: "q", modifiers: [.command])
        #expect(quitShortcut.validate() == .reservedSystemShortcut)

        let copyShortcut = KeyboardShortcutChord(key: "c", modifiers: [.command])
        #expect(copyShortcut.validate() == .reservedSystemShortcut)

        let redoShortcut = KeyboardShortcutChord(key: "z", modifiers: [.shift, .command])
        #expect(redoShortcut.validate() == .reservedSystemShortcut)

        let customValid = KeyboardShortcutChord(key: "k", modifiers: [.option, .command])
        #expect(customValid.validate() == nil)
        #expect(customValid.formattedDisplay == "⌥ + ⌘ + K")

        let spaceChord = KeyboardShortcutChord(key: KeyboardShortcutSpecialKey.space.rawValue, modifiers: [.command])
        #expect(spaceChord.displayKeySymbol == "␣")
        #expect(AppShortcutCommandID.togglePinSession.requiresSelectedSession)
        #expect(AppShortcutCommandID.toggleArchiveSession.requiresSelectedSession)
        #expect(!AppShortcutCommandID.newConversation.requiresSelectedSession)
    }

    @Test
    func `Добавление, замена, удаление, конфликты и сброс работают детерминированно`() throws {
        var config = KeyboardShortcutConfiguration.defaultValue
        let extra = KeyboardShortcutChord(key: "l", modifiers: [.shift, .command])
        let third = KeyboardShortcutChord(key: "o", modifiers: [.shift, .command])
        let fourth = KeyboardShortcutChord(key: "k", modifiers: [.shift, .command])

        // Добавление и защита от дубля / лимита
        config = config.adding(extra, to: .newConversation)
        config = config.adding(extra, to: .newConversation)
        #expect(config.chords(for: .newConversation).count == 2)
        #expect(config.secondaryChords(for: .newConversation) == [extra])

        config = config.adding(third, to: .newConversation)
        config = config.adding(fourth, to: .newConversation)
        #expect(config.chords(for: .newConversation).count == KeyboardShortcutConfiguration.maxChordsPerCommand)

        // Обнаружение конфликта с другой командой
        let conflicting = KeyboardShortcutChord(key: "f", modifiers: [.command])
        config = config.replacing(at: 0, with: conflicting, for: .newConversation)
        #expect(config.conflictingCommands(for: conflicting, excluding: .newConversation) == [.focusSearch])

        // Явное удаление всех сочетаний сохраняет пустой массив
        config = config.removing(at: 0, for: .focusSearch)
        #expect(config.chords(for: .focusSearch).isEmpty)
        #expect(config.primaryChord(for: .focusSearch) == nil)
        #expect(config.isCustomized(.focusSearch))

        // Codable round-trip
        let data = try JSONEncoder().encode(config)
        let decoded = try JSONDecoder().decode(KeyboardShortcutConfiguration.self, from: data)
        #expect(decoded == config)

        // Локальный и глобальный сброс
        config = config.resetting(.focusSearch)
        #expect(!config.isCustomized(.focusSearch))
        #expect(config.hasAnyOverrides)

        config = config.resettingAll()
        #expect(!config.hasAnyOverrides)
    }
}
