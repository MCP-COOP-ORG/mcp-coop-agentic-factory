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

        static let detailProjectTitle = "detail.project.title"
        static let workspaceTopArea = "workspace.top.area"
        static let workspaceSectionDivider = "workspace.section.divider"
        static let workspaceBottomArea = "workspace.bottom.area"
        static let detailPipelineTitle = "detail.pipeline.title"
        static let detailPipelineContainer = "detail.pipeline.container"

        static let settingsButton = "sidebar.settings"
        static let settingsModal = "settings.modal"
        static let settingsCloseButton = "settings.close"

        static let settingsGroupHeaderSettings = "settings.group.settings"
        static let settingsGroupHeaderProjects = "settings.group.projects"
        static let settingsGroupHeaderNotInProject = "settings.group.notInProject"
        static let settingsGroupEmptyPlaceholder = "settings.group.emptyPlaceholder"

        static let settingsNavGeneral = "settings.nav.general"
        static let settingsGeneralTitle = "settings.general.title"

        static let settingsNavAppearance = "settings.nav.appearance"
        static let settingsAppearanceTitle = "settings.appearance.title"
        static let settingsThemeSystemButton = "settings.theme.system"
        static let settingsThemeLightButton = "settings.theme.light"
        static let settingsThemeWarmGraphiteButton = "settings.theme.warmGraphite"
        static let settingsLanguagePicker = "settings.appearance.languagePicker"

        static let settingsNavConversations = "settings.nav.conversations"
        static let settingsConversationsTitle = "settings.conversations.title"
    }

    // Заголовки элементов интерфейса
    enum Titles {
        static let projectsSection = "Projects"
        static let defaultProject = "Project-1"
        static let pipeline = "Pipeline"
    }

    // Предустановленные предикаты XCUITest
    enum Predicates {
        static let doesNotExist = "exists == false"
    }
}
