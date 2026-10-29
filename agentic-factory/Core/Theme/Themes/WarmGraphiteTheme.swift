//
//  WarmGraphiteTheme.swift
//  MCP Coop: Agentic Factory
//  Core/Theme/Themes
//  Тёмная графитовая палитра (Antigravity Warm Graphite Style)
//

import SwiftUI

public struct WarmGraphiteTheme: ThemePalette {
    public let id: String = AppStrings.themeWarmGraphiteId
    public let displayName: String = AppStrings.themeWarmGraphiteDisplayName
    public let colorScheme: ColorScheme = .dark

    // Тёплые графитовые поверхности
    public let surfaceWindow  = Color(red: 26/255, green: 26/255, blue: 23/255)  // #1A1A17
    public let surfaceSidebar = Color(red: 31/255, green: 32/255, blue: 29/255)  // #1F201D
    public let surfaceContent = Color(red: 39/255, green: 40/255, blue: 36/255)  // #272824
    public let surfaceHover   = Color.white.opacity(0.08)

    // Текст и иконки
    public let textPrimary    = Color.white
    public let textSecondary  = Color.white.opacity(0.60)
    public let textMuted      = Color.white.opacity(0.40)

    // Границы и разделители
    public let borderSubtle   = Color.white.opacity(0.10)
    public let divider        = Color(red: 58/255, green: 60/255, blue: 54/255) // #3A3C36

    // Метрики и типографика
    public let dimensions: ThemeDimensions = .standard
    public let typography: ThemeTypography = .standard

    public init() {}
}
