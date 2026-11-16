// ABOUTME: DesignSystem/Tokens/SystemAppearanceObserver.swift
// ROLE: KVO-наблюдатель системной темы macOS (NSApp.effectiveAppearance) и резолвер активной палитры по AppThemeMode.
// BOUNDARIES: Запрещена запись в UserDefaults/профиль напрямую — источник выбора режима темы живёт в SettingsStore.
// CONTEXT: Связывает системную тему AppKit с выбором AppThemeMode для вычисления активной ThemePalette.

internal import AppKit
package import Domain
import Foundation
package import Observation
package import SwiftUI

/// Реактивный наблюдатель реальной системной схемы macOS (`Dark` / `Light`), не подверженный циклам `.preferredColorScheme`.
@Observable
package final class SystemAppearanceObserver {
    @ObservationIgnored private var appearanceObservation: NSKeyValueObservation?

    /// Текущая системная схема macOS (`NSApp.effectiveAppearance`).
    package var systemColorScheme: ColorScheme

    package init(initialSystemColorScheme: ColorScheme? = nil) {
        self.systemColorScheme = initialSystemColorScheme ?? Self.resolveSystemColorScheme()
        startObservingSystemAppearance()
    }

    /// Вычисляет активную палитру `ThemePalette` для переданного `AppThemeMode` из настроек.
    package func resolvedPalette(for mode: AppThemeMode) -> ThemePalette {
        switch mode {
        case .system:
            return systemColorScheme == .light ? .light : .warmGraphite
        case .light:
            return .light
        case .dark:
            return .warmGraphite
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
