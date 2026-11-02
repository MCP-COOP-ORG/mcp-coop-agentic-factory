//
//  ThemeManager.swift
//  MCP Coop: Agentic Factory
//  Core/Theme/Manager
//  Единый источник истины для управления темой с авто-переключением под систему и сохранением в профиль
//

import SwiftUI
#if os(macOS)
import AppKit
#endif

/// Менеджер тем приложения на базе современного макроса @Observable.
/// Отслеживает реальную системную тему macOS (`NSApp.effectiveAppearance`) независимо от переопределений `.preferredColorScheme`
/// и сохраняет выбранный режим темы через `AppProfileStoring`.
@MainActor
@Observable
public final class ThemeManager {
    public static let shared = ThemeManager(profileStore: AppProfileStore.shared)

    private let profileStore: (any AppProfileStoring)?
#if os(macOS)
    private var appearanceObservation: NSKeyValueObservation?
#endif

    /// Реальная системная схема macOS (Dark / Light), не подверженная влиянию `.preferredColorScheme` внутри иерархии View.
    public var systemColorScheme: ColorScheme

    public var currentType: ThemeType {
        didSet {
            profileStore?.themeType = currentType
        }
    }

    /// Активная палитра темы с учётом `currentType` и актуальной системной схемы `systemColorScheme`.
    public var activePalette: any ThemePalette {
        palette(for: systemColorScheme)
    }

    public init(
        profileStore: (any AppProfileStoring)? = nil,
        defaultType: ThemeType = .system,
        initialSystemColorScheme: ColorScheme? = nil
    ) {
        self.profileStore = profileStore
        self.currentType = profileStore?.themeType ?? defaultType
        self.systemColorScheme = initialSystemColorScheme ?? Self.resolveSystemColorScheme()
        startObservingSystemAppearance()
    }

    /// Возвращает активную палитру в зависимости от выбранного режима и переданной системной схемы.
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

    // MARK: - Отслеживание системной темы macOS

    private static func resolveSystemColorScheme() -> ColorScheme {
#if os(macOS)
        if let app = NSApp {
            let bestMatch = app.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua])
            return bestMatch == .darkAqua ? .dark : .light
        }
#endif
        return .dark
    }

    private func startObservingSystemAppearance() {
#if os(macOS)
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
#endif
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

    /// Единый модификатор окружения темы, локали и цветовой схемы для корневых и модальных представлений (`100% DRY`).
    func appAppearanceEnvironment(palette: any ThemePalette, locale: Locale) -> some View {
        self
            .appTheme(palette)
            .environment(\.locale, locale)
            .preferredColorScheme(palette.colorScheme)
    }
}
