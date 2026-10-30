//
//  AppDesignTokens.swift
//  MCP Coop: Agentic Factory
//  Core/Theme/Models
//  Визуальные дизайн-токены приложения: иконки SF Symbols и кривые анимаций (Zero Magic Strings / Numbers)
//

import SwiftUI

/// Строго типизированные системные иконки SF Symbols.
public enum AppSymbols: Sendable {
    public static let sidebarLeading = "sidebar.left"
    public static let sidebarTrailing = "sidebar.right"
    public static let moveSidebarToLeading = "rectangle.lefthalf.inset.filled.arrow.left"
    public static let moveSidebarToTrailing = "rectangle.righthalf.inset.filled.arrow.right"

    public static let newConversation = "square.and.pencil"
    public static let search = "magnifyingglass"
    public static let clearText = "xmark.circle.fill"
    public static let close = "xmark"

    public static let chevronRight = "chevron.right"
    public static let filter = "line.3.horizontal.decrease"
    public static let newFolder = "folder.badge.plus"
    public static let plus = "plus"

    public static let folder = "folder"
    public static let workspace = "square.grid.2x2"
    public static let conversations = "bubble.left.and.bubble.right"
    public static let settings = "gearshape"

    // Иконки вкладок верхней секции рабочей области (Workspace Top Tabs)
    public static let tabPipeline = "point.3.connected.trianglepath.dotted"
    public static let tabHarness = "wrench.and.screwdriver"
    public static let tabContext = "square.stack.3d.up"

    // Иконки композера ввода промпта агента (Workspace Prompt Composer)
    public static let promptVoiceInput = "mic"
    public static let promptSend = "arrow.right"

    // Иконки вкладок панели инспектора (Inspector Tabs: Logs / Changes / Artifacts)
    public static let tabLogs = "list.bullet.rectangle"
    public static let tabChanges = "plus.forwardslash.minus"
    public static let tabArtifacts = "cube.box"

    // Иконки режимов темы оформления (Settings -> Appearance)
    public static let themeSystem = "display"
    public static let themeLight = "sun.max"
    public static let themeDark = "moon"
}

/// Единые кривые и длительности анимаций приложения (Zero Magic Numbers).
public enum AppAnimations: Sendable {
    /// Плавная пружинная анимация переключения панелей и секций.
    public static let sidebarTransition: Animation = .snappy(duration: 0.22, extraBounce: 0)
    /// Быстрая анимация очистки поля ввода и микровзаимодействий.
    public static let microInteraction: Animation = .easeInOut(duration: 0.15)
    /// Угол поворота шеврона в закрытом состоянии.
    public static let chevronCollapsedDegrees: Double = 0
    /// Угол поворота шеврона в раскрытом состоянии.
    public static let chevronExpandedDegrees: Double = 90
}
