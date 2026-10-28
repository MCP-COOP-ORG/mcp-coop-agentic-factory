//
//  WarmGraphiteTheme.swift
//  MCP Coop: Agentic Factory
//  Core/Theme/Themes
//  Warm Graphite Palette (Antigravity Dark Style)
//

import SwiftUI

public struct WarmGraphiteTheme: ThemePalette {
    public let id: String = "warmGraphite"
    public let displayName: String = "Warm Graphite"
    public let colorScheme: ColorScheme = .dark

    // Antigravity warm graphite dark surfaces
    public let surfaceWindow  = Color(red: 26/255, green: 26/255, blue: 23/255)  // #1A1A17
    public let surfaceSidebar = Color(red: 31/255, green: 32/255, blue: 29/255)  // #1F201D (Sidebar / Left 20%)
    public let surfaceContent = Color(red: 39/255, green: 40/255, blue: 36/255)  // #272824 (Content / Right 80%)
    public let surfaceHover   = Color.white.opacity(0.08)

    // Text & Icons
    public let textPrimary    = Color.white
    public let textSecondary  = Color.white.opacity(0.60)
    public let textMuted      = Color.white.opacity(0.40)

    // Borders & Dividers
    public let borderSubtle   = Color.white.opacity(0.10)
    public let divider        = Color(red: 58/255, green: 60/255, blue: 54/255) // #3A3C36

    // Dimensions & Typography
    public let dimensions: ThemeDimensions = .standard
    public let typography: ThemeTypography = .standard

    public init() {}
}
