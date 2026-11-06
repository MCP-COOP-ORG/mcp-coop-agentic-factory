//
//  AppFocusedValues.swift
//  MCP Coop: Agentic Factory
//  Core/Navigation
//  Абстрактный контракт фокуса окна и клавиатурных сочетаний в цепочке респондеров macOS (SOLID — DIP)
//

import SwiftUI
#if os(macOS)
import AppKit
#endif

/// Единый навигационный хелпер снятия фокуса ввода (`firstResponder`) с активного окна macOS (DRY).
@MainActor
public enum AppWindowFocus {
    public static func resignKeyWindowFirstResponder() {
#if os(macOS)
        NSApp.keyWindow?.makeFirstResponder(nil)
#endif
    }
}

/// Абстрактный протокол управления навигацией и поиском активного окна.
/// Позволяет слою `Core` и командам меню macOS не зависеть от конкретной реализации `SidebarViewModel`.
@MainActor
public protocol SidebarCommandHandling: AnyObject {
    /// Переводит фокус ввода в строку поиска сайдбара (разворачивая панель при необходимости).
    func focusSearch()
    /// Снимает фокус со строки поиска при клике вне поля ввода или нажатии Esc.
    func unfocusSearch()
}

/// Абстрактный протокол управления командами рабочей области Workspace.
/// Позволяет глобальным горячим клавишам macOS переключать режим нижнего слота (Промпт ↔ Терминал).
@MainActor
public protocol WorkspaceCommandHandling: AnyObject {
    func toggleBottomInputMode()
}

/// Ключи фокуса для связи команд меню macOS и областей окна с активным обработчиком навигации.
public extension FocusedValues {
    /// Обработчик команд сайдбара активного окна.
    @Entry var sidebarCommandHandler: (any SidebarCommandHandling)?
    /// Обработчик команд рабочей области Workspace активного окна.
    @Entry var workspaceCommandHandler: (any WorkspaceCommandHandling)?
}

/// Единый реестр клавиатурных сочетаний навигации и команд окна.
public enum AppShortcuts: Sendable {
    public static let toggleSidebarKey: KeyEquivalent = "s"
    public static let newConversationKey: KeyEquivalent = "n"
    public static let searchKey: KeyEquivalent = "f"
    public static let settingsKey: KeyEquivalent = ","
    public static let pinConversationKey: KeyEquivalent = "p"
    public static let archiveConversationKey: KeyEquivalent = "a"
    public static let toggleTerminalKey: KeyEquivalent = "j"
}
