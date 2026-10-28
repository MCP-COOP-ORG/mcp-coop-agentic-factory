//
//  ThemePalette.swift
//  MCP Coop: Agentic Factory
//  Core/Theme/Models
//  Semantic Design Tokens Contract (SOLID / DRY)
//

import SwiftUI

public protocol ThemePalette: Sendable {
    var id: String { get }
    var displayName: String { get }
    var colorScheme: ColorScheme { get }

    // Surfaces
    var surfaceWindow: Color { get }
    var surfaceSidebar: Color { get }
    var surfaceContent: Color { get }
    var surfaceHover: Color { get }

    // Text & Icons
    var textPrimary: Color { get }
    var textSecondary: Color { get }
    var textMuted: Color { get }

    // Borders & Dividers
    var borderSubtle: Color { get }
    var divider: Color { get }

    // Constants & Metrics
    var dimensions: ThemeDimensions { get }
    var typography: ThemeTypography { get }
}

public struct ThemeDimensions: Sendable {
    public let sidebarMinWidth: CGFloat
    public let sidebarIdealWidth: CGFloat
    public let buttonCornerRadius: CGFloat
    public let windowCornerRadius: CGFloat
    public let settingsCornerRadius: CGFloat

    // Settings Modal layout tokens
    public let settingsParentScale: CGFloat
    public let settingsLeftColumnRatio: CGFloat
    public let settingsMinWidth: CGFloat
    public let settingsMinHeight: CGFloat

    public static let standard = ThemeDimensions(
        sidebarMinWidth: 180,
        sidebarIdealWidth: 200,
        buttonCornerRadius: 6,
        windowCornerRadius: 12,
        settingsCornerRadius: 12,
        settingsParentScale: 0.80,
        settingsLeftColumnRatio: 0.20,
        settingsMinWidth: 640,
        settingsMinHeight: 440
    )
}

public struct ThemeTypography: Sendable {
    public let windowTitle: Font
    public let sectionHeader: Font
    public let body: Font
    public let caption: Font

    public static let standard = ThemeTypography(
        windowTitle: .system(size: 11.5, weight: .semibold),
        sectionHeader: .system(size: 12, weight: .semibold),
        body: .system(size: 13, weight: .regular),
        caption: .system(size: 11, weight: .regular)
    )
}
