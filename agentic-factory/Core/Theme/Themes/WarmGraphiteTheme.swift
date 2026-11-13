//
//  WarmGraphiteTheme.swift
//  MCP Coop: Agentic Factory
//  Core/Theme/Themes
//  Тёмная графитовая палитра (Antigravity Warm Graphite Style)
//

import SwiftUI

public struct WarmGraphiteTheme: ThemePalette {
    public let id: String = ThemeType.warmGraphite.id
    public var displayName: String { AppStrings.themeWarmGraphiteDisplayName }
    public let colorScheme: ColorScheme = .dark

    // Тёплые графитовые поверхности (#6ba0c0 темнее: ~#4a7a96 / #3a6279)
    public let surfaceWindow  = Color(red: 58/255, green: 98/255, blue: 121/255) // #3A6279 (глубокий тёмный сине-стальной на базе #6ba0c0)
    public let surfaceSidebar = Color(red: 31/255, green: 32/255, blue: 29/255)  // #1F201D
    public let surfaceContent = Color(red: 39/255, green: 40/255, blue: 36/255)  // #272824
    public let surfaceHover   = Color.white.opacity(0.08)

    // Текст и иконки
    public let textPrimary    = Color.white
    public let textSecondary  = Color.white.opacity(0.60)
    public let textMuted      = Color.white.opacity(0.40)

    // Семантические цвета статусов (мягкие благородные оттенки под тёплый графит)
    public let statusSuccess  = Color(red: 74/255, green: 201/255, blue: 126/255) // #4AC97E (изумрудно-шалфейный)
    public let statusInfo     = Color(red: 94/255, green: 168/255, blue: 248/255) // #5EA8F8 (небесно-стальной синий)
    public let statusWarning  = Color(red: 238/255, green: 182/255, blue: 72/255) // #EEB648 (тёплый янтарный)
    public let statusError    = Color(red: 242/255, green: 100/255, blue: 92/255) // #F2645C (кораллово-красный)
    public let accentViolet   = Color(red: 167/255, green: 139/255, blue: 250/255) // #A78BFA (мягкий фиолетовый)
    public let accentTeal     = Color(red: 45/255, green: 212/255, blue: 191/255)  // #2DD4BF (бирюзовый)

    // Границы и разделители
    public let borderSubtle   = Color.white.opacity(0.10)
    public let divider        = Color(red: 58/255, green: 60/255, blue: 54/255) // #3A3C36

    public init() {}
}
