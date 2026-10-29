//
//  ThemeManager.swift
//  MCP Coop: Agentic Factory
//  Core/Theme/Manager
//  Единый источник истины для управления темой с авто-переключением под систему
//

import SwiftUI

/// Менеджер тем приложения на базе современного макроса @Observable.
@MainActor
@Observable
public final class ThemeManager {
    public static let shared = ThemeManager()

    public var currentType: ThemeType = .system

    public init(defaultType: ThemeType = .system) {
        self.currentType = defaultType
    }

    /// Возвращает активную палитру в зависимости от выбранного режима и системной схемы.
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

// MARK: - Интеграция со SwiftUI Environment через макрос @Entry
public extension EnvironmentValues {
    /// Текущая палитра темы в окружении SwiftUI.
    @Entry var theme: any ThemePalette = WarmGraphiteTheme()
}

public extension View {
    /// Применяет выбранную палитру темы к иерархии представлений.
    func appTheme(_ theme: any ThemePalette) -> some View {
        environment(\.theme, theme)
    }
}
