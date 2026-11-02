//
//  AgentLogsSortCriteria.swift
//  MCP Coop: Agentic Factory
//  Features/AgentLogs/Models
//  Адаптация доменной модели уровня лога AgentLogLevel к контракту UI-сортировки InspectorSortCriterion и правилам представления AgentLogEntry (Clean Architecture / SOLID)
//

import SwiftUI

extension AgentLogLevel: InspectorSortCriterion {
    public static let resetAccessibilityID = AppAccessibilityIDs.inspectorLogsSortAll
    public static let resetSystemImage = AppSymbols.tabLogs
    public static let sortBarAccessibilityID = AppAccessibilityIDs.inspectorLogsSortBar
    public static let contentAccessibilityID = AppAccessibilityIDs.inspectorLogsContent
    public static let rowAccessibilityPrefix = AppAccessibilityIDs.inspectorLogsRowPrefix

    @MainActor
    public var title: String {
        switch self {
        case .success:
            return AppStrings.inspectorLogsSortSuccessTitle
        case .info:
            return AppStrings.inspectorLogsSortInfoTitle
        case .warning:
            return AppStrings.inspectorLogsSortWarningTitle
        case .error:
            return AppStrings.inspectorLogsSortErrorTitle
        }
    }

    public var accessibilityID: String {
        switch self {
        case .success:
            return AppAccessibilityIDs.inspectorLogsSortSuccess
        case .info:
            return AppAccessibilityIDs.inspectorLogsSortInfo
        case .warning:
            return AppAccessibilityIDs.inspectorLogsSortWarning
        case .error:
            return AppAccessibilityIDs.inspectorLogsSortError
        }
    }

    /// Возвращает семантический цвет иконки статуса лога для капсулы сортировки и карточки лога.
    public func symbolColor(in theme: any ThemePalette) -> Color? {
        statusColor(in: theme)
    }

    /// Базовый стабильный идентификатор доступности строки лога данного уровня.
    public var rowAccessibilityID: String {
        switch self {
        case .success:
            return AppAccessibilityIDs.inspectorLogsRowSuccess
        case .info:
            return AppAccessibilityIDs.inspectorLogsRowInfo
        case .warning:
            return AppAccessibilityIDs.inspectorLogsRowWarning
        case .error:
            return AppAccessibilityIDs.inspectorLogsRowError
        }
    }
}

public extension AgentLogEntry {
    /// Полный текст всплывающей подсказки (`tooltip`) при наведении курсора на строку лога (`[MA]: <полный текст>`).
    var fullTooltipText: String {
        "\(actorTag.formattedBadge) \(message)"
    }
}
