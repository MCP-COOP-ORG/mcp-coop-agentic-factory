//
//  ThemeType.swift
//  MCP Coop: Agentic Factory
//  Core/Theme/Models
//  Перечисление доступных режимов темы на базе единых строковых токенов AppStrings
//

import Foundation

public enum ThemeType: String, CaseIterable, Identifiable, Sendable {
    case system
    case warmGraphite
    case light

    public var id: String { rawValue }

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
}
