// ABOUTME: Domain/ValueObjects/InfoTileAccessories.swift
// ROLE: Конфигурация правых слотов (Top/Bottom Accessory) и чипов-тегов второй строки плитки.
// BOUNDARIES: Запрещены вьюхи SwiftUI и зависимости от UI-стилей.
// CONTEXT: .context/entities/modules/mod-domain.md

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
