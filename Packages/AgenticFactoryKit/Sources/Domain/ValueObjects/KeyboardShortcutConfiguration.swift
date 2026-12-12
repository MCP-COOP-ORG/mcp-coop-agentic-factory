// ABOUTME: Domain/ValueObjects/KeyboardShortcutConfiguration.swift
// ROLE: Доменная модель настраиваемых сочетаний клавиш, валидация системных ограничений и резолвер конфликтов.
// BOUNDARIES: Pure Foundation/Sendable; запрещены импорты SwiftUI, AppKit и локализованные UI-строки.
// CONTEXT: Единый SSOT-формат горячих клавиш для AppProfileStoring, SettingsStore, FeatureSettings и WorkbenchSidebarCommands.

import Foundation

// MARK: - Категории и идентификаторы команд

/// Логическая группа команд в разделе настроек горячих клавиш.
package enum AppShortcutCategory: String, Codable, CaseIterable, Sendable, Equatable, Hashable, Identifiable {
    case navigation

    package var id: String {
        rawValue
    }
}

/// Канонический реестр глобальных команд приложения, поддерживающих переназначение клавиш.
package enum AppShortcutCommandID: String, Codable, CaseIterable, Sendable, Equatable, Hashable, Identifiable {
    case newConversation
    case newProject
    case focusSearch
    case togglePinSession
    case toggleArchiveSession

    package var id: String {
        rawValue
    }

    package var category: AppShortcutCategory {
        switch self {
        case .newConversation, .newProject, .focusSearch, .togglePinSession, .toggleArchiveSession:
            .navigation
        }
    }

    package var requiresSelectedSession: Bool {
        switch self {
        case .togglePinSession, .toggleArchiveSession:
            true
        case .newConversation, .newProject, .focusSearch:
            false
        }
    }

    package var defaultChords: [KeyboardShortcutChord] {
        switch self {
        case .newConversation:
            [KeyboardShortcutChord(key: "n", modifiers: [.command])]
        case .newProject:
            [KeyboardShortcutChord(key: "n", modifiers: [.shift, .command])]
        case .focusSearch:
            [KeyboardShortcutChord(key: "f", modifiers: [.command])]
        case .togglePinSession:
            [KeyboardShortcutChord(key: "p", modifiers: [.option, .command])]
        case .toggleArchiveSession:
            [KeyboardShortcutChord(key: "a", modifiers: [.option, .command])]
        }
    }
}

// MARK: - Модификаторы и валидация сочетаний

/// Независимое от фреймворка представление клавиши-модификатора в каноническом порядке macOS.
package enum KeyboardShortcutModifier: String, Codable, CaseIterable, Sendable, Equatable, Hashable, Comparable {
    case control
    case option
    case shift
    case command

    package var sortOrder: Int {
        Self.allCases.firstIndex(of: self) ?? Self.allCases.count
    }

    /// Канонический глиф модификатора macOS.
    package var symbol: String {
        switch self {
        case .control: "⌃"
        case .option: "⌥"
        case .shift: "⇧"
        case .command: "⌘"
        }
    }

    package static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.sortOrder < rhs.sortOrder
    }
}

/// Причина отклонения введённого сочетания клавиш до сохранения.
package enum KeyboardShortcutValidationIssue: String, Equatable, Sendable {
    case missingModifier
    case reservedSystemShortcut
}

/// Канонический реестр специальных не-буквенных клавиш (SSOT для Domain и DesignSystem).
package enum KeyboardShortcutSpecialKey: String, CaseIterable, Sendable, Equatable, Hashable {
    case up
    case down
    case left
    case right
    case returnKey = "return"
    case tab
    case space
    case delete

    /// Универсальный глиф macOS для отображения в капсуле сочетания.
    package var displaySymbol: String {
        switch self {
        case .up: "↑"
        case .down: "↓"
        case .left: "←"
        case .right: "→"
        case .returnKey: "↩"
        case .tab: "⇥"
        case .space: "␣"
        case .delete: "⌫"
        }
    }
}

/// Единичное сочетание клавиши и модификаторов (например `⌘ + N` или `⇧ + ⌘ + N`).
package struct KeyboardShortcutChord: Codable, Sendable, Equatable, Hashable {
    private enum Tokens {
        static let displaySeparator = " + "
        static let reservedCommandOnlyKeys: Set<String> = ["q", "h", "m", "c", "v", "x", "a", "z"]
        static let reservedShiftCommandKeys: Set<String> = ["z"]
    }

    package let key: String
    package let modifiers: [KeyboardShortcutModifier]

    package init(key: String, modifiers: [KeyboardShortcutModifier]) {
        self.key = key.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        self.modifiers = Array(Set(modifiers)).sorted()
    }

    /// Проверяет, допустимо ли сочетание (требуется `⌘`/`⌃`/`⌥` и отсутствие конфликта с базовыми системными клавишами
    /// macOS).
    package func validate() -> KeyboardShortcutValidationIssue? {
        guard !key.isEmpty else {
            return .missingModifier
        }
        let modifierSet = Set(modifiers)
        let hasPrimaryModifier = modifierSet.contains(.command)
            || modifierSet.contains(.control)
            || modifierSet.contains(.option)
        guard hasPrimaryModifier else {
            return .missingModifier
        }
        if modifierSet == [.command], Tokens.reservedCommandOnlyKeys.contains(key) {
            return .reservedSystemShortcut
        }
        if modifierSet == [.shift, .command], Tokens.reservedShiftCommandKeys.contains(key) {
            return .reservedSystemShortcut
        }
        return nil
    }

    /// Отображаемый символ основной клавиши (например `N`, `↑`, `↩`, `␣`).
    package var displayKeySymbol: String {
        KeyboardShortcutSpecialKey(rawValue: key)?.displaySymbol ?? key.uppercased()
    }

    /// Последовательность символов для рендеринга и поиска (например `["⇧", "⌘", "N"]`).
    package var displaySymbols: [String] {
        modifiers.map(\.symbol) + [displayKeySymbol]
    }

    /// Отформатированная подпись для капсулы клавиш (`⌘ + N`).
    package var formattedDisplay: String {
        displaySymbols.joined(separator: Tokens.displaySeparator)
    }

    /// Компактная строка для поиска без пробелов (`⌘N`).
    package var compactSearchToken: String {
        displaySymbols.joined()
    }
}

// MARK: - Конфигурация переопределений (SSOT)

/// Потокобезопасная конфигурация пользовательских переопределений горячих клавиш поверх дефолтов
/// `AppShortcutCommandID`.
package struct KeyboardShortcutConfiguration: Codable, Sendable, Equatable {
    package static let maxChordsPerCommand = 3
    package static let defaultValue = KeyboardShortcutConfiguration()

    /// Хранит только явно изменённые команды; пустой массив означает, что пользователь удалил все клавиши команды.
    package var overrides: [AppShortcutCommandID: [KeyboardShortcutChord]]

    package init(overrides: [AppShortcutCommandID: [KeyboardShortcutChord]] = [:]) {
        self.overrides = overrides
    }

    /// Активные сочетания для команды (пользовательское переопределение или дефолт).
    package func chords(for command: AppShortcutCommandID) -> [KeyboardShortcutChord] {
        overrides[command] ?? command.defaultChords
    }

    /// Основное сочетание для системного меню macOS.
    package func primaryChord(for command: AppShortcutCommandID) -> KeyboardShortcutChord? {
        chords(for: command).first
    }

    /// Дополнительные сочетания (после основного), если пользователь назначил более одного.
    package func secondaryChords(for command: AppShortcutCommandID) -> [KeyboardShortcutChord] {
        let all = chords(for: command)
        return all.count > 1 ? Array(all.dropFirst()) : []
    }

    /// Возвращает `true`, если команда отличается от дефолтной настройки.
    package func isCustomized(_ command: AppShortcutCommandID) -> Bool {
        chords(for: command) != command.defaultChords
    }

    /// Возвращает `true`, если изменена хотя бы одна команда.
    package var hasAnyOverrides: Bool {
        AppShortcutCommandID.allCases.contains { isCustomized($0) }
    }

    /// Возвращает список других команд, использующих то же сочетание клавиш.
    package func conflictingCommands(
        for chord: KeyboardShortcutChord,
        excluding command: AppShortcutCommandID
    ) -> [AppShortcutCommandID] {
        AppShortcutCommandID.allCases.filter { candidate in
            candidate != command && chords(for: candidate).contains(chord)
        }
    }

    /// Добавляет сочетание к команде с защитой от дубля и лимита `maxChordsPerCommand`.
    package func adding(
        _ chord: KeyboardShortcutChord,
        to command: AppShortcutCommandID
    ) -> KeyboardShortcutConfiguration {
        var current = chords(for: command)
        guard !current.contains(chord), current.count < Self.maxChordsPerCommand else {
            return self
        }
        current.append(chord)
        return applying(current, to: command)
    }

    /// Заменяет сочетание по индексу; при совпадении с уже существующим в той же команде удаляет дубль.
    package func replacing(
        at index: Int,
        with chord: KeyboardShortcutChord,
        for command: AppShortcutCommandID
    ) -> KeyboardShortcutConfiguration {
        var current = chords(for: command)
        guard current.indices.contains(index) else {
            return self
        }
        if current[index] == chord {
            return self
        }
        if current.contains(chord) {
            current.remove(at: index)
        } else {
            current[index] = chord
        }
        return applying(current, to: command)
    }

    /// Удаляет сочетание по индексу (если список стал пустым — команда остаётся без шортката).
    package func removing(
        at index: Int,
        for command: AppShortcutCommandID
    ) -> KeyboardShortcutConfiguration {
        var current = chords(for: command)
        guard current.indices.contains(index) else {
            return self
        }
        current.remove(at: index)
        return applying(current, to: command)
    }

    /// Сбрасывает конкретную команду к значениям по умолчанию.
    package func resetting(_ command: AppShortcutCommandID) -> KeyboardShortcutConfiguration {
        var copy = self
        copy.overrides.removeValue(forKey: command)
        return copy
    }

    /// Сбрасывает все пользовательские переопределения к значениям по умолчанию.
    package func resettingAll() -> KeyboardShortcutConfiguration {
        .defaultValue
    }

    private func applying(
        _ updatedChords: [KeyboardShortcutChord],
        to command: AppShortcutCommandID
    ) -> KeyboardShortcutConfiguration {
        var copy = self
        if updatedChords == command.defaultChords {
            copy.overrides.removeValue(forKey: command)
        } else {
            copy.overrides[command] = updatedChords
        }
        return copy
    }
}
