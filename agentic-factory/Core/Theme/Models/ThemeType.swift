//
//  ThemeType.swift
//  MCP Coop: Agentic Factory
//  Core/Theme/Models
//  Перечисление доступных режимов темы на базе единых строковых токенов AppStrings и AppSymbols
//

import Foundation

public enum ThemeType: String, CaseIterable, Identifiable, Sendable {
    case system
    case warmGraphite
    case light

    /// Упорядоченный список режимов для сегментированного пикера в настройках (Системная -> Светлая -> Тёмная).
    public static let pickerOrder: [ThemeType] = [.system, .light, .warmGraphite]

    public var id: String { rawValue }

    @MainActor
    public var title: String {
        switch self {
        case .system:
            return AppStrings.themeSystemTitle
        case .warmGraphite:
            return AppStrings.themeWarmGraphiteTitle
        case .light:
            return AppStrings.themeLightTitle
        }
    }

    /// Системная иконка SF Symbols для отображения режима темы в сегментированном пикере.
    public var symbolName: String {
        switch self {
        case .system:
            return AppSymbols.themeSystem
        case .light:
            return AppSymbols.themeLight
        case .warmGraphite:
            return AppSymbols.themeDark
        }
    }

    /// Идентификатор доступности (Accessibility ID) для кнопки выбора темы.
    public var accessibilityID: String {
        switch self {
        case .system:
            return AppAccessibilityIDs.settingsThemeSystemButton
        case .light:
            return AppAccessibilityIDs.settingsThemeLightButton
        case .warmGraphite:
            return AppAccessibilityIDs.settingsThemeWarmGraphiteButton
        }
    }
}
