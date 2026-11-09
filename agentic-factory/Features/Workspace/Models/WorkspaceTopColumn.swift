//
//  WorkspaceTopColumn.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/Models
//  Строго типизированная доменная и презентационная модель колонок верхней секции рабочей области (Pipeline / Harness / Context)
//

import Foundation

/// Семантический тип колонки в правой верхней секции `WorkspaceTopAreaView`.
/// Обеспечивает переиспользование общих секций (`Hooks`, `MCP`) между вкладками `Pipeline` и `Harness`
/// и единый центрированный подзаголовок во всех вкладках, включая одиночную колонку `Context` (DRY & OCP).
public enum WorkspaceTopColumnKind: String, Sendable, Equatable, Hashable, CaseIterable {
    /// Рантайм-состояние хуков (`Pipeline`) или доступные для инжекта хуки (`Harness`).
    case hooks
    /// Рантайм-состояние MCP-серверов (`Pipeline`) или доступные для инжекта MCP-инструменты (`Harness`).
    case mcp
    /// Рантайм-состояние моделей активного агента (`Pipeline`).
    case models
    /// Доступные и инжектированные правила и скиллы харнеса (`Harness`).
    case rulesAndSkills
    /// Одиночная карточка контекста активного агента (`Context`).
    case context
    /// Одиночная карточка телеметрии расхода токенов активного агента (`Telemetry`).
    case telemetry

    /// Непереводимый технический заголовок подшапки колонки.
    nonisolated public var headerTitle: String {
        switch self {
        case .hooks:
            AppStrings.workspaceColumnHooks
        case .mcp:
            AppStrings.workspaceColumnMCP
        case .models:
            AppStrings.workspaceColumnModels
        case .rulesAndSkills:
            AppStrings.workspaceColumnRulesAndSkills
        case .context:
            AppStrings.workspaceColumnContext
        case .telemetry:
            AppStrings.workspaceColumnTelemetry
        }
    }

    /// Иконка SF Symbols для компактного подзаголовка колонки.
    nonisolated public var headerSystemImage: String {
        switch self {
        case .hooks:
            AppSymbols.workspaceColumnHooks
        case .mcp:
            AppSymbols.workspaceColumnMCP
        case .models:
            AppSymbols.workspaceColumnModels
        case .rulesAndSkills:
            AppSymbols.workspaceColumnRulesAndSkills
        case .context:
            AppSymbols.workspaceColumnContext
        case .telemetry:
            AppSymbols.workspaceColumnTelemetry
        }
    }
}

/// Дескриптор конкретной колонки в правой верхней секции `WorkspaceTopAreaView`.
/// Связывает позиционный индекс (`0..<5`), вкладку (`Pipeline / Harness / Context`) и бизнес-роль колонки (`WorkspaceTopColumnKind`).
public struct WorkspaceTopColumnDescriptor: Identifiable, Sendable, Equatable, Hashable {
    nonisolated public static let unassignedSlotIDToken = "slot"

    public let index: Int
    public let tab: WorkspaceTopTab
    public let kind: WorkspaceTopColumnKind?

    nonisolated public var id: String {
        "\(tab.rawValue).\(index).\(kind?.rawValue ?? Self.unassignedSlotIDToken)"
    }

    nonisolated public var displayColumnNumber: Int {
        index + 1
    }

    nonisolated public var headerTitle: String? {
        kind?.headerTitle
    }

    nonisolated public var headerSystemImage: String? {
        kind?.headerSystemImage
    }

    nonisolated public var columnAccessibilityID: String {
        AppAccessibilityIDs.workspaceTopColumn(index: index)
    }

    nonisolated public var headerAccessibilityID: String {
        AppAccessibilityIDs.workspaceTopColumnHeader(index: index)
    }

    nonisolated public var scrollViewAccessibilityID: String {
        AppAccessibilityIDs.workspaceTopColumnScrollView(index: index)
    }

    nonisolated public init(
        index: Int,
        tab: WorkspaceTopTab,
        kind: WorkspaceTopColumnKind?
    ) {
        self.index = index
        self.tab = tab
        self.kind = kind
    }
}
