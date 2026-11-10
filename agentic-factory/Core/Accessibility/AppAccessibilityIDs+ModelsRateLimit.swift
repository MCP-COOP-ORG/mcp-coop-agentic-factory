//
//  AppAccessibilityIDs+ModelsRateLimit.swift
//  MCP Coop: Agentic Factory
//  Core/Accessibility
//  Идентификаторы доступности (Accessibility IDs) для редактирования моделей и переключателя Rate-Limit Mode в Settings -> Models (SDD AC-12, AC-13 / Zero Magic Strings / SRP)
//

import Foundation

nonisolated public extension AppAccessibilityIDs {
    // MARK: - Переключатель режима лимитов API (AC-13)
    static let settingsModelsRateLimitModePicker = "settings.models.rateLimitModePicker"
    private static let settingsModelsRateLimitModeSegmentPrefix = "settings.models.rateLimitMode."

    static func settingsModelsRateLimitModeSegment(id: String) -> String {
        "\(settingsModelsRateLimitModeSegmentPrefix)\(id)"
    }

    // MARK: - Редактирование существующих моделей (AC-12)
    static let settingsModelsCancelEditButton = "settings.models.cancelEditButton"
    private static let settingsModelsRowEditButtonPrefix = "settings.models.row.edit."

    static func settingsModelsRowEditButton(id: String) -> String {
        "\(settingsModelsRowEditButtonPrefix)\(id)"
    }
}
