// ABOUTME: DesignSystem/Tokens/Themes/LightTheme.swift
// ROLE: Пресет светлой палитры оформления окна MCP COOP (#F5F5F5 + math_light.svg).
// BOUNDARIES: Содержит исключительно цветовые константы светлой темы без логики отображения.
// CONTEXT: Светлый пресет ThemePalette.light для SystemAppearanceObserver и компонентов DesignSystem.

import SwiftUI

package extension ThemePalette {
    private enum LightTokens {
        static let id = "light"

        static let surfaceWindowHex: UInt32 = 0xF5F5F5
        static let surfaceContentHex: UInt32 = 0xFFFFFF
        static let surfaceElevatedHex: UInt32 = 0xF8F5F0
        static let surfaceInputHex: UInt32 = 0xF3EFE8
        static let surfaceHoverOpacity: Double = 0.05
        static let surfaceSelectedOpacity: Double = 0.11

        static let textPrimaryHex: UInt32 = 0x18181B
        static let textSecondaryHex: UInt32 = 0x646872
        static let textMutedHex: UInt32 = 0x989DA8
        static let textOnAccentHex: UInt32 = 0xFFFFFF

        static let borderStrongHex: UInt32 = 0x18181B
        static let borderSubtleOpacity: Double = 0.12
        static let borderHoverOpacity: Double = 0.28
        static let dividerOpacity: Double = 0.08
        static let cardShadowHex: UInt32 = 0x000000

        static let accentPrimaryHex: UInt32 = 0x2F5D7C
        static let accentVioletHex: UInt32 = 0x6D4FD6
        static let accentTealHex: UInt32 = 0x0D9488
        static let statusSuccessHex: UInt32 = 0x169C52
        static let statusInfoHex: UInt32 = 0x1C74DA
        static let statusWarningHex: UInt32 = 0xCC840E
        static let statusErrorHex: UInt32 = 0xD63630
        static let tabActiveIconHex: UInt32 = 0x007AFF
    }

    /// Светлая тема по умолчанию (`#F5F5F5` + `MathBackgroundPatternLight`).
    static let light = ThemePalette(
        id: LightTokens.id,
        colorScheme: .light,
        backgroundPatternAssetName: AppBackgroundAssetTokens.lightPatternName,
        surfaceWindow: Color(hex: LightTokens.surfaceWindowHex),
        surfaceContent: Color(hex: LightTokens.surfaceContentHex),
        surfaceElevated: Color(hex: LightTokens.surfaceElevatedHex),
        surfaceInput: Color(hex: LightTokens.surfaceInputHex),
        surfaceHover: Color(hex: LightTokens.textPrimaryHex, opacity: LightTokens.surfaceHoverOpacity),
        surfaceSelected: Color(hex: LightTokens.accentPrimaryHex, opacity: LightTokens.surfaceSelectedOpacity),
        textPrimary: Color(hex: LightTokens.textPrimaryHex),
        textSecondary: Color(hex: LightTokens.textSecondaryHex),
        textMuted: Color(hex: LightTokens.textMutedHex),
        textOnAccent: Color(hex: LightTokens.textOnAccentHex),
        borderStrong: Color(hex: LightTokens.borderStrongHex),
        borderSubtle: Color(hex: LightTokens.borderStrongHex, opacity: LightTokens.borderSubtleOpacity),
        borderHover: Color(hex: LightTokens.borderStrongHex, opacity: LightTokens.borderHoverOpacity),
        divider: Color(hex: LightTokens.borderStrongHex, opacity: LightTokens.dividerOpacity),
        cardShadowColor: Color(hex: LightTokens.cardShadowHex),
        modalBackdrop: Color(hex: LightTokens.cardShadowHex, opacity: DSOpacity.modalBackdrop),
        accentPrimary: Color(hex: LightTokens.accentPrimaryHex),
        accentViolet: Color(hex: LightTokens.accentVioletHex),
        accentTeal: Color(hex: LightTokens.accentTealHex),
        statusSuccess: Color(hex: LightTokens.statusSuccessHex),
        statusInfo: Color(hex: LightTokens.statusInfoHex),
        statusWarning: Color(hex: LightTokens.statusWarningHex),
        statusError: Color(hex: LightTokens.statusErrorHex),
        tabActiveIcon: Color(hex: LightTokens.tabActiveIconHex)
    )
}
