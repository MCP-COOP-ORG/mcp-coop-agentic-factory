// ABOUTME: DesignSystem/Tokens/Themes/BlueprintTheme.swift
// ROLE: Пресет тёмной чертёжно-сланцевой палитры MCP COOP (#16202A + спокойный голубой акцент и контрастный текст).
// BOUNDARIES: Содержит исключительно цветовые константы тёмной палитры Blueprint без логики отображения.
// CONTEXT: Тёмный пресет ThemePalette.blueprint для SystemAppearanceObserver и переключателя тем DesignSystem.

import SwiftUI

package extension ThemePalette {
    private enum BlueprintTokens {
        static let id = "blueprint"

        static let surfaceWindowHex: UInt32 = 0x16202A
        static let surfaceContentHex: UInt32 = 0x1C2834
        static let surfaceElevatedHex: UInt32 = 0x243342
        static let surfaceInputHex: UInt32 = 0x121B24
        static let surfaceHoverOpacity: Double = 0.075
        static let surfaceSelectedOpacity: Double = 0.18

        static let textPrimaryHex: UInt32 = 0xE6EFF6
        static let textSecondaryHex: UInt32 = 0xA8BACB
        static let textMutedHex: UInt32 = 0x859BAE
        static let textOnAccentHex: UInt32 = 0x0C151D

        static let borderTintHex: UInt32 = 0xA8C4DC
        static let borderSubtleOpacity: Double = 0.15
        static let borderHoverOpacity: Double = 0.30
        static let dividerHex: UInt32 = 0x2D3F50
        static let cardShadowHex: UInt32 = 0x070E14

        static let accentPrimaryHex: UInt32 = 0x64B0D6
        static let accentVioletHex: UInt32 = 0xB29DF8
        static let accentTealHex: UInt32 = 0x4FD4C2
        static let statusSuccessHex: UInt32 = 0x5BD28C
        static let statusInfoHex: UInt32 = 0x72C2F6
        static let statusWarningHex: UInt32 = 0xF0C05A
        static let statusErrorHex: UInt32 = 0xF6847C
        static let tabActiveIconHex: UInt32 = 0x64B0D6
    }

    /// Тёмная чертёжно-сланцевая тема (`#16202A` + акцент `#64B0D6`).
    static let blueprint = ThemePalette(
        id: BlueprintTokens.id,
        colorScheme: .dark,
        backgroundPatternAssetName: AppBackgroundAssetTokens.darkPatternName,
        surfaceWindow: Color(hex: BlueprintTokens.surfaceWindowHex),
        surfaceContent: Color(hex: BlueprintTokens.surfaceContentHex),
        surfaceElevated: Color(hex: BlueprintTokens.surfaceElevatedHex),
        surfaceInput: Color(hex: BlueprintTokens.surfaceInputHex),
        surfaceHover: Color(hex: BlueprintTokens.textPrimaryHex, opacity: BlueprintTokens.surfaceHoverOpacity),
        surfaceSelected: Color(hex: BlueprintTokens.accentPrimaryHex, opacity: BlueprintTokens.surfaceSelectedOpacity),
        textPrimary: Color(hex: BlueprintTokens.textPrimaryHex),
        textSecondary: Color(hex: BlueprintTokens.textSecondaryHex),
        textMuted: Color(hex: BlueprintTokens.textMutedHex),
        textOnAccent: Color(hex: BlueprintTokens.textOnAccentHex),
        borderStrong: Color(hex: BlueprintTokens.textPrimaryHex),
        borderSubtle: Color(hex: BlueprintTokens.borderTintHex, opacity: BlueprintTokens.borderSubtleOpacity),
        borderHover: Color(hex: BlueprintTokens.borderTintHex, opacity: BlueprintTokens.borderHoverOpacity),
        divider: Color(hex: BlueprintTokens.dividerHex),
        cardShadowColor: Color(hex: BlueprintTokens.cardShadowHex),
        modalBackdrop: Color(hex: BlueprintTokens.cardShadowHex, opacity: DSOpacity.modalBackdrop),
        accentPrimary: Color(hex: BlueprintTokens.accentPrimaryHex),
        accentViolet: Color(hex: BlueprintTokens.accentVioletHex),
        accentTeal: Color(hex: BlueprintTokens.accentTealHex),
        statusSuccess: Color(hex: BlueprintTokens.statusSuccessHex),
        statusInfo: Color(hex: BlueprintTokens.statusInfoHex),
        statusWarning: Color(hex: BlueprintTokens.statusWarningHex),
        statusError: Color(hex: BlueprintTokens.statusErrorHex),
        tabActiveIcon: Color(hex: BlueprintTokens.tabActiveIconHex)
    )
}
