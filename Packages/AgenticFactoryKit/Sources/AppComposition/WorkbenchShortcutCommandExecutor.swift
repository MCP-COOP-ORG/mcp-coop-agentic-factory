// ABOUTME: AppComposition/WorkbenchShortcutCommandExecutor.swift
// ROLE: Единый диспетчер выполнения всех 40 глобальных команд горячих клавиш по категориям.
// BOUNDARIES: Вызывает только сторы WorkbenchStateContainer, shellNavigation и WorkspaceSystemService без прямой логики UI.
// CONTEXT: Изолирует исполнение команд системного меню и дополнительных сочетаний от декларативного кода WorkbenchSidebarCommands.

internal import AppKit
import DesignSystem
import Domain
import FeatureTerminal
import PresentationState

private enum ExecutorTokens {
    static let nextConversationStep = 1
    static let previousConversationStep = -nextConversationStep
}

/// Единый исполнитель глобальных команд шорткатов (SSOT для системного меню и дополнительных сочетаний окна).
@MainActor
enum WorkbenchShortcutCommandExecutor {
    static func execute(
        _ command: AppShortcutCommandID,
        container: AppEnvironmentContainer,
        searchHandler: any NavigationSearchCommandHandling?
    ) {
        switch command.category {
        case .navigation:
            executeNavigation(command, container: container, searchHandler: searchHandler)
        case .workspace:
            executeWorkspace(command, container: container)
        case .agent:
            executeAgent(command, container: container)
        case .codeAndTerminal:
            executeCodeAndTerminal(command, container: container)
        case .tools:
            executeTools(command, container: container)
        }
    }

    // MARK: - Навигация

    private static func executeNavigation(
        _ command: AppShortcutCommandID,
        container: AppEnvironmentContainer,
        searchHandler: any NavigationSearchCommandHandling?
    ) {
        let workbench = container.workbench
        switch command {
        case .newConversation:
            container.shellNavigation.focusNewConversation()
            workbench.dispatcher.dispatch(.beginNewChatDraft(projectID: nil))
        case .newProject:
            Task { await workbench.projects.pickAndAddProject() }
        case .focusSearch:
            container.shellNavigation.requestSearchFocus(handler: searchHandler)
        case .selectPreviousConversation:
            selectAdjacentConversation(step: ExecutorTokens.previousConversationStep, container: container)
        case .selectNextConversation:
            selectAdjacentConversation(step: ExecutorTokens.nextConversationStep, container: container)
        case .togglePinSession:
            guard let session = workbench.projects.selectedSession else { return }
            Task { await workbench.projects.setSessionPinned(id: session.sessionID, isPinned: !session.isPinned) }
        case .toggleArchiveSession:
            guard let session = workbench.projects.selectedSession else { return }
            Task { await workbench.projects.setSessionArchived(id: session.sessionID, isArchived: !session.isArchived) }
        case .toggleShowArchived:
            workbench.projects.toggleShowArchived()
        case .toggleLeadingSidebarTab:
            container.shellNavigation.toggleLeadingSidebarTab()
        default:
            break
        }
    }

    private static func selectAdjacentConversation(step: Int, container: AppEnvironmentContainer) {
        let projects = container.workbench.projects
        guard let targetID = projects.adjacentActiveSessionID(step: step),
              targetID != projects.selectedSessionID else {
            return
        }
        container.workbench.dispatcher.dispatch(.selectSession(targetID))
    }

    // MARK: - Окно и вкладки

    private static func executeWorkspace(
        _ command: AppShortcutCommandID,
        container: AppEnvironmentContainer
    ) {
        let navigation = container.shellNavigation
        let workbench = container.workbench
        switch command {
        case .openSettings:
            workbench.modalRouter.present(.settings())
        case .openActiveProjectSettings:
            guard let projectID = workbench.projects.activeProjectID else { return }
            workbench.modalRouter.present(.settings(.project(id: projectID)))
        case .toggleLeftSidebar:
            navigation.layout.toggleLeftSidebar()
        case .toggleRightSidebar:
            navigation.layout.toggleRightSidebar()
        case .swapSidebars:
            navigation.layout.swapSidebars()
        case .toggleBottomTerminal:
            toggleBottomTerminal(container: container)
        case .selectCenterTabChat:
            navigation.selectCenterTab(.chat)
        case .selectCenterTabPipeline:
            navigation.selectCenterTab(.pipeline)
        case .selectCenterTabHarness:
            navigation.selectCenterTab(.harness)
        case .selectCenterTabContext:
            navigation.selectCenterTab(.context)
        case .selectCenterTabTelemetry:
            navigation.selectCenterTab(.telemetry)
        case .selectInspectorTabChanges:
            navigation.selectInspectorTab(.changes)
        case .selectInspectorTabArtifacts:
            navigation.selectInspectorTab(.artifacts)
        case .selectInspectorTabLogs:
            navigation.selectInspectorTab(.logs)
        default:
            break
        }
    }

    private static func toggleBottomTerminal(container: AppEnvironmentContainer) {
        let composer = container.workbench.promptComposer
        let nextMode: WorkspaceBottomInputMode = composer.bottomInputMode == .terminal ? .prompt : .terminal
        composer.bottomInputMode = nextMode
        if nextMode == .prompt {
            composer.requestEditorFocus()
        } else if let sessionID = container.workbench.projects.selectedSessionID {
            TerminalSessionPool.shared.focusTerminal(for: sessionID)
        }
    }

    // MARK: - Агент и промпт

    private static func executeAgent(
        _ command: AppShortcutCommandID,
        container: AppEnvironmentContainer
    ) {
        let workbench = container.workbench
        let composer = workbench.promptComposer
        switch command {
        case .focusPromptComposer:
            composer.bottomInputMode = .prompt
            composer.requestEditorFocus()
        case .cancelActiveTurn:
            Task { await workbench.chatSession.cancelTurn() }
        case .cascadeStopAgents:
            Task { await workbench.orchestration.requestCascadeStop() }
        case .attachComposerFiles:
            composer.bottomInputMode = .prompt
            Task { await composer.pickAttachments(mode: .files) }
        case .toggleVoiceInput:
            Task {
                if composer.voiceState.isActive {
                    await composer.stopVoiceRecording()
                } else {
                    await composer.startVoiceRecording()
                }
            }
        case .cyclePermissionMode:
            composer.cycleLocalPermissionMode(isMicroVMReady: workbench.chatSession.isMicroVMImageReady)
        case .toggleRaceMode:
            guard composer.isProjectWorkspaceActive else { return }
            composer.toggleRaceMode()
        default:
            break
        }
    }

    // MARK: - Код и терминал

    private static func executeCodeAndTerminal(
        _ command: AppShortcutCommandID,
        container: AppEnvironmentContainer
    ) {
        let workbench = container.workbench
        switch command {
        case .openDiffViewer:
            guard let sessionID = workbench.projects.selectedSessionID,
                  let firstFile = workbench.sourceControl.changedFiles.first else {
                return
            }
            workbench.modalRouter.present(.diffViewer(sessionID: sessionID, initialFilePath: firstFile.relativePath))
        case .openCommitDialog:
            container.shellNavigation.selectInspectorTab(.changes)
            workbench.sourceControl.requestOpenCommitPopover()
        case .clearTerminalBuffer:
            guard workbench.promptComposer.bottomInputMode == .terminal,
                  let sessionID = workbench.projects.selectedSessionID else {
                return
            }
            TerminalSessionPool.shared.clearBuffer(for: sessionID)
        case .openInExternalIDE:
            guard let ide = workbench.settings.externalIDE,
                  let targetURL = workbench.projects.selectedSession?.authority.rootDirectoryURL else {
                return
            }
            _ = container.services.workspaceSystem.openInExternalIDE(targetURL: targetURL, ide: ide)
        default:
            break
        }
    }

    // MARK: - Инструменты и граф контекста

    private static func executeTools(
        _ command: AppShortcutCommandID,
        container: AppEnvironmentContainer
    ) {
        switch command {
        case .refreshActivePanel:
            refreshActivePanel(container: container)
        case .openLiveBrowser:
            container.workbench.chatSession.openLiveBrowser()
        case .contextGraphZoomIn:
            requestContextGraphCamera(.zoomIn, container: container)
        case .contextGraphZoomOut:
            requestContextGraphCamera(.zoomOut, container: container)
        case .contextGraphFitToScreen:
            requestContextGraphCamera(.fitToScreen, container: container)
        case .toggleAppearanceTheme:
            toggleAppearanceTheme(container: container)
        default:
            break
        }
    }

    private static func refreshActivePanel(container: AppEnvironmentContainer) {
        let workbench = container.workbench
        if case .browserTakeover = workbench.modalRouter.activeSheet {
            Task { await workbench.browserSession.browserReloadOrStop() }
            return
        }
        switch container.shellNavigation.centerMainTab {
        case .context:
            Task { await workbench.orchestration.resetAndRefreshContextGraph() }
        case .harness:
            Task { await workbench.orchestration.syncMCPServers() }
        case .chat, .pipeline, .telemetry:
            Task { await workbench.sourceControl.scanChanges() }
        }
    }

    private static func requestContextGraphCamera(
        _ kind: ContextGraphCameraShortcutKind,
        container: AppEnvironmentContainer
    ) {
        guard container.shellNavigation.centerMainTab == .context else { return }
        container.workbench.orchestration.requestContextGraphCamera(kind)
    }

    private static func toggleAppearanceTheme(container: AppEnvironmentContainer) {
        let settings = container.workbench.settings
        let targetMode: AppThemeMode
        switch settings.themeMode {
        case .light:
            targetMode = .dark
        case .dark:
            targetMode = .light
        case .system:
            let isSystemDark = NSApp?.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            targetMode = isSystemDark ? .light : .dark
        }
        Task { await settings.setThemeMode(targetMode) }
    }
}
