// ABOUTME: DesignSystem/Tokens/Themes/WarmGraphiteTheme.swift
// ROLE: Пресет тёмной графитовой палитры оформления окна MCP COOP (#3A6279 + math_dark.svg).
// BOUNDARIES: Содержит исключительно цветовые константы тёмной темы без логики отображения.
// CONTEXT: Тёмный пресет ThemePalette.warmGraphite для SystemAppearanceObserver и компонентов DesignSystem.

import SwiftUI

package extension ThemePalette {
    private enum WarmGraphiteTokens {
        static let id = "warmGraphite"
        static let surfaceWindowHex: UInt32 = 0x3A6279
        static let surfaceContentHex: UInt32 = 0x272824
        static let whiteHex: UInt32 = 0xFFFFFF
        static let textSecondaryOpacity: Double = 0.60
        static let borderOpacity: Double = 0.10
    }

    /// Тёмная графитовая тема по умолчанию (`#3A6279` + `MathBackgroundPatternDark`).
    static let warmGraphite = ThemePalette(
        id: WarmGraphiteTokens.id,
        colorScheme: .dark,
        backgroundPatternAssetName: AppBackgroundAssetTokens.darkPatternName,
        surfaceWindow: Color(hex: WarmGraphiteTokens.surfaceWindowHex),
        surfaceContent: Color(hex: WarmGraphiteTokens.surfaceContentHex),
        textPrimary: Color(hex: WarmGraphiteTokens.whiteHex),
        textSecondary: Color(hex: WarmGraphiteTokens.whiteHex, opacity: WarmGraphiteTokens.textSecondaryOpacity),
        borderSubtle: Color(hex: WarmGraphiteTokens.whiteHex, opacity: WarmGraphiteTokens.borderOpacity)
    )
}
