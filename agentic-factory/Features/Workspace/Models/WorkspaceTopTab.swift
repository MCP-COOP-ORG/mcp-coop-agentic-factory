//
//  WorkspaceTopTab.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/Models
//  Типобезопасная модель вкладок верхней шапки центральной рабочей области (Pipeline / Harness / Context / Telemetry)
//

import Foundation

/// Вкладки верхнего сегментированного переключателя в центральной рабочей области (`WorkspaceView`).
public enum WorkspaceTopTab: String, CaseIterable, Identifiable, Sendable, AppSegmentedTabItem {
    case pipeline
    case harness
    case context
    case telemetry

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
        case .telemetry:
            AppStrings.workspaceTabTelemetry
        }
    }

    /// SF Symbol иконка вкладки из дизайн-токенов (соответствует требованию `String?` протокола `AppSegmentedTabItem`,
    /// чтобы в `AppSegmentedTabPicker` отображались иконки наравне с `InspectorTab`).
    public var systemImage: String? {
        switch self {
        case .pipeline:
            AppSymbols.tabPipeline
        case .harness:
            AppSymbols.tabHarness
        case .context:
            AppSymbols.tabContext
        case .telemetry:
            AppSymbols.tabTelemetry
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
        case .telemetry:
            AppAccessibilityIDs.workspaceTabTelemetry
        }
    }

    /// Канонический набор колонок по умолчанию для каждой вкладки верхней секции `Workspace`:
    /// - `Pipeline`: `[.hooks, .mcp, .models]` (для отображения рантайм-состояния агента);
    /// - `Harness`: `[.rulesAndSkills, .mcp, .hooks]` (для отображения доступных и инжектированных команд/ресурсов харнеса);
    /// - `Context`: `[.context]` (одиночная колонка контекста с подзаголовком `Context`);
    /// - `Telemetry`: `[.telemetry]` (одиночная колонка телеметрии с подзаголовком `Telemetry`).
    nonisolated public var defaultColumnKinds: [WorkspaceTopColumnKind] {
        switch self {
        case .pipeline:
            [.hooks, .mcp, .models]
        case .harness:
            [.rulesAndSkills, .mcp, .hooks]
        case .context:
            [.context]
        case .telemetry:
            [.telemetry]
        }
    }
}
