//
//  UITestTokens.swift
//  agentic-factoryUITests
//  Core
//  Единый источник истины для идентификаторов доступности и таймаутов в UI-тестах (Zero Magic Strings / Numbers)
//
//  Created by Виталий Шпаковский on 29/10/2026.
//

import Foundation

/// Строго типизированные идентификаторы элементов и таймауты ожидания для XCUITest.
enum UITestTokens {
    // Таймауты ожидания элементов на экране (Zero Magic Numbers)
    static let launchWaitTimeout: TimeInterval = 3.0
    static let transitionWaitTimeout: TimeInterval = 2.0

    // Идентификаторы доступности (синхронизированы с AppAccessibilityIDs)
    enum IDs {
        static let toggleSidebarButton = "toolbar.toggleSidebar"
        static let moveSidebarButton = "toolbar.moveSidebar"

        static let newConversationButton = "sidebar.newConversation"
        static let compactSearchButton = "sidebar.compactSearch"
        static let searchField = "sidebar.searchField"
        static let clearSearchButton = "sidebar.clearSearch"

        static let projectsSectionHeader = "sidebar.section.projects"
        static let conversationsSectionHeader = "sidebar.section.conversations"

        static let settingsButton = "sidebar.settings"
        static let settingsCloseButton = "settings.close"
    }

    // Заголовки элементов интерфейса
    enum Titles {
        static let projectsSection = "Projects"
    }

    // Предустановленные предикаты XCUITest
    enum Predicates {
        static let doesNotExist = "exists == false"
    }
}
