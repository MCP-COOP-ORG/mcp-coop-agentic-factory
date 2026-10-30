//
//  WorkspaceTopTab.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/Models
//  Типизированная модель вкладок верхней секции рабочей области (SOLID / Open-Closed / Zero Magic Strings)
//

import Foundation

/// Вкладки верхней секции центральной рабочей области (`WorkspaceView`).
/// Для добавления новой вкладки по умолчанию достаточно добавить новый `case` (Open-Closed).
public enum WorkspaceTopTab: String, CaseIterable, Identifiable, Sendable, AppSegmentedTabItem {
    case pipeline
    case harness
    case context

    public var id: String { rawValue }

    /// Отображаемое техническое название вкладки из единого реестра `AppStrings`.
    @MainActor
    public var title: String {
        switch self {
        case .pipeline:
            return AppStrings.workspaceTabPipeline
        case .harness:
            return AppStrings.workspaceTabHarness
        case .context:
            return AppStrings.workspaceTabContext
        }
    }

    /// Иконка SF Symbols слева от названия вкладки из единого реестра `AppSymbols`.
    public var systemImage: String? {
        switch self {
        case .pipeline:
            return AppSymbols.tabPipeline
        case .harness:
            return AppSymbols.tabHarness
        case .context:
            return AppSymbols.tabContext
        }
    }

    /// Стабильный идентификатор элемента для UI-тестирования (XCUITest) и Accessibility.
    public var accessibilityID: String {
        switch self {
        case .pipeline:
            return AppAccessibilityIDs.workspaceTabPipeline
        case .harness:
            return AppAccessibilityIDs.workspaceTabHarness
        case .context:
            return AppAccessibilityIDs.workspaceTabContext
        }
    }
}
