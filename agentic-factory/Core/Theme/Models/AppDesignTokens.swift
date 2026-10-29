//
//  AppDesignTokens.swift
//  MCP Coop: Agentic Factory
//  Core/Theme/Models
//  Единый источник истины для SF-символов, текстов интерфейса, горячих клавиш, идентификаторов доступности и анимаций (Zero Magic Strings / Numbers)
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
    public static let conversations = "bubble.left.and.bubble.right"
    public static let settings = "gearshape"
}

/// Строго типизированные текстовые константы и подсказки (Tooltips) интерфейса.
public enum AppStrings: Sendable {
    public static let appTitle = "MCP Coop: Agentic Factory"
    public static let detailEmptyPrompt = "Select an item"

    // Sidebar Actions
    public static let newConversationTitle = "New Conversation"
    public static let newConversationTooltip = "New Conversation ⌘N"

    public static let searchPlaceholder = "Search"
    public static let searchTooltip = "Search Conversations ⌘F"
    public static let clearSearchTooltip = "Clear Search"

    // Toolbar Tooltips
    public static let expandSidebarTooltip = "Expand Sidebar ⌘⌃S"
    public static let collapseSidebarTooltip = "Collapse Sidebar ⌘⌃S"
    public static let moveSidebarToLeftTooltip = "Move Sidebar to Left ⌘⇧S"
    public static let moveSidebarToRightTooltip = "Move Sidebar to Right ⌘⇧S"

    // Sections
    public static let projectsSectionTitle = "Projects"
    public static let conversationsSectionTitle = "Conversations"
    public static let filterProjectsTooltip = "Filter Projects ⌘⇧F"
    public static let newProjectTooltip = "New Project ⌘⇧N"

    // Settings
    public static let settingsTitle = "Settings"
    public static let settingsTooltip = "Settings ⌘,"
    public static let closeModalTooltip = "Close Esc"

    // Themes
    public static let themeSystemId = "system"
    public static let themeSystemTitle = "System Auto"
    public static let themeWarmGraphiteId = "warmGraphite"
    public static let themeWarmGraphiteTitle = "Warm Graphite (Dark)"
    public static let themeWarmGraphiteDisplayName = "Warm Graphite"
    public static let themeLightId = "light"
    public static let themeLightTitle = "Light Minimal"
}

/// Стабильные идентификаторы элементов для UI-тестирования (XCUITest) и Accessibility.
public enum AppAccessibilityIDs: Sendable {
    public static let toggleSidebarButton = "toolbar.toggleSidebar"
    public static let moveSidebarButton = "toolbar.moveSidebar"

    public static let newConversationButton = "sidebar.newConversation"
    public static let compactSearchButton = "sidebar.compactSearch"
    public static let searchField = "sidebar.searchField"
    public static let clearSearchButton = "sidebar.clearSearch"

    public static let projectsSectionHeader = "sidebar.section.projects"
    public static let conversationsSectionHeader = "sidebar.section.conversations"

    public static let settingsButton = "sidebar.settings"
    public static let settingsModal = "settings.modal"
    public static let settingsCloseButton = "settings.close"
}

/// Единый реестр клавиатурных сочетаний приложения.
public enum AppShortcuts: Sendable {
    public static let toggleSidebarKey: KeyEquivalent = "s"
    public static let newConversationKey: KeyEquivalent = "n"
    public static let searchKey: KeyEquivalent = "f"
    public static let settingsKey: KeyEquivalent = ","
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
