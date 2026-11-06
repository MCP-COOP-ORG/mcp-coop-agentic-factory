//
//  WorkspaceTerminalThemeAdapter.swift
//  MCP Coop: Agentic Factory
//  Features/WorkspaceTerminal/Models
//  Адаптер синхронизации тем оформления (WarmGraphiteTheme ↔ LightTheme) с нативным PTY-терминалом SwiftTerm (AC-6 / Zero Magic Numbers / SOLID)
//

import AppKit
import SwiftTerm
import SwiftUI

/// Адаптер динамического маппинга дизайн-токенов `ThemePalette` (`WarmGraphiteTheme` / `LightTheme`)
/// в цветовую схему, шрифт, курсор и 16-цветную ANSI-палитру `SwiftTerm.LocalProcessTerminalView` (`AC-6`).
@MainActor
public enum WorkspaceTerminalThemeAdapter {
    // MARK: - Именованные константы конвертации цветов (Zero Magic Numbers)

    /// Максимальное значение цветового канала `UInt16` в `SwiftTerm.Color` (`0...65535`).
    public static let colorChannelScale: CGFloat = 65535.0
    /// Нижняя граница нормализованного цветового канала (`0.0`).
    private static let minNormalizedChannel: CGFloat = 0.0
    /// Верхняя граница нормализованного цветового канала (`1.0`).
    private static let maxNormalizedChannel: CGFloat = 1.0

    // MARK: - Применение темы к экземпляру терминала (AC-6)

    /// Применяет актуальную палитру `theme` к `LocalProcessTerminalView` на лету без перезапуска шелла.
    public static func apply(theme: any ThemePalette, to terminalView: LocalProcessTerminalView) {
        let terminalFont = NSFont.monospacedSystemFont(
            ofSize: theme.dimensions.workspaceTerminalFontSize,
            weight: .regular
        )
        terminalView.font = terminalFont

        let backgroundNSColor = theme.resolvedSRGBNSColor(theme.surfaceSidebar)
        let foregroundNSColor = theme.resolvedSRGBNSColor(theme.textPrimary)

        terminalView.nativeBackgroundColor = backgroundNSColor
        terminalView.nativeForegroundColor = foregroundNSColor
        terminalView.caretColor = foregroundNSColor
        terminalView.installColors(makeANSIColors(for: theme))
        terminalView.needsDisplay = true
    }

    // MARK: - Генерация 16-цветной ANSI-палитры из семантических токенов темы

    /// Формирует массив из 16 цветов `SwiftTerm.Color` (8 базовых и 8 ярких ANSI-цветов),
    /// гармонично построенных из семантических цветов активной темы (`theme`).
    public static func makeANSIColors(for theme: any ThemePalette) -> [SwiftTerm.Color] {
        // Единый набор из 6 семантических ANSI-цветов (Red, Green, Yellow, Blue, Magenta, Cyan — 100% DRY)
        let chromaticANSIColors: [SwiftTerm.Color] = [
            makeSwiftTermColor(from: theme.statusError, theme: theme),
            makeSwiftTermColor(from: theme.statusSuccess, theme: theme),
            makeSwiftTermColor(from: theme.statusWarning, theme: theme),
            makeSwiftTermColor(from: theme.statusInfo, theme: theme),
            makeSwiftTermColor(from: theme.accentViolet, theme: theme),
            makeSwiftTermColor(from: theme.accentTeal, theme: theme)
        ]

        // 0..7: Базовые ANSI-цвета (Black, Red..Cyan, White)
        let normalColors = [makeSwiftTermColor(from: theme.surfaceWindow, theme: theme)]
            + chromaticANSIColors
            + [makeSwiftTermColor(from: theme.textSecondary, theme: theme)]

        // 8..15: Яркие ANSI-цвета (Bright Black, Bright Red..Cyan, Bright White)
        let brightColors = [makeSwiftTermColor(from: theme.textMuted, theme: theme)]
            + chromaticANSIColors
            + [makeSwiftTermColor(from: theme.textPrimary, theme: theme)]

        return normalColors + brightColors
    }

    // MARK: - Приватные утилиты конвертации в sRGB

    private static func makeSwiftTermColor(
        from swiftUIColor: SwiftUI.Color,
        theme: any ThemePalette
    ) -> SwiftTerm.Color {
        let srgb = theme.resolvedSRGBNSColor(swiftUIColor)
        var red: CGFloat = minNormalizedChannel
        var green: CGFloat = minNormalizedChannel
        var blue: CGFloat = minNormalizedChannel
        var alpha: CGFloat = maxNormalizedChannel
        srgb.getRed(&red, green: &green, blue: &blue, alpha: &alpha)

        return SwiftTerm.Color(
            red: scaledChannelValue(red),
            green: scaledChannelValue(green),
            blue: scaledChannelValue(blue)
        )
    }

    private static func scaledChannelValue(_ component: CGFloat) -> UInt16 {
        let clamped = min(maxNormalizedChannel, max(minNormalizedChannel, component))
        return UInt16((clamped * colorChannelScale).rounded())
    }
}
