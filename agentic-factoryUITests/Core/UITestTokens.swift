//
//  UITestTokens.swift
//  agentic-factoryUITests
//  Core
//  Единый источник истины для идентификаторов доступности и таймаутов в UI-тестах (Zero Magic Strings / Numbers)
//
//  Created by Виталий Шпаковский on 29/10/2026.
//

import CoreGraphics
import Foundation

/// Строго типизированные идентификаторы элементов и таймаутов ожидания для XCUITest.
enum UITestTokens {
    // Таймауты ожидания элементов на экране (Zero Magic Numbers)
    static let launchWaitTimeout: TimeInterval = 3.0
    static let transitionWaitTimeout: TimeInterval = 2.0

    // Геометрические пороги композера промпта и области вывода текста (Zero Magic Numbers)
    enum Metrics {
        static let workspaceAgentsPanelWidth: CGFloat = 250
        static let workspaceAgentsPanelWidthTolerance: CGFloat = 4
        static let promptInitialHeight: CGFloat = 100
        static let promptMaxHeight: CGFloat = 180
        static let promptHeightTolerance: CGFloat = 4
        static let outputVerticalSpacing: CGFloat = 30
        static let outputVerticalSpacingTolerance: CGFloat = 6
    }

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

        static let workspaceTitle = "workspace.title"
        static let workspaceTopTabPicker = "workspace.top.tabPicker"
        static let workspaceTabPipeline = "workspace.tab.pipeline"
        static let workspaceTabHarness = "workspace.tab.harness"
        static let workspaceTabContext = "workspace.tab.context"
        static let workspaceTopArea = "workspace.top.area"
        static let workspaceAgentsPanel = "workspace.top.agentsPanel"
        static let workspaceAgentsHeader = "workspace.top.agentsHeader"
        static let workspaceAgentsPanelDivider = "workspace.top.agentsDivider"
        static let workspaceAgentMain = "workspace.top.agent.MA"
        static let workspaceAgentSub1 = "workspace.top.agent.SA-1"
        static let workspaceAgentSub2 = "workspace.top.agent.SA-2"
        static let workspaceTopColumnsContainer = "workspace.top.columnsContainer"
        static let workspaceTopColumn0 = "workspace.top.column.0"
        static let workspaceTopColumn1 = "workspace.top.column.1"
        static let workspaceTopColumn2 = "workspace.top.column.2"
        static let workspaceSectionDivider = "workspace.section.divider"
        static let workspaceSectionDividerAgentBadge = "workspace.section.divider.agentBadge"
        static let workspaceBottomArea = "workspace.bottom.area"

        static let workspaceOutputScrollView = "workspace.output.scrollView"
        static let workspaceOutputEmptyState = "workspace.output.emptyState"
        static let workspaceOutputMessageList = "workspace.output.messageList"
        static let workspaceOutputMessagePrefix = "workspace.output.message."

        static let workspacePromptContainer = "workspace.prompt.container"
        static let workspacePromptInput = "workspace.prompt.input"
        static let workspacePromptAccessoryBar = "workspace.prompt.accessoryBar"
        static let workspacePromptVoiceButton = "workspace.prompt.voiceButton"
        static let workspacePromptVoiceRecordingIndicator = "workspace.prompt.voiceRecordingIndicator"
        static let workspacePromptSendButton = "workspace.prompt.sendButton"

        static let inspectorTabPicker = "inspector.tabPicker"
        static let inspectorTabLogs = "inspector.tab.logs"
        static let inspectorTabChanges = "inspector.tab.changes"
        static let inspectorTabArtifacts = "inspector.tab.artifacts"
        static let inspectorContainer = "inspector.container"

        static let inspectorLogsSortBar = "inspector.logs.sortBar"
        static let inspectorLogsSortAll = "inspector.logs.sort.all"
        static let inspectorLogsSortSuccess = "inspector.logs.sort.success"
        static let inspectorLogsSortInfo = "inspector.logs.sort.info"
        static let inspectorLogsSortWarning = "inspector.logs.sort.warning"
        static let inspectorLogsSortError = "inspector.logs.sort.error"
        static let inspectorLogsContent = "inspector.logs.content"
        static let inspectorLogsScrollView = "inspector.logs.scrollView"
        static let inspectorLogsRowPrefix = "inspector.logs.row."
        static let inspectorLogsRowSuccess = "inspector.logs.row.success"
        static let inspectorLogsRowInfo = "inspector.logs.row.info"
        static let inspectorLogsRowWarning = "inspector.logs.row.warning"
        static let inspectorLogsRowError = "inspector.logs.row.error"

        static let inspectorChangesSortBar = "inspector.changes.sortBar"
        static let inspectorChangesSortAll = "inspector.changes.sort.all"
        static let inspectorChangesSortAdded = "inspector.changes.sort.added"
        static let inspectorChangesSortModified = "inspector.changes.sort.modified"
        static let inspectorChangesSortDeleted = "inspector.changes.sort.deleted"
        static let inspectorChangesContent = "inspector.changes.content"
        static let inspectorChangesScrollView = "inspector.changes.scrollView"
        static let inspectorChangesDirectoryHeaderPrefix = "inspector.changes.directory."
        static let inspectorChangesFirstDirectoryHeader = "inspector.changes.directory.Features/AgentChanges/Views"
        static let inspectorChangesSecondDirectoryHeader = "inspector.changes.directory.Features/Inspector/Views"
        static let inspectorChangesRowAdded = "inspector.changes.row.added"
        static let inspectorChangesRowModified = "inspector.changes.row.modified"
        static let inspectorChangesRowDeleted = "inspector.changes.row.deleted"

        static let inspectorArtifactsSortBar = "inspector.artifacts.sortBar"
        static let inspectorArtifactsSortAll = "inspector.artifacts.sort.all"
        static let inspectorArtifactsSortPlan = "inspector.artifacts.sort.plan"
        static let inspectorArtifactsSortWalkthrough = "inspector.artifacts.sort.walkthrough"
        static let inspectorArtifactsSortImage = "inspector.artifacts.sort.image"
        static let inspectorArtifactsSortAttachment = "inspector.artifacts.sort.attachment"
        static let inspectorArtifactsContent = "inspector.artifacts.content"
        static let inspectorArtifactsScrollView = "inspector.artifacts.scrollView"
        static let inspectorArtifactsGroupHeaderPrefix = "inspector.artifacts.group."
        static let inspectorArtifactsGroupPlan = "inspector.artifacts.group.plan"
        static let inspectorArtifactsGroupWalkthrough = "inspector.artifacts.group.walkthrough"
        static let inspectorArtifactsGroupImage = "inspector.artifacts.group.image"
        static let inspectorArtifactsGroupAttachment = "inspector.artifacts.group.attachment"
        static let inspectorArtifactsRowPlan = "inspector.artifacts.row.plan"
        static let inspectorArtifactsRowWalkthrough = "inspector.artifacts.row.walkthrough"
        static let inspectorArtifactsRowImage = "inspector.artifacts.row.image"
        static let inspectorArtifactsRowAttachment = "inspector.artifacts.row.attachment"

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
        static let workspace = "Workspace"
        static let agents = "Agents"
        static let logs = "Logs"
        static let changes = "Changes"
        static let artifacts = "Artifacts"
        static let tabPipeline = "Pipeline"
        static let tabHarness = "Harness"
        static let tabContext = "Context"

        static let sortAll = "All"
        static let sortLogsSuccess = "Success"
        static let sortLogsInfo = "Info"
        static let sortLogsWarning = "Warnings"
        static let sortLogsError = "Errors"
        static let sortChangesModified = "Modified Files"
        static let sortArtifactsWalkthrough = "Walkthroughs"

        static let mainAgentBracketed = "[MA]"
        static let subAgent1Bracketed = "[SA-1]"
        static let subAgent2Bracketed = "[SA-2]"

        static let mainAgentBadge = "[MA]:"
        static let subAgent1Badge = "[SA-1]:"
        static let subAgent2Badge = "[SA-2]:"

        static let sampleAddedDiffCount = "+64"
        static let sampleModifiedAddedDiffCount = "+18"
        static let sampleModifiedDeletedDiffCount = "-7"
        static let sampleDeletedDiffCount = "-29"
    }

    // Тестовые строки ввода для проверки композера промпта (только цифры и пробелы — независимы от системной раскладки клавиатуры RU/EN)
    enum SamplePrompts {
        static let singleLine = "100 200 300"
        static let secondaryAgentDraft = "777 888 999"
        static let multiLineModerateLines = [
            "101 202 303",
            "404 505 606",
            "707 808 909",
            "111 222 333",
            "444 555 666"
        ]
        static let multiLineOverflowLines = (1...12).map {
            "\($0)00 111 222 333 444 555"
        }
    }

    // Предустановленные предикаты XCUITest
    enum Predicates {
        static let doesNotExist = "exists == false"
    }
}
