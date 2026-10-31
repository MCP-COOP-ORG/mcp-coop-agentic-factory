//
//  InspectorSortCriteria.swift
//  MCP Coop: Agentic Factory
//  Features/Inspector/Models
//  Контракт критериев сортировки и фильтрации для модульных вкладок инспектора (SOLID / Open-Closed / DRY)
//

import Foundation

/// Расширенный контракт критерия сортировки конкретной вкладки инспектора.
/// Инкапсулирует Accessibility ID первой кнопки сброса («Все»), самой капсулы сортировки,
/// контейнера контента и строк потока карточек.
public protocol InspectorSortCriterion: AppSortCriterion {
    static var resetAccessibilityID: String { get }
    static var resetSystemImage: String { get }
    static var sortBarAccessibilityID: String { get }
    static var contentAccessibilityID: String { get }
    static var rowAccessibilityPrefix: String { get }
    var rowAccessibilityID: String { get }
}

public extension InspectorSortCriterion {
    static var resetSystemImage: String { AppSymbols.sortResetAll }
    static var rowAccessibilityPrefix: String { "" }
    var rowAccessibilityID: String { "" }
}
