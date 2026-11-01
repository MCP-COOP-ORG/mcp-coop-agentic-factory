//
//  WorkspaceTopTab.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/Models
//  Типобезопасная модель вкладок верхней шапки центральной рабочей области (Pipeline / Harness / Context)
//

import Foundation

/// Вкладки верхнего сегментированного переключателя в центральной рабочей области (`WorkspaceView`).
public enum WorkspaceTopTab: String, CaseIterable, Identifiable, Sendable {
    case pipeline
    case harness
    case context

    public var id: String { rawValue }

    /// Локализованный заголовок вкладки.
    @MainActor
    public var title: String {
        switch self {
        case .pipeline:
            AppStrings.workspaceTabPipeline
        case .harness:
            AppStrings.workspaceTabHarness
        case .context:
            AppStrings.workspaceTabContext
        }
    }

    /// SF Symbol иконка вкладки из дизайн-токенов.
    public var systemImage: String {
        switch self {
        case .pipeline:
            AppSymbols.tabPipeline
        case .harness:
            AppSymbols.tabHarness
        case .context:
            AppSymbols.tabContext
        }
    }

    /// Идентификатор доступности (Accessibility ID) кнопки вкладки для XCUITest.
    public var accessibilityID: String {
        switch self {
        case .pipeline:
            AppAccessibilityIDs.workspaceTabPipeline
        case .harness:
            AppAccessibilityIDs.workspaceTabHarness
        case .context:
            AppAccessibilityIDs.workspaceTabContext
        }
    }
}

extension WorkspaceTopTab: AppSegmentedTabItem {}
