// ABOUTME: DesignSystem/Tokens/ThemePalette.swift
// ROLE: Компактная value-структура палитры темы, hex-инициализатор Color и ключи окружения SwiftUI Environment.
// BOUNDARIES: Запрещены рудиментарные токены «на вырост», экзистенциалы any ThemePalette и хардкод цветов во View.
// CONTEXT: Базовая модель темы в DesignSystem, передаваемая через EnvironmentValues.theme во все экраны и компоненты.

package import SwiftUI

/// Имена векторных SVG-паттернов фона в `DesignSystemAssets.xcassets` (`Bundle.module`).
package enum AppBackgroundAssetTokens {
    package static let lightPatternName = "MathBackgroundPatternLight"
    package static let darkPatternName = "MathBackgroundPatternDark"
}

/// Базовый набор семантических токенов темы окна `MCP COOP` (`Sendable` value-type без экзистенциалов).
package struct ThemePalette: Sendable, Equatable {
    private enum DefaultTokens {
        static let shadowHex: UInt32 = 0x000000
    }

    package let id: String
    package let colorScheme: ColorScheme
    package let backgroundPatternAssetName: String

    package let surfaceWindow: Color
    package let surfaceContent: Color
    package let textPrimary: Color
    package let textSecondary: Color
    package let borderSubtle: Color
    package let cardShadowColor: Color

    package init(
        id: String,
        colorScheme: ColorScheme,
        backgroundPatternAssetName: String,
        surfaceWindow: Color,
        surfaceContent: Color,
        textPrimary: Color,
        textSecondary: Color,
        borderSubtle: Color,
        cardShadowColor: Color = Color(hex: DefaultTokens.shadowHex)
    ) {
        self.id = id
        self.colorScheme = colorScheme
        self.backgroundPatternAssetName = backgroundPatternAssetName
        self.surfaceWindow = surfaceWindow
        self.surfaceContent = surfaceContent
        self.textPrimary = textPrimary
        self.textSecondary = textSecondary
        self.borderSubtle = borderSubtle
        self.cardShadowColor = cardShadowColor
    }
}

package extension Color {
    /// Создаёт цвет из 24-битного шестнадцатеричного числа (`0xRRGGBB`) с опциональной прозрачностью.
    init(hex: UInt32, opacity: Double = 1.0) {
        let red = Double((hex >> 16) & 0xFF) / 255.0
        let green = Double((hex >> 8) & 0xFF) / 255.0
        let blue = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: opacity)
    }
}

package extension EnvironmentValues {
    /// Активная палитра темы в окружении SwiftUI.
    @Entry var theme: ThemePalette = .warmGraphite
}

package extension View {
    /// Устанавливает палитру темы, локаль и системную цветовую схему для корневого окна и модалок.
    func appAppearanceEnvironment(palette: ThemePalette, locale: Locale) -> some View {
        self
            .environment(\.theme, palette)
            .environment(\.locale, locale)
            .preferredColorScheme(palette.colorScheme)
    }
}
