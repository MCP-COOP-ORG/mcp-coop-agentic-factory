// ABOUTME: DesignSystem/Tokens/SystemAppearanceObserver.swift
// ROLE: KVO-наблюдатель системной темы macOS (NSApp.effectiveAppearance) и резолвер активной палитры по AppThemeMode.
// BOUNDARIES: Запрещена запись в UserDefaults/профиль напрямую — источник выбора режима темы живёт в SettingsStore.
// CONTEXT: Связывает системную тему AppKit с выбором AppThemeMode для вычисления активной ThemePalette.

package import Domain
package import Observation
package import SwiftUI
internal import AppKit
import Foundation

/// Реактивный наблюдатель реальной системной схемы macOS (`Dark` / `Light`), не подверженный циклам
/// `.preferredColorScheme`.
@Observable
package final class SystemAppearanceObserver {
    @ObservationIgnored private var appearanceObservation: NSKeyValueObservation?

    /// Текущая системная схема macOS (`NSApp.effectiveAppearance`).
    package var systemColorScheme: ColorScheme

    package init(initialSystemColorScheme: ColorScheme? = nil) {
        self.systemColorScheme = initialSystemColorScheme ?? Self.resolveSystemColorScheme()
        startObservingSystemAppearance()
    }

    /// Вычисляет активную палитру `ThemePalette` для переданного режима и выбранных светлого/тёмного вариантов.
    package func resolvedPalette(
        for mode: AppThemeMode,
        lightVariant: AppLightThemeVariant = .defaultValue,
        darkVariant: AppDarkThemeVariant = .defaultValue
    ) -> ThemePalette {
        switch mode {
        case .system:
            systemColorScheme == .light
                ? ThemePalette.lightPalette(for: lightVariant)
                : ThemePalette.darkPalette(for: darkVariant)
        case .light:
            ThemePalette.lightPalette(for: lightVariant)
        case .dark:
            ThemePalette.darkPalette(for: darkVariant)
        }
    }

    private static func resolveSystemColorScheme() -> ColorScheme {
        guard let app = NSApp else { return .dark }
        let bestMatch = app.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua])
        return bestMatch == .darkAqua ? .dark : .light
    }

    private func startObservingSystemAppearance() {
        guard let app = NSApp else { return }
        appearanceObservation = app.observe(\.effectiveAppearance, options: [.new]) { [weak self] _, _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let resolved = Self.resolveSystemColorScheme()
                if self.systemColorScheme != resolved {
                    self.systemColorScheme = resolved
                }
            }
        }
    }
}
