// ABOUTME: DesignSystem/Tokens/Themes/LightTheme.swift
// ROLE: Пресет светлой палитры оформления окна MCP COOP (#F3EEE7 + math_light.svg).
// BOUNDARIES: Содержит исключительно цветовые константы светлой темы без логики отображения.
// CONTEXT: Светлый пресет ThemePalette.light для SystemAppearanceObserver и компонентов DesignSystem.

import SwiftUI

package extension ThemePalette {
    private enum LightTokens {
        static let id = "light"
        static let surfaceWindowHex: UInt32 = 0xF3EEE7
        static let surfaceContentHex: UInt32 = 0xFFFFFF
        static let textPrimaryHex: UInt32 = 0x18181B
        static let textSecondaryHex: UInt32 = 0x646872
        static let borderHex: UInt32 = 0x000000
        static let borderOpacity: Double = 0.10
    }

    /// Светлая тема по умолчанию (`#F3EEE7` + `MathBackgroundPatternLight`).
    static let light = ThemePalette(
        id: LightTokens.id,
        colorScheme: .light,
        backgroundPatternAssetName: AppBackgroundAssetTokens.lightPatternName,
        surfaceWindow: Color(hex: LightTokens.surfaceWindowHex),
        surfaceContent: Color(hex: LightTokens.surfaceContentHex),
        textPrimary: Color(hex: LightTokens.textPrimaryHex),
        textSecondary: Color(hex: LightTokens.textSecondaryHex),
        borderSubtle: Color(hex: LightTokens.borderHex, opacity: LightTokens.borderOpacity)
    )
}
