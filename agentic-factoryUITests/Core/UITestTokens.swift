//
//  UITestTokens.swift
//  agentic-factoryUITests
//  Core
//  Централизованные токены для UI-тестов: идентификаторы доступности, строки локализации и таймауты (Zero Magic Strings & Numbers)
//

import Foundation

/// Строго типизированные константы для `XCUITest`, синхронизированные с `AppAccessibilityIDs` и `Localizable.xcstrings`.
enum UITestTokens {
    /// Аргумент запуска приложения для принудительной установки английской локали (`en`) в UI-тестах,
    /// чтобы проверки текстов не зависели от системного языка macOS на машине разработчика или CI.
    static let launchArguments: [String] = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
    static let envKeyProfileRootOverride = "MCP_COOP_PROFILE_ROOT"
    static let envKeyTestPickProjectPath = "MCP_COOP_TEST_PICK_PROJECT_PATH"
    static let envKeyTestSlashMockMode = "MCP_COOP_TEST_SLASH_MOCK_MODE"
    static let envFlagEnabled = "1"
    static let isolatedProfileTempPrefix = "mcp-coop-uitest-profile-"
    static let sampleProjectFolderName = "mcp-coop-sample-project"

    /// Стандартные таймауты ожидания появления и скрытия элементов в XCUITest.
    static let launchWaitTimeout: TimeInterval = 5.0
    static let transitionWaitTimeout: TimeInterval = 2.0
    static let modalTransitionTimeout: TimeInterval = 2.0

    /// Предикаты для ожиданий в XCUITest.
    enum Predicates {
        static let doesNotExist = "exists == false"
    }

    /// Метрики геометрии макета для проверок пропорций колонок в XCUITest.
    enum Metrics {
        static let inspectorColumnMinWidth: Double = 200.0
        static let inspectorRatioTolerance: Double = 2.0
        static let workspaceAgentsPanelWidth: Double = 250.0
        static let workspaceAgentsPanelWidthTolerance: Double = 2.0
        static let headerCenterAlignmentTolerance: Double = 24.0

        static let promptInitialHeight: Double = 100.0
        static let promptMaxHeight: Double = 220.0
        static let promptHeightTolerance: Double = 4.0
        static let slashPaletteBottomOffset: Double = 8.0
        static let slashPaletteOffsetTolerance: Double = 6.0
        static let slashPalettePadding: Double = 6.0
        static let slashPaletteTopHeaderBandMaxHeight: Double = 44.0
        static let slashPaletteBottomInsetMaxGap: Double = 10.0
        static let slashPaletteExactRowCapTolerance: Double = 4.0
        static let slashPaletteMaxVisibleRows: Int = 5

        static let atMentionPaletteBottomOffset: Double = 8.0
        static let atMentionPaletteOffsetTolerance: Double = 6.0
        static let atMentionPalettePadding: Double = 6.0
        static let atMentionPaletteTopHeaderBandMaxHeight: Double = 44.0
        static let atMentionPaletteBottomInsetMaxGap: Double = 10.0
        static let atMentionPaletteMaxVisibleRows: Int = 5

        static let outputVerticalSpacing: Double = 30.0
        static let outputVerticalSpacingTolerance: Double = 8.0
        static let sidebarRowHoverHeightTolerance: Double = 0.5
    }

    /// Идентификаторы доступности (`accessibilityIdentifier`), зеркалирующие `AppAccessibilityIDs`.
    enum IDs {
        // MARK: Тулбар и Боковая панель
        static let toggleSidebarButton = "toolbar.toggleSidebar"
        static let moveSidebarButton = "toolbar.moveSidebar"

        static let newConversationButton = "sidebar.newConversation"
        static let compactSearchButton = "sidebar.compactSearch"
        static let searchField = "sidebar.searchField"
        static let clearSearchButton = "sidebar.clearSearch"

        static let projectsSectionHeader = "sidebar.section.projects"
        static let conversationsSectionHeader = "sidebar.section.conversations"
        static let projectsFilterButton = "sidebar.projects.filterButton"
        static let newProjectButton = "sidebar.projects.newButton"
        static let sectionConversationsNewButton = "sidebar.conversations.newButton"
        static let standaloneArchivedFolderButton = "sidebar.conversations.archivedFolder"
        static let projectRowPrefix = "sidebar.project.row."
        static let projectRowMorePrefix = "sidebar.project.more."
        static let projectRowNewChatPrefix = "sidebar.project.newChat."
        static let projectArchivedFolderPrefix = "sidebar.project.archivedFolder."
        static let conversationRowPrefix = "sidebar.conversation.row."
        static let conversationRowRenameFieldPrefix = "sidebar.conversation.renameField."
        static let conversationRowMorePrefix = "sidebar.conversation.more."
        static let conversationRowPinPrefix = "sidebar.conversation.pin."
        static let conversationRowArchivePrefix = "sidebar.conversation.archive."

        // MARK: Центральная рабочая область (Workspace & Top Area: Agents + Pipeline / Harness / Context)
        static let workspaceTitle = "workspace.title"
        static let workspaceTopTabPicker = "workspace.top.tabPicker"
        static let workspaceTabPipeline = "workspace.tab.pipeline"
        static let workspaceTabHarness = "workspace.tab.harness"
        static let workspaceTabContext = "workspace.tab.context"
        static let workspaceTabTelemetry = "workspace.tab.telemetry"

        static let workspaceTopArea = "workspace.top.area"
        static let workspaceAgentsPanel = "workspace.top.agentsPanel"
        static let workspaceAgentsHeader = "workspace.top.agentsHeader"
        static let workspaceAgentsScrollView = "workspace.top.agentsScrollView"
        static let workspaceAgentsPanelDivider = "workspace.top.agentsDivider"
        static let infoTilePrefix = "info.tile."
        static let infoTileTopAccessoryPrefix = "info.tile.topAccessory."
        static let infoTileTagItemPrefix = "info.tile.tag."
        static let workspaceAgentMain = "workspace.top.agent.MA"
        static let workspaceAgentSub1 = "workspace.top.agent.SA-1"
        static let workspaceAgentSub2 = "workspace.top.agent.SA-2"
        static let workspaceAgentSub3 = "workspace.top.agent.SA-3"
        static let workspaceTopColumnsContainer = "workspace.top.columnsContainer"
        static let workspaceTopColumn0 = "workspace.top.column.0"
        static let workspaceTopColumn1 = "workspace.top.column.1"
        static let workspaceTopColumn2 = "workspace.top.column.2"
        static let workspaceTopColumnHeader0 = "workspace.top.column.header.0"
        static let workspaceTopColumnHeader1 = "workspace.top.column.header.1"
        static let workspaceTopColumnHeader2 = "workspace.top.column.header.2"
        static let workspaceTopColumnScrollView0 = "workspace.top.column.scrollView.0"
        static let workspaceTopColumnScrollView1 = "workspace.top.column.scrollView.1"
        static let workspaceTopColumnScrollView2 = "workspace.top.column.scrollView.2"

        static let workspaceSectionDivider = "workspace.section.divider"
        static let workspaceSectionDividerAgentBadge = "workspace.section.divider.agentBadge"
        static let workspaceBottomArea = "workspace.bottom.area"

        // MARK: Поток вывода сообщений агента и Композер промпта (AgentOutput & PromptComposer)
        static let workspaceOutputScrollView = "workspace.output.scrollView"
        static let workspaceOutputEmptyState = "workspace.output.emptyState"
        static let workspaceOutputMessageList = "workspace.output.messageList"
        static let workspaceOutputUserBubblePrefix = "workspace.output.userBubble."
        static let workspaceOutputUserHoverBarPrefix = "workspace.output.userHoverBar."
        static let workspaceOutputUserCopyButtonPrefix = "workspace.output.userCopy."
        static let workspaceOutputUserUndoButtonPrefix = "workspace.output.userUndo."
        static let workspaceOutputUndoModal = "workspace.output.undoModal"
        static let workspaceOutputUndoModalCloseButton = "workspace.output.undoModal.close"
        static let workspaceOutputUndoModalRevertCheckbox = "workspace.output.undoModal.revertCheckbox"
        static let workspaceOutputUndoModalCancelButton = "workspace.output.undoModal.cancel"
        static let workspaceOutputUndoModalConfirmButton = "workspace.output.undoModal.confirm"
        static let workspaceOutputWorkedGroupPrefix = "workspace.output.workedGroup."
        static let workspaceOutputStepRowPrefix = "workspace.output.stepRow."
        static let workspaceOutputStepBodyPrefix = "workspace.output.stepBody."
        static let workspaceOutputCodeBlockPrefix = "workspace.output.codeBlock."
        static let workspaceOutputCodeCopyButtonPrefix = "workspace.output.codeCopy."
        static let workspaceOutputAnchorRail = "workspace.output.anchorRail"
        static let workspaceOutputAnchorDotPrefix = "workspace.output.anchorDot."

        static let workspacePromptContainer = "workspace.prompt.container"
        static let workspacePromptInput = "workspace.prompt.input"
        static let workspacePromptAccessoryBar = "workspace.prompt.accessoryBar"
        static let workspacePromptAddContextMenu = "workspace.prompt.addContext.menu"
        static let workspacePromptAddContextPopover = "workspace.prompt.addContext.popover"
        static let workspacePromptAddContextHeader = "workspace.prompt.addContext.header"
        static let workspacePromptAddContextFilesOption = "workspace.prompt.addContext.files"
        static let workspacePromptAddContextImagesOption = "workspace.prompt.addContext.images"
        static let workspacePromptAddContextConnectorsOption = "workspace.prompt.addContext.connectors"
        static let workspacePromptConnectorsResourceSheet = "workspace.prompt.connectorsResourceSheet"
        static let workspacePromptConnectorsResourceSearchField = "workspace.prompt.connectorsResourceSearch"
        static let workspacePromptConnectorsResourceEmptyState = "workspace.prompt.connectorsResourceEmpty"
        static let workspacePromptConnectorsResourceCloseButton = "workspace.prompt.connectorsResourceClose"
        static let workspacePromptAttachmentsBar = "workspace.prompt.attachmentsBar"
        static let workspacePromptAttachmentChipPrefix = "workspace.prompt.attachment.chip."
        static let workspacePromptAttachmentRemovePrefix = "workspace.prompt.attachment.remove."
        static let workspacePromptVoiceButton = "workspace.prompt.voiceButton"
        static let workspacePromptVoiceRecordingIndicator = "workspace.prompt.voiceRecordingIndicator"
        static let workspacePromptSendButton = "workspace.prompt.sendButton"
        static let workspacePromptSlashPalette = "workspace.prompt.slashPalette"
        static let workspacePromptSlashPaletteRowPrefix = "workspace.prompt.slashPalette.row."
        static let workspacePromptStickyModeChip = "workspace.prompt.stickyModeChip"
        static let workspacePromptStickyModeDismissButton = "workspace.prompt.stickyModeChip.dismiss"
        static let workspaceOutputUserSlashBadgePrefix = "workspace.output.userSlashBadge."
        static let workspaceOutputGrillCardPrefix = "workspace.output.grillCard."
        static let workspaceOutputGrillOptionPrefix = "workspace.output.grillOption."

        static func workspacePromptSlashPaletteRow(slug: String) -> String {
            "\(workspacePromptSlashPaletteRowPrefix)\(slug)"
        }

        // MARK: Подсистема @-меншенов и палитра автодополнения (At-Mentions — AC-1..AC-8)
        static let workspacePromptAtMentionPalette = "workspace.prompt.atMentionPalette"
        static let workspacePromptAtMentionCategoryBackButton = "workspace.prompt.atMentionPalette.backButton"
        static let workspacePromptAtMentionCategoryRowPrefix = "workspace.prompt.atMentionPalette.category."
        static let workspacePromptAtMentionCandidateRowPrefix = "workspace.prompt.atMentionPalette.row."
        static let workspacePromptAtMentionChipPrefix = "workspace.prompt.atMention.chip."
        static let workspacePromptAtMentionChipRemovePrefix = "workspace.prompt.atMention.remove."
        static let workspaceOutputUserMentionChipPrefix = "workspace.output.userMention.chip."

        static func workspacePromptAtMentionCategoryRow(category: String) -> String {
            "\(workspacePromptAtMentionCategoryRowPrefix)\(category)"
        }

        static func workspacePromptAtMentionCandidateRow(id: String) -> String {
            "\(workspacePromptAtMentionCandidateRowPrefix)\(id)"
        }

        static func workspacePromptAtMentionPaletteRow(id: String) -> String {
            "\(workspacePromptAtMentionCandidateRowPrefix)\(id)"
        }

        static func workspacePromptAtMentionChip(id: String) -> String {
            "\(workspacePromptAtMentionChipPrefix)\(id)"
        }

        static func workspacePromptAtMentionChipRemoveButton(id: String) -> String {
            "\(workspacePromptAtMentionChipRemovePrefix)\(id)"
        }

        static func workspaceOutputUserMentionChip(id: String) -> String {
            "\(workspaceOutputUserMentionChipPrefix)\(id)"
        }

        // MARK: Режимы ввода нижней панели Workspace и Встроенный терминал (Workspace Bottom Input Mode & Terminal)
        static let workspaceBottomModePicker = "workspace.bottom.mode.picker"
        static let workspaceBottomModePrompt = "workspace.bottom.mode.prompt"
        static let workspaceBottomModeTerminal = "workspace.bottom.mode.terminal"
        static let workspaceTerminalContainer = "workspace.terminal.container"
        static let workspaceTerminalSurface = "workspace.terminal.surface"

        // Поповер выбора моделей когнитивного модуля
        static let workspaceModelPopover = "workspace.models.popover"
        static let workspaceModelPopoverHeader = "workspace.models.popover.header"
        static let workspaceModelPopoverAddButton = "workspace.models.popover.addButton"

        // Селектор ветки и режима изоляции Worktree слева над PromptComposerView
        static let workspaceCheckoutSelectorButton = "workspace.checkout.selectorButton"
        static let workspaceCheckoutPopover = "workspace.checkout.popover"
        static let workspaceCheckoutHeader = "workspace.checkout.popover.header"
        static let workspaceCheckoutDirectOption = "workspace.checkout.option.direct"
        static let workspaceCheckoutWorktreeOption = "workspace.checkout.option.worktree"
        static let workspaceCheckoutMoveToProjectPrefix = "workspace.checkout.moveToProject."

        // MARK: Правая колонка инспектора (Inspector)
        static let inspectorTabPicker = "inspector.tabPicker"
        static let inspectorTabLogs = "inspector.tab.logs"
        static let inspectorTabChanges = "inspector.tab.changes"
        static let inspectorTabArtifacts = "inspector.tab.artifacts"
        static let inspectorContainer = "inspector.container"

        // MARK: Вкладка Инспектора «Logs» (AgentLogs)
        static let inspectorLogsSortBar = "inspector.logs.sortBar"
        static let inspectorLogsSortAll = "inspector.logs.sort.all"
        static let inspectorLogsSortSuccess = "inspector.logs.sort.success"
        static let inspectorLogsSortInfo = "inspector.logs.sort.info"
        static let inspectorLogsSortWarning = "inspector.logs.sort.warning"
        static let inspectorLogsSortError = "inspector.logs.sort.error"
        static let inspectorLogsContent = "inspector.logs.content"
        static let inspectorLogsScrollView = "inspector.logs.scrollView"
        static let inspectorLogsRowSuccess = "inspector.logs.row.success"
        static let inspectorLogsRowInfo = "inspector.logs.row.info"
        static let inspectorLogsRowWarning = "inspector.logs.row.warning"
        static let inspectorLogsRowError = "inspector.logs.row.error"

        // MARK: Вкладка Инспектора «Changes» (AgentChanges)
        static let inspectorChangesSortBar = "inspector.changes.sortBar"
        static let inspectorChangesSortAll = "inspector.changes.sort.all"
        static let inspectorChangesSortAdded = "inspector.changes.sort.added"
        static let inspectorChangesSortModified = "inspector.changes.sort.modified"
        static let inspectorChangesSortDeleted = "inspector.changes.sort.deleted"
        static let inspectorChangesContent = "inspector.changes.content"
        static let inspectorChangesScrollView = "inspector.changes.scrollView"
        static let inspectorChangesFirstDirectoryHeader = "inspector.changes.directory.Features/AgentChanges/Views"
        static let inspectorChangesSecondDirectoryHeader = "inspector.changes.directory.Features/Inspector/Views"
        static let inspectorChangesRowAdded = "inspector.changes.row.added"
        static let inspectorChangesRowModified = "inspector.changes.row.modified"
        static let inspectorChangesRowDeleted = "inspector.changes.row.deleted"
        static let inspectorChangesWorkingTreeCleanLabel = "inspector.changes.workingTreeClean"
        static let inspectorChangesUnpushedSection = "inspector.changes.unpushed.section"
        static let inspectorChangesUnpushedHeader = "inspector.changes.unpushed.header"
        static let inspectorChangesUnpushedScrollView = "inspector.changes.unpushed.scrollView"
        static let inspectorChangesUnpushedRowPrefix = "inspector.changes.unpushed.row."

        // MARK: Вкладка Инспектора «Artifacts» (AgentArtifacts)
        static let inspectorArtifactsSortBar = "inspector.artifacts.sortBar"
        static let inspectorArtifactsSortAll = "inspector.artifacts.sort.all"
        static let inspectorArtifactsSortPlan = "inspector.artifacts.sort.plan"
        static let inspectorArtifactsSortWalkthrough = "inspector.artifacts.sort.walkthrough"
        static let inspectorArtifactsSortImage = "inspector.artifacts.sort.image"
        static let inspectorArtifactsSortAttachment = "inspector.artifacts.sort.attachment"
        static let inspectorArtifactsContent = "inspector.artifacts.content"
        static let inspectorArtifactsScrollView = "inspector.artifacts.scrollView"
        static let inspectorArtifactsGroupPlan = "inspector.artifacts.group.plan"
        static let inspectorArtifactsGroupWalkthrough = "inspector.artifacts.group.walkthrough"
        static let inspectorArtifactsGroupImage = "inspector.artifacts.group.image"
        static let inspectorArtifactsGroupAttachment = "inspector.artifacts.group.attachment"
        static let inspectorArtifactsRowPlan = "inspector.artifacts.row.plan"
        static let inspectorArtifactsRowWalkthrough = "inspector.artifacts.row.walkthrough"
        static let inspectorArtifactsRowImage = "inspector.artifacts.row.image"
        static let inspectorArtifactsRowAttachment = "inspector.artifacts.row.attachment"

        // MARK: Модальное окно настроек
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
        static let settingsThemePicker = "settings.theme.picker"
        static let settingsThemeSystemButton = "settings.theme.system"
        static let settingsThemeLightButton = "settings.theme.light"
        static let settingsThemeWarmGraphiteButton = "settings.theme.warmGraphite"
        static let settingsLanguagePicker = "settings.appearance.languagePicker"
        static let settingsExternalIDEPicker = "settings.appearance.externalIDEPicker"

        static let settingsNavConversations = "settings.nav.conversations"
        static let settingsConversationsTitle = "settings.conversations.title"

        // MARK: Настройки: Модели LLM
        static let settingsNavModels = "settings.nav.models"
        static let settingsModelsTitle = "settings.models.title"
        static let settingsModelsEngineeringModePicker = "settings.models.engineeringModePicker"
        static let settingsModelsEngineeringModeSegmentPrefix = "settings.models.engineeringModePicker."
        static let settingsModelsContextGraphModePicker = "settings.models.contextGraphMode.picker"
        static let settingsModelsContextGraphModeSegmentPrefix = "settings.models.contextGraphMode."
        static let settingsModelsContextGraphModeEnabled = "enabled"
        static let settingsModelsContextGraphModeDisabled = "disabled"
        static let settingsModelsCatalogTable = "settings.models.catalogTable"
        static let settingsModelsEmptyState = "settings.models.emptyState"
        static let settingsModelsRowPrefix = "settings.models.row."
        static let settingsModelsRowDefaultButtonPrefix = "settings.models.row.default."
        static let settingsModelsRowDeleteButtonPrefix = "settings.models.row.delete."
        static let settingsModelsRowTogglePrefix = "settings.models.row.toggle."
        static let settingsModelsTitleField = "settings.models.field.title"
        static let settingsModelsProviderField = "settings.models.field.provider"
        static let settingsModelsProviderSuggestionsBar = "settings.models.provider.suggestions"
        static let settingsModelsProviderSuggestionPrefix = "settings.models.provider.suggestion."
        static let settingsModelsModelIDField = "settings.models.field.modelID"
        static let settingsModelsAPIKeyField = "settings.models.field.apiKey"
        static let settingsModelsTagPicker = "settings.models.field.tagPicker"
        static let settingsModelsTagSegmentPrefix = "settings.models.tag."
        static let settingsModelsDefaultToggle = "settings.models.field.defaultToggle"
        static let settingsModelsSaveButton = "settings.models.saveButton"

        static func settingsModelsEngineeringModeSegment(id: String) -> String {
            "\(settingsModelsEngineeringModeSegmentPrefix)\(id)"
        }

        static func settingsModelsContextGraphModeSegment(id: String) -> String {
            "\(settingsModelsContextGraphModeSegmentPrefix)\(id)"
        }

        static func settingsModelsTagSegment(id: String) -> String {
            "\(settingsModelsTagSegmentPrefix)\(id)"
        }

        static func settingsModelsRow(id: String) -> String {
            "\(settingsModelsRowPrefix)\(id)"
        }

        static func settingsModelsRowDefaultButton(id: String) -> String {
            "\(settingsModelsRowDefaultButtonPrefix)\(id)"
        }

        static func settingsModelsRowDeleteButton(id: String) -> String {
            "\(settingsModelsRowDeleteButtonPrefix)\(id)"
        }

        static func settingsModelsRowToggle(id: String) -> String {
            "\(settingsModelsRowTogglePrefix)\(id)"
        }

        static func settingsModelsProviderSuggestion(id: String) -> String {
            "\(settingsModelsProviderSuggestionPrefix)\(id)"
        }

        // MARK: Настройки: Коннекторы MCP (Settings -> Connectors — AC-10)
        static let settingsNavConnectors = "settings.nav.connectors"
        static let settingsConnectorsTitle = "settings.connectors.title"
        static let settingsConnectorsPresetsGrid = "settings.connectors.presetsGrid"
        static let settingsConnectorsEmptyState = "settings.connectors.emptyState"
        static let settingsConnectorsAddForm = "settings.connectors.addForm"
        static let settingsConnectorsNameField = "settings.connectors.nameField"
        static let settingsConnectorsEndpointField = "settings.connectors.endpointField"
        static let settingsConnectorsSaveButton = "settings.connectors.saveButton"
        static let settingsConnectorsPresetGitHub = "settings.connectors.preset.github"

        // MARK: Просмотрщик изменений диффа (Diff Viewer Modal & Cards — AC-1..6)
        static let diffViewerModal = "diffViewer.modal"
        static let diffViewerCloseButton = "diffViewer.close"
        static let diffViewerScrollView = "diffViewer.scrollView"
        static let diffViewerIDEActionButton = "diffViewer.footer.ideButton"
        static let diffViewerRevertAllButton = "diffViewer.footer.revertAllButton"
        static let diffViewerFileCardPrefix = "diffViewer.card."
        static let diffViewerFileHeaderPrefix = "diffViewer.card.header."
        static let diffViewerFileOpenIDEButtonPrefix = "diffViewer.card.openIDE."
        static let diffViewerFileRevertButtonPrefix = "diffViewer.card.revert."
        static let diffViewerExpandContextButtonPrefix = "diffViewer.card.expand."

        static func diffViewerFileCard(relativePath: String) -> String {
            "\(diffViewerFileCardPrefix)\(relativePath)"
        }

        static func diffViewerFileHeader(relativePath: String) -> String {
            "\(diffViewerFileHeaderPrefix)\(relativePath)"
        }

        static func diffViewerFileOpenIDEButton(relativePath: String) -> String {
            "\(diffViewerFileOpenIDEButtonPrefix)\(relativePath)"
        }

        static func diffViewerFileRevertButton(relativePath: String) -> String {
            "\(diffViewerFileRevertButtonPrefix)\(relativePath)"
        }

        static func diffViewerExpandContextButton(id: String) -> String {
            "\(diffViewerExpandContextButtonPrefix)\(id)"
        }
    }

    /// Канонические английские заголовки (`en`) для проверок в UI-тестах.
    enum Titles {
        static let projects = "Projects"
        static let projectsSection = "Projects"
        static let conversations = "Conversations"
        static let conversationsSection = "Conversations"
        static let workspace = "Workspace"
        static let agents = "Agents"
        static let mainAgentBadge = "[MA]:"
        static let subAgent1Badge = "[SA-1]:"
        static let subAgent2Badge = "[SA-2]:"
        static let subAgent3Badge = "[SA-3]:"
        static let mainAgentBracketed = "[MA]"
        static let subAgent1Bracketed = "[SA-1]"
        static let subAgent2Bracketed = "[SA-2]"
        static let subAgent3Bracketed = "[SA-3]"
        static let tabPipeline = "Pipeline"
        static let tabHarness = "Harness"
        static let tabContext = "Context"
        static let tabTelemetry = "Telemetry"
        static let columnHooks = "Hooks"
        static let columnMCP = "MCP"
        static let columnModels = "Models"
        static let columnRulesAndSkills = "Rules / Skills"
        static let columnContext = "Context"
        static let columnTelemetry = "Telemetry"
        static let tabLogs = "Logs"
        static let tabChanges = "Changes"
        static let tabArtifacts = "Artifacts"
        static let sampleAddedDiffCount = "+64"
        static let sampleModifiedAddedDiffCount = "+18"
        static let sampleModifiedDeletedDiffCount = "-7"
        static let sampleDeletedDiffCount = "-29"
        static let scratchBadge = "Scratch"
        static let scratchSandboxHeader = "Scratch Sandbox (0o700)"
        static let newWorktreeTitle = "Work in a New Worktree"
        static let newWorktreeSubtitle = "Keeps your checkout untouched"
        static let isolatedSnapshotTitle = "Work in an Isolated Snapshot"
        static let settingsGroup = "Settings"
        static let notInProjectGroup = "Not in a project"
        static let general = "General"
        static let appearance = "Appearance"
        static let connectors = "Connectors"
        static let presetGitHubKey = "github"
        static let languageEnglish = "English (en)"
        static let languageRussian = "Русский (ru)"
    }

    /// Канонические русские заголовки (`ru`) для проверки переключения языка в UI-тестах.
    /// Идентификаторы и подписи образцовых плиток каталога (`WorkspaceSampleTileCatalog`).
    enum SampleTiles {
        static let agentCodes: [String] = ["MA"]
        static let mainAgentCode = "MA"
        static let pipelinePreToolHookTileID = "MA_pipeline_hook_pre_tool"
        static let pipelineModelThkTileID = "MA_pipeline_model_thk"
        static let pipelineModelDecTileID = "MA_pipeline_model_dec"
        static let pipelineModelExcTileID = "MA_pipeline_model_exc"
        static let skillsTagID = "skills"
        static let rulesTagID = "rules"
        static let hooksTagID = "hooks"
        static let mcpTagID = "mcp"
        static let scriptsTagID = "scripts"
        static let modelsTagID = "models"
        static let zeroSkillsChipLabel = "Skills (0)"
        static let zeroRulesChipLabel = "Rules (0)"
        static let zeroHooksChipLabel = "Hooks (0)"
        static let zeroMCPChipLabel = "MCP (0)"
        static let zeroModelsChipLabel = "Models (0)"
        static let preToolScriptsChipLabel = "Scripts (2)"

        // Метки и суффиксы идентификаторов телеметрии (AC-3, AC-4) и аудита контекста (AC-1)
        static let telemetrySummaryTileID = "MA_telemetry_summary"
        static let tagSuffixTokens = "tokens"
        static let tagSuffixInputTokens = "inputTokens"
        static let tagSuffixCachedTokens = "cachedTokens"
        static let tagSuffixOutputTokens = "outputTokens"
        static let tagSuffixDuration = "duration"
    }

    enum RussianTitles {
        static let general = "Основные"
        static let appearance = "Внешний вид"
        static let conversations = "Диалоги"
        static let models = "Модели"
        static let connectors = "Коннекторы"
        static let settingsGroup = "Настройки"
        static let projectsGroup = "Проекты"
        static let notInProjectGroup = "Вне проектов"
    }

    /// Тестовые данные для проверки поиска и фильтрации.
    enum SampleQueries {
        static let sampleText = "agent"
    }

    /// Тестовые строки для проверки композера промпта и потока сообщений агента (только цифры и пробелы для независимости от раскладки RU/EN).
    enum SamplePrompts {
        static let singleLine = "101 202 303"
        static let firstMultilineLine = "111 222"
        static let secondMultilineLine = "333 444"
        static let secondaryAgentDraft = "707 808 909"
        static let multiLineModerateLines: [String] = [
            "1001 1002",
            "2001 2002",
            "3001 3002",
            "4001 4002"
        ]
        static let multiLineOverflowLines: [String] = [
            "5001 5002",
            "6001 6002",
            "7001 7002",
            "8001 8002",
            "9001 9002",
            "1101 1102",
            "1201 1202",
            "1301 1302"
        ]
    }

    /// Стандартные пункты главного меню macOS (в английской локали запуска `-AppleLanguages (en)`).
    enum Menus {
        static let edit = "Edit"
        static let selectAll = "Select All"
        static let paste = "Paste"
    }

    /// Канонические идентификаторы, префиксы и ожидаемые тексты сценариев Slash-команд (`/` и `/grill-me`).
    enum SlashCommands {
        static let leadingSlash = "/"
        static let grillPrefixQuery = "/gr"
        static let slugPlan = "plan"
        static let slugGrillMe = "grill-me"
        static let slugGoal = "goal"
        static let slugCompact = "compact"
        static let slugLearn = "learn"
        static let allBuiltInSlugs: [String] = [slugPlan, slugGrillMe, slugGoal, slugCompact, slugLearn]

        static let grillExpandedPrefix = "/grill-me "
        static let grillDisplayBadge = "/grill-me"
        static let grillStickyChipLabel = "/grill-me · Read-Only"
        static let grillCardHeader = "Alignment Question"
        static let grillRecommendedBadge = "Recommended"
        static let rawGrillXMLTag = "<grill_me_question>"

        static let mockRecommendedOptionSuffix = ".opt_zstack_overlay"
        static let mockAlternativeOptionSuffix = ".opt_appkit_panel"
        static let mockRecommendedOptionTitle = "Mount ZStack Floating Overlay"
        static let mockFollowUpAlignmentSummary = "Architecture aligned on Mount ZStack Floating Overlay. Ready to proceed."

        static let cyrillicMidTextPrefix = "волтлудвтй "
        static let filePathNonTriggerSample = "Core/plan"
        static let planExpandedPrefix = "/plan "
        static let newlineSeparator = "\n"

        static let configFolderName = "config"
        static let skillsFolderName = "skills"
        static let skillMarkdownFileName = "SKILL.md"
        static let overflowSkillAlphaSlug = "alpha-audit"
        static let overflowSkillBetaSlug = "beta-review"
        static let overflowSkillBetaExpandedPrefix = "/beta-review "

        static func sampleSkillMarkdown(slug: String, summary: String) -> String {
            """
            ---
            name: \(slug)
            description: \(summary)
            user-invocable: true
            ---
            Follow \(slug) checklist carefully.
            """
        }
    }

    /// Канонические идентификаторы, префиксы и тестовые строки сценариев @-меншенов (AC-1..AC-8).
    enum AtMentions {
        static let leadingAt = "@"
        static let emailNonTriggerSample = "dev@coop.local"
        static let backtickNonTriggerSample = "`@explorer`"
        static let explorerQuery = "@exp"
        static let explorerTokenWithAt = "@explorer"
        static let explorerTokenWithSpace = "@explorer "
        static let explorerInsertionToken = "explorer"
        static let candidateIDExplorer = "agent:explorer"
        static let candidateIDImplementer = "agent:implementer"
        static let candidateIDReviewer = "agent:reviewer"

        static let categorySubagents = "subagents"
        static let categoryArtifacts = "artifacts"
        static let categoryMCP = "mcp_resources"
        static let categoryFilesAndFolders = "files_folders"
        static let categoryASTSymbols = "ast_symbols"
        static let categoryContextGraph = "context_graph"
        static let categoryGit = "git"

        static let allScratchCategories: [String] = [categorySubagents, categoryArtifacts, categoryMCP]
        static let allProjectCategories: [String] = [
            categoryFilesAndFolders,
            categoryASTSymbols,
            categoryContextGraph,
            categoryGit,
            categorySubagents,
            categoryArtifacts,
            categoryMCP
        ]
    }
}
