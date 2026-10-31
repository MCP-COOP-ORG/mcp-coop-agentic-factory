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

    // MARK: - Основная рабочая сцена (Workspace & Inspector)
    public static let workspaceTitle = "workspace.title"
    public static let workspaceTopTabPicker = "workspace.top.tabPicker"
    public static let workspaceTabPipeline = "workspace.tab.pipeline"
    public static let workspaceTabHarness = "workspace.tab.harness"
    public static let workspaceTabContext = "workspace.tab.context"
    public static let workspaceTopArea = "workspace.top.area"
    public static let workspaceSectionDivider = "workspace.section.divider"
    public static let workspaceBottomArea = "workspace.bottom.area"

    // MARK: - Область вывода текста диалога агента (Workspace Agent Output Stream)
    public static let workspaceOutputScrollView = "workspace.output.scrollView"
    public static let workspaceOutputEmptyState = "workspace.output.emptyState"
    public static let workspaceOutputMessageList = "workspace.output.messageList"
    public static let workspaceOutputMessagePrefix = "workspace.output.message."

    // MARK: - Композер ввода промпта агента внизу Workspace
    public static let workspacePromptContainer = "workspace.prompt.container"
    public static let workspacePromptInput = "workspace.prompt.input"
    public static let workspacePromptAccessoryBar = "workspace.prompt.accessoryBar"
    public static let workspacePromptVoiceButton = "workspace.prompt.voiceButton"
    public static let workspacePromptVoiceRecordingIndicator = "workspace.prompt.voiceRecordingIndicator"
    public static let workspacePromptSendButton = "workspace.prompt.sendButton"

    public static let inspectorTabPicker = "inspector.tabPicker"
    public static let inspectorTabLogs = "inspector.tab.logs"
    public static let inspectorTabChanges = "inspector.tab.changes"
    public static let inspectorTabArtifacts = "inspector.tab.artifacts"
    public static let inspectorContainer = "inspector.container"

    public static let settingsButton = "sidebar.settings"
    public static let settingsModal = "settings.modal"
    public static let settingsCloseButton = "settings.close"

    // MARK: - Подгруппы бокового меню модального окна Settings
    public static let settingsGroupHeaderSettings = "settings.group.settings"
    public static let settingsGroupHeaderProjects = "settings.group.projects"
    public static let settingsGroupHeaderNotInProject = "settings.group.notInProject"
    public static let settingsGroupEmptyPlaceholder = "settings.group.emptyPlaceholder"

    // MARK: - Навигация и контент модального окна Settings
    public static let settingsNavGeneral = "settings.nav.general"
    public static let settingsGeneralTitle = "settings.general.title"

    public static let settingsNavAppearance = "settings.nav.appearance"
    public static let settingsAppearanceTitle = "settings.appearance.title"
    public static let settingsThemePicker = "settings.appearance.themePicker"
    public static let settingsThemeSystemButton = "settings.theme.system"
    public static let settingsThemeLightButton = "settings.theme.light"
    public static let settingsThemeWarmGraphiteButton = "settings.theme.warmGraphite"
    public static let settingsLanguagePicker = "settings.appearance.languagePicker"

    public static let settingsNavConversations = "settings.nav.conversations"
    public static let settingsConversationsTitle = "settings.conversations.title"
}
