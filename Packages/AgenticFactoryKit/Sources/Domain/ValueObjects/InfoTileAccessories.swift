// ABOUTME: Domain/ValueObjects/InfoTileAccessories.swift
// ROLE: Значимые типы индикаторов и бейджей для инфо-плашек (InfoTileAccessory, InfoTileBadgeStyle).
// BOUNDARIES: Запрещены импорты DesignSystem, Color, Font и платформенных UI-фреймворков.
// CONTEXT: Декоративные элементы и иконки информационных плашек статусной панели рабочего пространства.

import Foundation

/// Конфигурация правого верхнего слота в первом ряду плитки.
package enum InfoTileTopAccessory: Sendable, Equatable, Hashable {
    /// Индикатор активности со спиннером и опциональным числом.
    case activityRing(activeCount: Int? = nil, isSpinning: Bool = false)
}

/// Конфигурация правого нижнего слота во втором ряду плитки.
package enum InfoTileBottomAccessory: Sendable, Equatable, Hashable {
    /// Кнопка вызова расширенной информации.
    case info
}

/// Чип-тег второй строки плитки с категорией, меткой, счётчиком и списком для тултипа.
package struct InfoTileTagItem: Identifiable, Sendable, Equatable, Hashable {
    package let category: InfoTileTagCategory

    package var id: String {
        category.rawValue
    }
}
