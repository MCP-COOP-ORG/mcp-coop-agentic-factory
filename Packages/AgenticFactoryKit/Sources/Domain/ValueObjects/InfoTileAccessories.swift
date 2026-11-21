// ABOUTME: Domain/ValueObjects/InfoTileAccessories.swift
// ROLE: Конфигурация правых слотов (Top/Bottom Accessory) и чипов-тегов второй строки плитки.
// BOUNDARIES: Запрещены вьюхи SwiftUI и зависимости от UI-стилей.
// CONTEXT: .context/entities/modules/mod-domain.md

import Foundation

/// Конфигурация правого верхнего слота в первом ряду плитки.
package enum InfoTileTopAccessory: Sendable, Equatable, Hashable {
    /// Слот скрыт.
    case none
    /// Индикатор активности со спиннером и опциональным числом.
    case activityRing(activeCount: Int? = nil, isSpinning: Bool = false)
    /// Произвольная системная иконка статуса или действия.
    case icon(systemName: String)
    /// Статус выполнения (warning / error).
    case status(InfoTileStatus)
    /// Статус жизненного цикла резидентного саб-агента.
    case subagentLifecycle(SubagentLifecycleState)
}

/// Конфигурация правого нижнего слота во втором ряду плитки.
package enum InfoTileBottomAccessory: Sendable, Equatable, Hashable {
    /// Слот скрыт.
    case none
    /// Кнопка вызова расширенной информации.
    case info
    /// Произвольная кастомная иконка действия.
    case icon(systemName: String)
}

/// Чип-тег второй строки плитки с категорией, меткой, счётчиком и списком для тултипа.
package struct InfoTileTagItem: Identifiable, Sendable, Equatable, Hashable {
    package let category: InfoTileTagCategory
    package let label: String
    package let count: Int?
    package let valueText: String?
    package let detailItems: [String]

    package var id: String {
        category.rawValue
    }

    package init(
        category: InfoTileTagCategory,
        label: String,
        count: Int? = nil,
        valueText: String? = nil,
        detailItems: [String] = []
    ) {
        self.category = category
        self.label = label
        self.count = count.map { max(0, $0) }
        self.valueText = valueText
        self.detailItems = detailItems
    }

    /// Полная текстовая форма тега для отображения и VoiceOver.
    package var formattedText: String {
        InfoTileSyntaxTokens.formatTagText(
            label: label,
            count: count,
            valueText: valueText
        )
    }

    /// Текст тултипа со списком входящих элементов.
    package var tooltipText: String? {
        InfoTileSyntaxTokens.formatTooltipList(detailItems)
    }
}
