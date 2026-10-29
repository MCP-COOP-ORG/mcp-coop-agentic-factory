//
//  SidebarMode.swift
//  MCP Coop: Agentic Factory
//  Features/Sidebar/Models
//  Режимы отображения и расположения боковой панели (Expanded / Mini-Rail, Leading / Trailing)
//

import Foundation

/// Состояние ширины и режима отображения сайдбара.
public enum SidebarMode: String, Sendable, Equatable {
    /// Полный режим (300pt) с постоянным поиском и секциями Projects / Conversations.
    case expanded
    /// Компактная узкая полоска (52pt Mini-Rail) только с иконками и тултипами.
    case compact

    /// Проверяет, находится ли панель в компактном режиме полоски.
    public var isCompact: Bool {
        self == .compact
    }

    /// Подсказка для кнопки переключения режима панели в тулбаре.
    public var toggleTooltip: String {
        isCompact ? AppStrings.expandSidebarTooltip : AppStrings.collapseSidebarTooltip
    }

    /// Переключает режим между полным и компактным.
    public mutating func toggle() {
        self = (self == .expanded) ? .compact : .expanded
    }
}

/// Сторона размещения боковой панели в главном окне (слева или справа).
public enum SidebarPlacement: String, Sendable, Equatable {
    /// Стандартное расположение слева.
    case leading
    /// Расположение справа.
    case trailing

    /// Проверяет, находится ли сайдбар с правой стороны окна.
    public var isTrailing: Bool {
        self == .trailing
    }

    /// Иконка кнопки скрытия/раскрытия сайдбара в зависимости от стороны размещения.
    public var toggleSidebarSymbol: String {
        isTrailing ? AppSymbols.sidebarTrailing : AppSymbols.sidebarLeading
    }

    /// Иконка кнопки переноса сайдбара на противоположную сторону окна.
    public var moveSidebarSymbol: String {
        isTrailing ? AppSymbols.moveSidebarToLeading : AppSymbols.moveSidebarToTrailing
    }

    /// Подсказка для кнопки переноса сайдбара на противоположную сторону окна.
    public var moveSidebarTooltip: String {
        isTrailing ? AppStrings.moveSidebarToLeftTooltip : AppStrings.moveSidebarToRightTooltip
    }

    /// Переключает сторону размещения сайдбара (слева <-> справа).
    public mutating func toggle() {
        self = (self == .leading) ? .trailing : .leading
    }
}
