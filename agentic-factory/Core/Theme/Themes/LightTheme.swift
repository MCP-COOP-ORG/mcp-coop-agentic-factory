//
//  LightTheme.swift
//  MCP Coop: Agentic Factory
//  Core/Theme/Themes
//  Светлая минималистичная палитра (Apple & Linear Pro Style)
//

import SwiftUI

public struct LightTheme: ThemePalette {
    public let id: String = ThemeType.light.id
    public var displayName: String { AppStrings.themeLightTitle }
    public let colorScheme: ColorScheme = .light

    // Светлые нейтральные поверхности (Кофейно-бежевый)
    public let surfaceWindow  = Color(red: 243/255, green: 238/255, blue: 231/255) // #F3EEE7 (тёплый кофейно-бежевый)
    public let surfaceSidebar = Color(red: 240/255, green: 241/255, blue: 244/255) // #F0F1F4
    public let surfaceContent = Color(red: 255/255, green: 255/255, blue: 255/255) // #FFFFFF
    public let surfaceHover   = Color.black.opacity(0.06)

    // Текст и иконки
    public let textPrimary    = Color(red: 24/255, green: 24/255, blue: 27/255)     // #18181B
    public let textSecondary  = Color(red: 100/255, green: 104/255, blue: 114/255) // #646872
    public let textMuted      = Color(red: 160/255, green: 164/255, blue: 174/255) // #A0A4AE

    // Семантические цвета статусов (высококонтрастные насыщенные оттенки для светлого фона)
    public let statusSuccess  = Color(red: 22/255, green: 156/255, blue: 82/255)   // #169C52 (глубокий зелёный)
    public let statusInfo     = Color(red: 28/255, green: 116/255, blue: 218/255)  // #1C74DA (насыщенный лазурно-синий)
    public let statusWarning  = Color(red: 204/255, green: 132/255, blue: 14/255)  // #CC840E (тёплая охра/янтарь)
    public let statusError    = Color(red: 214/255, green: 54/255, blue: 48/255)   // #D63630 (кардинально-красный)
    public let accentViolet   = Color(red: 109/255, green: 79/255, blue: 214/255)  // #6D4FD6 (глубокий фиолетовый)
    public let accentTeal     = Color(red: 13/255, green: 148/255, blue: 136/255)  // #0D9488 (глубокая бирюза)

    // Границы и разделители
    public let borderSubtle   = Color.black.opacity(0.10)
    public let divider        = Color.black.opacity(0.08)

    public init() {}
}
