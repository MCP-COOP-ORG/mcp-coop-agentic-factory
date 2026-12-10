// ABOUTME: DesignSystem/Tokens/Themes/ParchmentTheme.swift
// ROLE: Пресет тёплой чертёжно-пергаментной светлой палитры MCP COOP (#F3EDE0 + бирюзовый акцент и чернильный текст).
// BOUNDARIES: Содержит исключительно цветовые константы светлой палитры Parchment без логики отображения.
// CONTEXT: Светлый пресет ThemePalette.parchment для SystemAppearanceObserver и переключателя тем DesignSystem.

import SwiftUI

package extension ThemePalette {
    private enum ParchmentTokens {
        static let id = "parchment"

        static let surfaceWindowHex: UInt32 = 0xF1EAD9
        static let surfaceContentHex: UInt32 = 0xFAF7F0
        static let surfaceElevatedHex: UInt32 = 0xEFE9DC
        static let surfaceInputHex: UInt32 = 0xE8E1D1
        static let surfaceHoverOpacity: Double = 0.055
        static let surfaceSelectedOpacity: Double = 0.12

        static let textPrimaryHex: UInt32 = 0x1C2638
        static let textSecondaryHex: UInt32 = 0x545753
        static let textMutedHex: UInt32 = 0x68665E
        static let textOnAccentHex: UInt32 = 0xFAF7F0

        static let borderStrongHex: UInt32 = 0x1C2638
        static let borderSubtleOpacity: Double = 0.14
        static let borderHoverOpacity: Double = 0.30
        static let dividerHex: UInt32 = 0xD8D0BE
        static let cardShadowHex: UInt32 = 0x2B2418

        static let accentPrimaryHex: UInt32 = 0x0B726A
        static let accentVioletHex: UInt32 = 0x6547B8
        static let accentTealHex: UInt32 = 0x1B5E82
        static let statusSuccessHex: UInt32 = 0x13723E
        static let statusInfoHex: UInt32 = 0x1A5996
        static let statusWarningHex: UInt32 = 0x965705
        static let statusErrorHex: UInt32 = 0xBC322E
        static let tabActiveIconHex: UInt32 = 0x0B726A
    }

    /// Тёплая пергаментно-чертёжная светлая тема (`#F3EDE0` + бирюзовый акцент `#0B726A`).
    static let parchment = ThemePalette(
        id: ParchmentTokens.id,
        colorScheme: .light,
        backgroundPatternAssetName: AppBackgroundAssetTokens.lightPatternName,
        surfaceWindow: Color(hex: ParchmentTokens.surfaceWindowHex),
        surfaceContent: Color(hex: ParchmentTokens.surfaceContentHex),
        surfaceElevated: Color(hex: ParchmentTokens.surfaceElevatedHex),
        surfaceInput: Color(hex: ParchmentTokens.surfaceInputHex),
        surfaceHover: Color(hex: ParchmentTokens.textPrimaryHex, opacity: ParchmentTokens.surfaceHoverOpacity),
        surfaceSelected: Color(hex: ParchmentTokens.accentPrimaryHex, opacity: ParchmentTokens.surfaceSelectedOpacity),
        textPrimary: Color(hex: ParchmentTokens.textPrimaryHex),
        textSecondary: Color(hex: ParchmentTokens.textSecondaryHex),
        textMuted: Color(hex: ParchmentTokens.textMutedHex),
        textOnAccent: Color(hex: ParchmentTokens.textOnAccentHex),
        borderStrong: Color(hex: ParchmentTokens.borderStrongHex),
        borderSubtle: Color(hex: ParchmentTokens.borderStrongHex, opacity: ParchmentTokens.borderSubtleOpacity),
        borderHover: Color(hex: ParchmentTokens.borderStrongHex, opacity: ParchmentTokens.borderHoverOpacity),
        divider: Color(hex: ParchmentTokens.dividerHex),
        cardShadowColor: Color(hex: ParchmentTokens.cardShadowHex),
        modalBackdrop: Color(hex: ParchmentTokens.cardShadowHex, opacity: DSOpacity.modalBackdrop),
        accentPrimary: Color(hex: ParchmentTokens.accentPrimaryHex),
        accentViolet: Color(hex: ParchmentTokens.accentVioletHex),
        accentTeal: Color(hex: ParchmentTokens.accentTealHex),
        statusSuccess: Color(hex: ParchmentTokens.statusSuccessHex),
        statusInfo: Color(hex: ParchmentTokens.statusInfoHex),
        statusWarning: Color(hex: ParchmentTokens.statusWarningHex),
        statusError: Color(hex: ParchmentTokens.statusErrorHex),
        tabActiveIcon: Color(hex: ParchmentTokens.tabActiveIconHex)
    )
}
