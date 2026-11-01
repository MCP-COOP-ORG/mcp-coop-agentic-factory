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
    public static let workspaceAgentsPanel = "workspace.top.agentsPanel"
    public static let workspaceAgentsHeader = "workspace.top.agentsHeader"
    public static let workspaceAgentsPanelDivider = "workspace.top.agentsDivider"
    public static let workspaceAgentRowPrefix = "workspace.top.agent."
    public static let workspaceTopColumnsContainer = "workspace.top.columnsContainer"
    public static let workspaceTopColumnPrefix = "workspace.top.column."
    public static let workspaceSectionDivider = "workspace.section.divider"
    public static let workspaceSectionDividerAgentBadge = "workspace.section.divider.agentBadge"
    public static let workspaceBottomArea = "workspace.bottom.area"

    /// Детерминированный идентификатор строки агента в левой панели `Agents` (`workspace.top.agent.MA`, `workspace.top.agent.SA-1` и т.д.).
    public static func workspaceAgentRow(for code: String) -> String {
        "\(workspaceAgentRowPrefix)\(code)"
    }

    /// Детерминированный идентификатор колонки в правой части верхней секции `Workspace` (`workspace.top.column.0` и т.д.).
    public static func workspaceTopColumn(index: Int) -> String {
        "\(workspaceTopColumnPrefix)\(index)"
    }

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

    // MARK: - Панель инспектора и модульные вкладки (Inspector: Logs / Changes / Artifacts)
    public static let inspectorTabPicker = "inspector.tabPicker"
    public static let inspectorTabLogs = "inspector.tab.logs"
    public static let inspectorTabChanges = "inspector.tab.changes"
    public static let inspectorTabArtifacts = "inspector.tab.artifacts"
    public static let inspectorContainer = "inspector.container"

    public static let inspectorLogsSortBar = "inspector.logs.sortBar"
    public static let inspectorLogsSortAll = "inspector.logs.sort.all"
    public static let inspectorLogsSortSuccess = "inspector.logs.sort.success"
    public static let inspectorLogsSortInfo = "inspector.logs.sort.info"
    public static let inspectorLogsSortWarning = "inspector.logs.sort.warning"
    public static let inspectorLogsSortError = "inspector.logs.sort.error"
    public static let inspectorLogsContent = "inspector.logs.content"
    public static let inspectorLogsScrollView = "inspector.logs.scrollView"
    public static let inspectorLogsRowPrefix = "inspector.logs.row."
    public static let inspectorLogsRowSuccess = "inspector.logs.row.success"
    public static let inspectorLogsRowInfo = "inspector.logs.row.info"
    public static let inspectorLogsRowWarning = "inspector.logs.row.warning"
    public static let inspectorLogsRowError = "inspector.logs.row.error"

    public static let inspectorChangesSortBar = "inspector.changes.sortBar"
    public static let inspectorChangesSortAll = "inspector.changes.sort.all"
    public static let inspectorChangesSortAdded = "inspector.changes.sort.added"
    public static let inspectorChangesSortModified = "inspector.changes.sort.modified"
    public static let inspectorChangesSortDeleted = "inspector.changes.sort.deleted"
    public static let inspectorChangesContent = "inspector.changes.content"
    public static let inspectorChangesScrollView = "inspector.changes.scrollView"
    public static let inspectorChangesDirectoryHeaderPrefix = "inspector.changes.directory."
    public static let inspectorChangesRowPrefix = "inspector.changes.row."
    public static let inspectorChangesRowAdded = "inspector.changes.row.added"
    public static let inspectorChangesRowModified = "inspector.changes.row.modified"
    public static let inspectorChangesRowDeleted = "inspector.changes.row.deleted"

    public static let inspectorArtifactsSortBar = "inspector.artifacts.sortBar"
    public static let inspectorArtifactsSortAll = "inspector.artifacts.sort.all"
    public static let inspectorArtifactsSortPlan = "inspector.artifacts.sort.plan"
    public static let inspectorArtifactsSortWalkthrough = "inspector.artifacts.sort.walkthrough"
    public static let inspectorArtifactsSortImage = "inspector.artifacts.sort.image"
    public static let inspectorArtifactsSortAttachment = "inspector.artifacts.sort.attachment"
    public static let inspectorArtifactsContent = "inspector.artifacts.content"
    public static let inspectorArtifactsScrollView = "inspector.artifacts.scrollView"
    public static let inspectorArtifactsGroupHeaderPrefix = "inspector.artifacts.group."
    public static let inspectorArtifactsRowPrefix = "inspector.artifacts.row."
    public static let inspectorArtifactsRowPlan = "inspector.artifacts.row.plan"
    public static let inspectorArtifactsRowWalkthrough = "inspector.artifacts.row.walkthrough"
    public static let inspectorArtifactsRowImage = "inspector.artifacts.row.image"
    public static let inspectorArtifactsRowAttachment = "inspector.artifacts.row.attachment"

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
