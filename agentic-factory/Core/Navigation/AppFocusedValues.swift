//
//  AppFocusedValues.swift
//  MCP Coop: Agentic Factory
//  Core/Navigation
//  Абстрактный контракт фокуса окна в цепочке респондеров macOS (SOLID — Dependency Inversion Principle)
//

import SwiftUI

/// Абстрактный протокол управления навигацией и поиском активного окна.
/// Позволяет слою `Core` и командам меню macOS не зависеть от конкретной реализации `SidebarViewModel`.
@MainActor
public protocol SidebarCommandHandling: AnyObject {
    /// Переводит фокус ввода в строку поиска сайдбара (разворачивая панель при необходимости).
    func focusSearch()
    /// Снимает фокус со строки поиска при клике вне поля ввода или нажатии Esc.
    func unfocusSearch()
}

/// Ключи фокуса для связи команд меню macOS и областей окна с активным обработчиком навигации.
public extension FocusedValues {
    /// Обработчик команд сайдбара активного окна.
    @Entry var sidebarCommandHandler: (any SidebarCommandHandling)?
}
