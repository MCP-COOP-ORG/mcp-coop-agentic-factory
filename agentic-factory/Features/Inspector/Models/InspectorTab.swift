//
//  InspectorTab.swift
//  MCP Coop: Agentic Factory
//  Features/Inspector/Models
//  Типизированная модель вкладок панели инспектора (Logs / Changes / Artifacts) (SOLID / Open-Closed / Zero Magic Strings)
//

import Foundation

/// Вкладки панели инспектора (`InspectorView`): Логи (`Logs`), Изменения (`Changes`), Артефакты (`Artifacts`).
/// Для добавления новой вкладки достаточно добавить новый `case` (Open-Closed).
public enum InspectorTab: String, CaseIterable, Identifiable, Sendable, AppSegmentedTabItem {
    case logs
    case changes
    case artifacts

    public var id: String { rawValue }

    /// Локализованное название вкладки из единого реестра `AppStrings`.
    @MainActor
    public var title: String {
        switch self {
        case .logs:
            return AppStrings.logsTitle
        case .changes:
            return AppStrings.changesTitle
        case .artifacts:
            return AppStrings.artifactsTitle
        }
    }

    /// Иконка SF Symbols слева от названия вкладки из единого реестра `AppSymbols`.
    public var systemImage: String? {
        switch self {
        case .logs:
            return AppSymbols.tabLogs
        case .changes:
            return AppSymbols.tabChanges
        case .artifacts:
            return AppSymbols.tabArtifacts
        }
    }

    /// Стабильный идентификатор элемента для UI-тестирования (XCUITest) и Accessibility.
    public var accessibilityID: String {
        switch self {
        case .logs:
            return AppAccessibilityIDs.inspectorTabLogs
        case .changes:
            return AppAccessibilityIDs.inspectorTabChanges
        case .artifacts:
            return AppAccessibilityIDs.inspectorTabArtifacts
        }
    }
}
