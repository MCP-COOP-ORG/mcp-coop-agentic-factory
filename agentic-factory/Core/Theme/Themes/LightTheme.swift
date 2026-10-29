//
//  LightTheme.swift
//  MCP Coop: Agentic Factory
//  Core/Theme/Themes
//  Светлая минималистичная палитра (Apple & Linear Pro Style)
//

import SwiftUI

public struct LightTheme: ThemePalette {
    public let id: String = AppStrings.themeLightId
    public let displayName: String = AppStrings.themeLightTitle
    public let colorScheme: ColorScheme = .light

    // Светлые нейтральные поверхности
    public let surfaceWindow  = Color(red: 246/255, green: 247/255, blue: 249/255) // #F6F7F9
    public let surfaceSidebar = Color(red: 240/255, green: 241/255, blue: 244/255) // #F0F1F4
    public let surfaceContent = Color(red: 255/255, green: 255/255, blue: 255/255) // #FFFFFF
    public let surfaceHover   = Color.black.opacity(0.06)

    // Текст и иконки
    public let textPrimary    = Color(red: 24/255, green: 24/255, blue: 27/255)     // #18181B
    public let textSecondary  = Color(red: 100/255, green: 104/255, blue: 114/255) // #646872
    public let textMuted      = Color(red: 160/255, green: 164/255, blue: 174/255) // #A0A4AE

    // Границы и разделители
    public let borderSubtle   = Color.black.opacity(0.10)
    public let divider        = Color.black.opacity(0.08)

    // Метрики и типографика
    public let dimensions: ThemeDimensions = .standard
    public let typography: ThemeTypography = .standard

    public init() {}
}
