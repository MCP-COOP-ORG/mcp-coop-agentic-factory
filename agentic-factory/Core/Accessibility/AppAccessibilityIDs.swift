//
//  AppAccessibilityIDs.swift
//  MCP Coop: Agentic Factory
//  Core/Accessibility
//  Единый реестр идентификаторов доступности (Accessibility Identifiers) для UI-автоматизации и VoiceOver
//

import Foundation

/// Строго типизированные константы идентификаторов для UI-тестирования (`XCUITest`) и систем доступности macOS.
/// Исключает «магические строки» в View-компонентах и тестах.
nonisolated public enum AppAccessibilityIDs {
    // MARK: - Тулбар и Боковая панель (Toolbar & Sidebar)
    public static let toggleSidebarButton = "toolbar.toggleSidebar"
    public static let moveSidebarButton = "toolbar.moveSidebar"

    public static let newConversationButton = "sidebar.newConversation"
    public static let compactSearchButton = "sidebar.compactSearch"
    public static let searchField = "sidebar.searchField"
    public static let clearSearchButton = "sidebar.clearSearch"

    public static let projectsSectionHeader = "sidebar.section.projects"
    public static let conversationsSectionHeader = "sidebar.section.conversations"
    public static let projectsFilterButton = "sidebar.projects.filterButton"
    public static let newProjectButton = "sidebar.projects.newButton"
    public static let sectionConversationsNewButton = "sidebar.conversations.newButton"
    public static let projectsEmptyConversationsPrefix = "sidebar.project.empty."
    public static let projectRowPrefix = "sidebar.project.row."
    public static let projectRowMorePrefix = "sidebar.project.more."
    public static let projectRowNewChatPrefix = "sidebar.project.newChat."
    public static let conversationRowPrefix = "sidebar.conversation.row."
    public static let conversationRowRenameFieldPrefix = "sidebar.conversation.renameField."
    public static let conversationRowMorePrefix = "sidebar.conversation.more."
    public static let conversationRowPinPrefix = "sidebar.conversation.pin."
    public static let conversationRowArchivePrefix = "sidebar.conversation.archive."
    public static let standaloneArchivedFolderButton = "sidebar.conversations.archivedFolder"
    public static let projectArchivedFolderPrefix = "sidebar.project.archivedFolder."

    public static func sidebarProjectArchivedFolder(id: String) -> String {
        "\(projectArchivedFolderPrefix)\(id)"
    }

    public static func sidebarProjectRow(id: String) -> String {
        "\(projectRowPrefix)\(id)"
    }

    public static func sidebarProjectEmptyConversations(id: String) -> String {
        "\(projectsEmptyConversationsPrefix)\(id)"
    }

    public static func sidebarProjectMoreButton(id: String) -> String {
        "\(projectRowMorePrefix)\(id)"
    }

    public static func sidebarProjectNewChatButton(id: String) -> String {
        "\(projectRowNewChatPrefix)\(id)"
    }

    public static func sidebarConversationRow(id: String) -> String {
        "\(conversationRowPrefix)\(id)"
    }

    public static func sidebarConversationRenameField(id: String) -> String {
        "\(conversationRowRenameFieldPrefix)\(id)"
    }

    public static func sidebarConversationMoreButton(id: String) -> String {
        "\(conversationRowMorePrefix)\(id)"
    }

    public static func sidebarConversationPinButton(id: String) -> String {
        "\(conversationRowPinPrefix)\(id)"
    }

    public static func sidebarConversationArchiveButton(id: String) -> String {
        "\(conversationRowArchivePrefix)\(id)"
    }

    // MARK: - Основная рабочая сцена (Workspace & Top Area: Agents + Pipeline / Harness / Context)
    public static let workspaceTitle = "workspace.title"
    public static let workspaceTopTabPicker = "workspace.top.tabPicker"
    public static let workspaceTabPipeline = "workspace.tab.pipeline"
    public static let workspaceTabHarness = "workspace.tab.harness"
    public static let workspaceTabContext = "workspace.tab.context"
    public static let workspaceTabTelemetry = "workspace.tab.telemetry"

    public static let workspaceTopArea = "workspace.top.area"
    public static let workspaceAgentsPanel = "workspace.top.agentsPanel"
    public static let workspaceAgentsHeader = "workspace.top.agentsHeader"
    public static let workspaceAgentsScrollView = "workspace.top.agentsScrollView"
    public static let workspaceAgentsPanelDivider = "workspace.top.agentsDivider"
    public static let workspaceTopColumnsContainer = "workspace.top.columnsContainer"
    public static let workspaceTopColumnPrefix = "workspace.top.column."
    public static let workspaceTopColumnHeaderPrefix = "workspace.top.column.header."
    public static let workspaceTopColumnScrollViewPrefix = "workspace.top.column.scrollView."

    public static let workspaceSectionDivider = "workspace.section.divider"
    public static let workspaceSectionDividerAgentBadge = "workspace.section.divider.agentBadge"
    public static let workspaceBottomArea = "workspace.bottom.area"

    public static func workspaceAgentRow(for code: String) -> String {
        "workspace.top.agent.\(code)"
    }

    public static func workspaceTopColumn(index: Int) -> String {
        "\(workspaceTopColumnPrefix)\(index)"
    }

    public static func workspaceTopColumnHeader(index: Int) -> String {
        "\(workspaceTopColumnHeaderPrefix)\(index)"
    }

    public static func workspaceTopColumnScrollView(index: Int) -> String {
        "\(workspaceTopColumnScrollViewPrefix)\(index)"
    }

    // MARK: - Интерактивный диалог агента и Карта процессов (AgentOutput & Process Visual Map)
    public static let workspaceOutputUserBubblePrefix = "workspace.output.userBubble."
    public static let workspaceOutputUserHoverBarPrefix = "workspace.output.userHoverBar."
    public static let workspaceOutputUserCopyButtonPrefix = "workspace.output.userCopy."
    public static let workspaceOutputUserUndoButtonPrefix = "workspace.output.userUndo."
    public static let workspaceOutputUndoModal = "workspace.output.undoModal"
    public static let workspaceOutputUndoModalCloseButton = "workspace.output.undoModal.close"
    public static let workspaceOutputUndoModalRevertCheckbox = "workspace.output.undoModal.revertCheckbox"
    public static let workspaceOutputUndoModalCancelButton = "workspace.output.undoModal.cancel"
    public static let workspaceOutputUndoModalConfirmButton = "workspace.output.undoModal.confirm"
    public static let workspaceOutputWorkedGroupPrefix = "workspace.output.workedGroup."
    public static let workspaceOutputStepRowPrefix = "workspace.output.stepRow."
    public static let workspaceOutputStepBodyPrefix = "workspace.output.stepBody."
    public static let workspaceOutputCodeBlockPrefix = "workspace.output.codeBlock."
    public static let workspaceOutputCodeCopyButtonPrefix = "workspace.output.codeCopy."
    public static let workspaceOutputAnchorRail = "workspace.output.anchorRail"
    public static let workspaceOutputAnchorDotPrefix = "workspace.output.anchorDot."

    public static func workspaceOutputUserBubble(id: String) -> String {
        "\(workspaceOutputUserBubblePrefix)\(id)"
    }

    public static func workspaceOutputUserHoverBar(id: String) -> String {
        "\(workspaceOutputUserHoverBarPrefix)\(id)"
    }

    public static func workspaceOutputUserCopyButton(id: String) -> String {
        "\(workspaceOutputUserCopyButtonPrefix)\(id)"
    }

    public static func workspaceOutputUserUndoButton(id: String) -> String {
        "\(workspaceOutputUserUndoButtonPrefix)\(id)"
    }

    public static func workspaceOutputWorkedGroup(id: String) -> String {
        "\(workspaceOutputWorkedGroupPrefix)\(id)"
    }

    public static func workspaceOutputStepRow(id: String) -> String {
        "\(workspaceOutputStepRowPrefix)\(id)"
    }

    public static func workspaceOutputStepBody(id: String) -> String {
        "\(workspaceOutputStepBodyPrefix)\(id)"
    }

    public static func workspaceOutputCodeBlock(key: String) -> String {
        "\(workspaceOutputCodeBlockPrefix)\(key)"
    }

    public static func workspaceOutputCodeCopyButton(key: String) -> String {
        "\(workspaceOutputCodeCopyButtonPrefix)\(key)"
    }

    public static func workspaceOutputAnchorDot(id: String) -> String {
        "\(workspaceOutputAnchorDotPrefix)\(id)"
    }

    // MARK: - Универсальная информационная плитка (Info Tile Accessibility IDs)
    public static let infoTilePrefix = "info.tile."
    public static let infoTilePinPrefix = "info.tile.pin."
    public static let infoTileGripPrefix = "info.tile.grip."
    public static let infoTileCodePrefix = "info.tile.code."
    public static let infoTileTitlePrefix = "info.tile.title."
    public static let infoTileTopAccessoryPrefix = "info.tile.topAccessory."
    public static let infoTileBottomAccessoryPrefix = "info.tile.bottomAccessory."
    public static let infoTileTagsRowPrefix = "info.tile.tagsRow."
    public static let infoTileTagItemPrefix = "info.tile.tag."

    public static func infoTile(id: String) -> String {
        "\(infoTilePrefix)\(id)"
    }

    public static func infoTilePin(id: String) -> String {
        "\(infoTilePinPrefix)\(id)"
    }

    public static func infoTileGrip(id: String) -> String {
        "\(infoTileGripPrefix)\(id)"
    }

    public static func infoTileCode(id: String) -> String {
        "\(infoTileCodePrefix)\(id)"
    }

    public static func infoTileTitle(id: String) -> String {
        "\(infoTileTitlePrefix)\(id)"
    }

    public static func infoTileTopAccessory(id: String) -> String {
        "\(infoTileTopAccessoryPrefix)\(id)"
    }

    public static func infoTileBottomAccessory(id: String) -> String {
        "\(infoTileBottomAccessoryPrefix)\(id)"
    }

    public static func infoTileTagsRow(id: String) -> String {
        "\(infoTileTagsRowPrefix)\(id)"
    }

    public static func infoTileTagItem(tileID: String, tagID: String) -> String {
        "\(infoTileTagItemPrefix)\(tileID).\(tagID)"
    }

    // MARK: - Поток вывода сообщений агента и Композер промпта (AgentOutput & PromptComposer)
    public static let workspaceOutputScrollView = "workspace.output.scrollView"
    public static let workspaceOutputEmptyState = "workspace.output.emptyState"
    public static let workspaceOutputMessageList = "workspace.output.messageList"
    public static let workspaceOutputMessagePrefix = "workspace.output.message."

    // Режимы ввода нижней панели Workspace и Встроенный терминал (Workspace Bottom Input Mode & Terminal)
    public static let workspaceBottomModePicker = "workspace.bottom.mode.picker"
    public static let workspaceBottomModePrompt = "workspace.bottom.mode.prompt"
    public static let workspaceBottomModeTerminal = "workspace.bottom.mode.terminal"
    public static let workspaceTerminalContainer = "workspace.terminal.container"
    public static let workspaceTerminalSurface = "workspace.terminal.surface"

    public static let workspacePromptContainer = "workspace.prompt.container"
    public static let workspacePromptInput = "workspace.prompt.input"
    public static let workspacePromptAccessoryBar = "workspace.prompt.accessoryBar"
    public static let workspacePromptAddContextMenu = "workspace.prompt.addContext.menu"
    public static let workspacePromptAddContextPopover = "workspace.prompt.addContext.popover"
    public static let workspacePromptAddContextHeader = "workspace.prompt.addContext.header"
    public static let workspacePromptAddContextFilesOption = "workspace.prompt.addContext.files"
    public static let workspacePromptAddContextImagesOption = "workspace.prompt.addContext.images"
    public static let workspacePromptAttachmentsBar = "workspace.prompt.attachmentsBar"
    public static let workspacePromptAttachmentChipPrefix = "workspace.prompt.attachment.chip."
    public static let workspacePromptAttachmentRemovePrefix = "workspace.prompt.attachment.remove."
    public static let workspacePromptVoiceButton = "workspace.prompt.voiceButton"
    public static let workspacePromptVoiceRecordingIndicator = "workspace.prompt.voiceRecordingIndicator"
    public static let workspacePromptSendButton = "workspace.prompt.sendButton"

    // Карточка управления жизненным циклом выбранного субагента в нижнем слоте Workspace (AC-5)
    public static let workspaceSubagentControlCard = "workspace.subagent.controlCard"
    public static let workspaceSubagentControlStopButton = "workspace.subagent.controlCard.stopButton"
    public static let workspaceSubagentControlSleepResetButton = "workspace.subagent.controlCard.sleepResetButton"
    public static let workspaceSubagentControlSwitchToMainButton = "workspace.subagent.controlCard.switchToMainButton"

    public static func workspacePromptAttachmentChip(id: String) -> String {
        "\(workspacePromptAttachmentChipPrefix)\(id)"
    }

    public static func workspacePromptAttachmentRemoveButton(id: String) -> String {
        "\(workspacePromptAttachmentRemovePrefix)\(id)"
    }

    // Поповер выбора моделей когнитивного модуля ([THK] / [DEC] / [EXC] — AC-4)
    public static let workspaceModelPopover = "workspace.models.popover"
    public static let workspaceModelPopoverHeader = "workspace.models.popover.header"
    public static let workspaceModelPopoverAddButton = "workspace.models.popover.addButton"

    // Селектор ветки и режима изоляции Worktree слева над PromptComposerView (AC-2)
    public static let workspaceCheckoutSelectorButton = "workspace.checkout.selectorButton"
    public static let workspaceCheckoutPopover = "workspace.checkout.popover"
    public static let workspaceCheckoutHeader = "workspace.checkout.popover.header"
    public static let workspaceCheckoutDirectOption = "workspace.checkout.option.direct"
    public static let workspaceCheckoutWorktreeOption = "workspace.checkout.option.worktree"
    public static let workspaceCheckoutMoveToProjectPrefix = "workspace.checkout.moveToProject."

    public static func workspaceCheckoutMoveToProject(id: String) -> String {
        "\(workspaceCheckoutMoveToProjectPrefix)\(id)"
    }

    // MARK: - Правая колонка инспектора (Inspector)
    public static let inspectorTabPicker = "inspector.tabPicker"
    public static let inspectorTabLogs = "inspector.tab.logs"
    public static let inspectorTabChanges = "inspector.tab.changes"
    public static let inspectorTabArtifacts = "inspector.tab.artifacts"
    public static let inspectorContainer = "inspector.container"

    // MARK: - Вкладка Инспектора «Logs» (AgentLogs)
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

    // MARK: - Вкладка Инспектора «Changes» (AgentChanges)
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
    public static let inspectorChangesWorkingTreeCleanLabel = "inspector.changes.workingTreeClean"
    public static let inspectorChangesUnpushedSection = "inspector.changes.unpushed.section"
    public static let inspectorChangesUnpushedHeader = "inspector.changes.unpushed.header"
    public static let inspectorChangesUnpushedPushButton = "inspector.changes.unpushed.pushButton"
    public static let inspectorChangesUnpushedScrollView = "inspector.changes.unpushed.scrollView"
    public static let inspectorChangesUnpushedRowPrefix = "inspector.changes.unpushed.row."

    public static func inspectorChangesUnpushedRow(commitHash: String) -> String {
        "\(inspectorChangesUnpushedRowPrefix)\(commitHash)"
    }

    // MARK: - Вкладка Инспектора «Artifacts» (AgentArtifacts)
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

    // MARK: - Модальное окно настроек (Settings Modal)
    public static let settingsButton = "sidebar.settings"
    public static let settingsModal = "settings.modal"
    public static let settingsCloseButton = "settings.close"

    public static let settingsGroupHeaderSettings = "settings.group.settings"
    public static let settingsGroupHeaderProjects = "settings.group.projects"
    public static let settingsGroupHeaderNotInProject = "settings.group.notInProject"
    public static let settingsGroupEmptyPlaceholder = "settings.group.emptyPlaceholder"

    public static let settingsNavGeneral = "settings.nav.general"
    public static let settingsGeneralTitle = "settings.general.title"

    public static let settingsNavAppearance = "settings.nav.appearance"
    public static let settingsAppearanceTitle = "settings.appearance.title"
    public static let settingsThemePicker = "settings.theme.picker"
    public static let settingsThemeSystemButton = "settings.theme.system"
    public static let settingsThemeLightButton = "settings.theme.light"
    public static let settingsThemeWarmGraphiteButton = "settings.theme.warmGraphite"
    public static let settingsLanguagePicker = "settings.appearance.languagePicker"
    public static let settingsExternalIDEPicker = "settings.appearance.externalIDEPicker"

    public static let settingsNavConversations = "settings.nav.conversations"
    public static let settingsConversationsTitle = "settings.conversations.title"
    public static let settingsNavProjectPrefix = "settings.nav.project."
    public static let settingsProjectTitlePrefix = "settings.project.title."

    public static func settingsNavProject(id: String) -> String {
        "\(settingsNavProjectPrefix)\(id)"
    }

    public static func settingsProjectTitle(id: String) -> String {
        "\(settingsProjectTitlePrefix)\(id)"
    }

    // MARK: - Настройки: Модели LLM (Settings -> Models — AC-3)
    public static let settingsNavModels = "settings.nav.models"
    public static let settingsModelsTitle = "settings.models.title"
    public static let settingsModelsEngineeringModePicker = "settings.models.engineeringModePicker"
    public static let settingsModelsEngineeringModeSegmentPrefix = "settings.models.engineeringModePicker."
    public static let settingsModelsContextGraphModePicker = "settings.models.contextGraphMode.picker"
    public static let settingsModelsContextGraphModeSegmentPrefix = "settings.models.contextGraphMode."
    public static let settingsModelsCatalogTable = "settings.models.catalogTable"
    public static let settingsModelsEmptyState = "settings.models.emptyState"
    public static let settingsModelsRowPrefix = "settings.models.row."
    public static let settingsModelsRowDefaultButtonPrefix = "settings.models.row.default."
    public static let settingsModelsRowDeleteButtonPrefix = "settings.models.row.delete."
    public static let settingsModelsRowTogglePrefix = "settings.models.row.toggle."
    public static let settingsModelsTitleField = "settings.models.field.title"
    public static let settingsModelsProviderField = "settings.models.field.provider"
    public static let settingsModelsProviderSuggestionsBar = "settings.models.provider.suggestions"
    public static let settingsModelsProviderSuggestionPrefix = "settings.models.provider.suggestion."
    public static let settingsModelsModelIDField = "settings.models.field.modelID"
    public static let settingsModelsAPIKeyField = "settings.models.field.apiKey"
    public static let settingsModelsTagPicker = "settings.models.field.tagPicker"
    public static let settingsModelsTagSegmentPrefix = "settings.models.tag."
    public static let settingsModelsDefaultToggle = "settings.models.field.defaultToggle"
    public static let settingsModelsSaveButton = "settings.models.saveButton"

    public static func settingsModelsEngineeringModeSegment(id: String) -> String {
        "\(settingsModelsEngineeringModeSegmentPrefix)\(id)"
    }

    public static func settingsModelsContextGraphModeSegment(id: String) -> String {
        "\(settingsModelsContextGraphModeSegmentPrefix)\(id)"
    }

    public static func settingsModelsTagSegment(id: String) -> String {
        "\(settingsModelsTagSegmentPrefix)\(id)"
    }

    public static func settingsModelsRow(id: String) -> String {
        "\(settingsModelsRowPrefix)\(id)"
    }

    public static func settingsModelsRowDefaultButton(id: String) -> String {
        "\(settingsModelsRowDefaultButtonPrefix)\(id)"
    }

    public static func settingsModelsRowDeleteButton(id: String) -> String {
        "\(settingsModelsRowDeleteButtonPrefix)\(id)"
    }

    public static func settingsModelsRowToggle(id: String) -> String {
        "\(settingsModelsRowTogglePrefix)\(id)"
    }

    public static func settingsModelsProviderSuggestion(id: String) -> String {
        "\(settingsModelsProviderSuggestionPrefix)\(id)"
    }

    // MARK: - Модальный просмотрщик изменений диффа (Diff Viewer Modal & Cards — AC-1..6)
    public static let diffViewerModal = "diffViewer.modal"
    public static let diffViewerCloseButton = "diffViewer.close"
    public static let diffViewerScrollView = "diffViewer.scrollView"
    public static let diffViewerIDEActionButton = "diffViewer.footer.ideButton"
    public static let diffViewerRevertAllButton = "diffViewer.footer.revertAllButton"
    public static let diffViewerFileCardPrefix = "diffViewer.card."
    public static let diffViewerFileHeaderPrefix = "diffViewer.card.header."
    public static let diffViewerFileOpenIDEButtonPrefix = "diffViewer.card.openIDE."
    public static let diffViewerFileRevertButtonPrefix = "diffViewer.card.revert."
    public static let diffViewerExpandContextButtonPrefix = "diffViewer.card.expand."

    public static func diffViewerFileCard(relativePath: String) -> String {
        "\(diffViewerFileCardPrefix)\(relativePath)"
    }

    public static func diffViewerFileHeader(relativePath: String) -> String {
        "\(diffViewerFileHeaderPrefix)\(relativePath)"
    }

    public static func diffViewerFileOpenIDEButton(relativePath: String) -> String {
        "\(diffViewerFileOpenIDEButtonPrefix)\(relativePath)"
    }

    public static func diffViewerFileRevertButton(relativePath: String) -> String {
        "\(diffViewerFileRevertButtonPrefix)\(relativePath)"
    }

    public static func diffViewerExpandContextButton(id: String) -> String {
        "\(diffViewerExpandContextButtonPrefix)\(id)"
    }
}
