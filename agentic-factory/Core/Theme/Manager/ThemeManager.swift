//
//  ThemeManager.swift
//  MCP Coop: Agentic Factory
//  Core/Theme/Manager
//  Single Source of Truth for App Theming with System Auto-Switching
//

import SwiftUI

@Observable
public final class ThemeManager {
    public static let shared = ThemeManager()

    public var currentType: ThemeType = .system

    public init(defaultType: ThemeType = .system) {
        self.currentType = defaultType
    }

    public func palette(for colorScheme: ColorScheme) -> any ThemePalette {
        switch currentType {
        case .system:
            return colorScheme == .light ? LightTheme() : WarmGraphiteTheme()
        case .warmGraphite:
            return WarmGraphiteTheme()
        case .light:
            return LightTheme()
        }
    }
}

// MARK: - SwiftUI Environment Integration
private struct ThemeEnvironmentKey: EnvironmentKey {
    static let defaultValue: any ThemePalette = WarmGraphiteTheme()
}

public extension EnvironmentValues {
    var theme: any ThemePalette {
        get { self[ThemeEnvironmentKey.self] }
        set { self[ThemeEnvironmentKey.self] = newValue }
    }
}

public extension View {
    func appTheme(_ theme: any ThemePalette) -> some View {
        environment(\.theme, theme)
    }
}
