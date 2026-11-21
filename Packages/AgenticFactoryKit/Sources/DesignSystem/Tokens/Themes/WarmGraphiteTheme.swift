// ABOUTME: DesignSystem/Tokens/Themes/WarmGraphiteTheme.swift
// ROLE: Пресет тёмной графитовой палитры оформления окна MCP COOP (#272822 + math_dark.svg).
// BOUNDARIES: Содержит исключительно цветовые константы тёмной темы без логики отображения.
// CONTEXT: Тёмный пресет ThemePalette.warmGraphite для SystemAppearanceObserver и компонентов DesignSystem.

import SwiftUI

package extension ThemePalette {
    private enum WarmGraphiteTokens {
        static let id = "warmGraphite"

        static let surfaceWindowHex: UInt32 = 0x272822
        static let surfaceContentHex: UInt32 = 0x272824
        static let surfaceElevatedHex: UInt32 = 0x30322C
        static let surfaceInputHex: UInt32 = 0x1E1F1C
        static let surfaceHoverOpacity: Double = 0.07
        static let surfaceSelectedOpacity: Double = 0.18

        static let whiteHex: UInt32 = 0xFFFFFF
        static let textSecondaryOpacity: Double = 0.62
        static let textMutedOpacity: Double = 0.40
        static let textOnAccentHex: UInt32 = 0x101518

        static let borderSubtleOpacity: Double = 0.12
        static let borderHoverOpacity: Double = 0.28
        static let dividerHex: UInt32 = 0x3A3C36
        static let cardShadowHex: UInt32 = 0x000000

        static let accentPrimaryHex: UInt32 = 0x5B93B6
        static let accentVioletHex: UInt32 = 0xA78BFA
        static let accentTealHex: UInt32 = 0x2DD4BF
        static let statusSuccessHex: UInt32 = 0x4AC97E
        static let statusInfoHex: UInt32 = 0x5EA8F8
        static let statusWarningHex: UInt32 = 0xEEB648
        static let statusErrorHex: UInt32 = 0xF2645C
        static let tabActiveIconHex: UInt32 = 0x0A84FF
    }

    /// Тёмная графитовая тема по умолчанию (`#272822` + `MathBackgroundPatternDark`).
    static let warmGraphite = ThemePalette(
        id: WarmGraphiteTokens.id,
        colorScheme: .dark,
        backgroundPatternAssetName: AppBackgroundAssetTokens.darkPatternName,
        surfaceWindow: Color(hex: WarmGraphiteTokens.surfaceWindowHex),
        surfaceContent: Color(hex: WarmGraphiteTokens.surfaceContentHex),
        surfaceElevated: Color(hex: WarmGraphiteTokens.surfaceElevatedHex),
        surfaceInput: Color(hex: WarmGraphiteTokens.surfaceInputHex),
        surfaceHover: Color(hex: WarmGraphiteTokens.whiteHex, opacity: WarmGraphiteTokens.surfaceHoverOpacity),
        surfaceSelected: Color(
            hex: WarmGraphiteTokens.accentPrimaryHex,
            opacity: WarmGraphiteTokens.surfaceSelectedOpacity
        ),
        textPrimary: Color(hex: WarmGraphiteTokens.whiteHex),
        textSecondary: Color(hex: WarmGraphiteTokens.whiteHex, opacity: WarmGraphiteTokens.textSecondaryOpacity),
        textMuted: Color(hex: WarmGraphiteTokens.whiteHex, opacity: WarmGraphiteTokens.textMutedOpacity),
        textOnAccent: Color(hex: WarmGraphiteTokens.textOnAccentHex),
        borderStrong: Color(hex: WarmGraphiteTokens.whiteHex),
        borderSubtle: Color(hex: WarmGraphiteTokens.whiteHex, opacity: WarmGraphiteTokens.borderSubtleOpacity),
        borderHover: Color(hex: WarmGraphiteTokens.whiteHex, opacity: WarmGraphiteTokens.borderHoverOpacity),
        divider: Color(hex: WarmGraphiteTokens.dividerHex),
        cardShadowColor: Color(hex: WarmGraphiteTokens.cardShadowHex),
        modalBackdrop: Color(hex: WarmGraphiteTokens.cardShadowHex, opacity: DSOpacity.modalBackdrop),
        accentPrimary: Color(hex: WarmGraphiteTokens.accentPrimaryHex),
        accentViolet: Color(hex: WarmGraphiteTokens.accentVioletHex),
        accentTeal: Color(hex: WarmGraphiteTokens.accentTealHex),
        statusSuccess: Color(hex: WarmGraphiteTokens.statusSuccessHex),
        statusInfo: Color(hex: WarmGraphiteTokens.statusInfoHex),
        statusWarning: Color(hex: WarmGraphiteTokens.statusWarningHex),
        statusError: Color(hex: WarmGraphiteTokens.statusErrorHex),
        tabActiveIcon: Color(hex: WarmGraphiteTokens.tabActiveIconHex)
    )
}
