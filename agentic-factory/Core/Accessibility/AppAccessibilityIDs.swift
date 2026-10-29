//
//  AppAccessibilityIDs.swift
//  MCP Coop: Agentic Factory
//  Core/Accessibility
//  Стабильные идентификаторы элементов интерфейса для Accessibility и UI-тестирования (XCUITest)
//

import Foundation

/// Стабильные идентификаторы элементов для UI-тестирования (XCUITest) и Accessibility.
/// Не зависят от локализации и визуальной темы оформления.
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
