// ABOUTME: AppComposition/WorkbenchShortcutsAndNavigation.swift
// ROLE: Навигационное состояние слотов WorkbenchShell, команды системного меню, доступность и вторичные хоткеи.
// BOUNDARIES: Узкая public-граница только для WorkbenchSidebarCommands; все мутации делегируются в WorkbenchShortcutCommandExecutor.
// CONTEXT: Изолирует маршрутизацию вкладок, меню macOS и хост дополнительных сочетаний клавиш от композиции UI.

public import SwiftUI
import DesignSystem
import Domain
import PresentationState

private enum NavigationAvailabilityTokens {
    static let probeStep = 1
}

/// Реактивное состояние слотов и активных вкладок оболочки `WorkbenchShell` (SSOT для UI и глобальных команд).
@Observable
final class WorkbenchShellNavigationState {
    var layout = WorkbenchLayoutState()
    var leadingSidebarTab: WorkbenchLeadingSidebarTab = .projects
    var centerMainTab: WorkbenchCenterMainTab = .chat
    var trailingSidebarTab: WorkbenchTrailingSidebarTab = .changes
    var pendingSearchFocus = false

    init() {}

    func focusNewConversation() {
        layout.isLeftSidebarOpen = true
        leadingSidebarTab = .conversations
        centerMainTab = .chat
    }

    func toggleLeadingSidebarTab() {
        layout.isLeftSidebarOpen = true
        leadingSidebarTab = (leadingSidebarTab == .projects) ? .conversations : .projects
    }

    func selectCenterTab(_ tab: WorkbenchCenterMainTab) {
        centerMainTab = tab
    }

    func selectInspectorTab(_ tab: WorkbenchTrailingSidebarTab) {
        layout.isRightSidebarOpen = true
        trailingSidebarTab = tab
    }

    func requestSearchFocus(handler: any NavigationSearchCommandHandling?) {
        if layout.isLeftSidebarOpen, let handler {
            pendingSearchFocus = false
            handler.focusSearch()
        } else {
            layout.isLeftSidebarOpen = true
            pendingSearchFocus = true
        }
    }

    func consumePendingSearchFocusIfNeeded(handler: any NavigationSearchCommandHandling?) {
        guard pendingSearchFocus, let handler else { return }
        pendingSearchFocus = false
        handler.focusSearch()
    }
}

/// Единые правила доступности команд горячих клавиш для системного меню и дополнительных сочетаний.
@MainActor
enum WorkbenchShortcutCommandAvailability {
    static func isDisabled(_ command: AppShortcutCommandID, container: AppEnvironmentContainer) -> Bool {
        if command.requiresSelectedSession, container.workbench.projects.selectedSession == nil {
            return true
        }
        switch command.category {
        case .navigation:
            return isNavigationDisabled(command, container: container)
        case .workspace:
            return isWorkspaceDisabled(command, container: container)
        case .agent:
            return isAgentDisabled(command, container: container)
        case .codeAndTerminal:
            return isCodeAndTerminalDisabled(command, container: container)
        case .tools:
            return isToolsDisabled(command, container: container)
        }
    }

    private static func isNavigationDisabled(
        _ command: AppShortcutCommandID,
        container: AppEnvironmentContainer
    ) -> Bool {
        let projects = container.workbench.projects
        switch command {
        case .selectPreviousConversation:
            let target = projects.adjacentActiveSessionID(step: -NavigationAvailabilityTokens.probeStep)
            return target == nil || target == projects.selectedSessionID
        case .selectNextConversation:
            let target = projects.adjacentActiveSessionID(step: NavigationAvailabilityTokens.probeStep)
            return target == nil || target == projects.selectedSessionID
        default:
            return false
        }
    }

    private static func isWorkspaceDisabled(
        _ command: AppShortcutCommandID,
        container: AppEnvironmentContainer
    ) -> Bool {
        switch command {
        case .openActiveProjectSettings:
            container.workbench.projects.activeProjectID == nil
        default:
            false
        }
    }

    private static func isAgentDisabled(
        _ command: AppShortcutCommandID,
        container: AppEnvironmentContainer
    ) -> Bool {
        let workbench = container.workbench
        switch command {
        case .cancelActiveTurn:
            return !workbench.chatSession.isTurnInFlight
        case .cascadeStopAgents:
            return !workbench.chatSession.isTurnInFlight && !workbench.orchestration.isPipelineActive
        case .toggleRaceMode:
            return !workbench.promptComposer.isProjectWorkspaceActive
        default:
            return false
        }
    }

    private static func isCodeAndTerminalDisabled(
        _ command: AppShortcutCommandID,
        container: AppEnvironmentContainer
    ) -> Bool {
        let workbench = container.workbench
        switch command {
        case .openDiffViewer, .openCommitDialog:
            return workbench.sourceControl.changedFiles.isEmpty
        case .clearTerminalBuffer:
            return workbench.promptComposer.bottomInputMode != .terminal
        case .openInExternalIDE:
            return workbench.settings.externalIDE == nil
                || workbench.projects.selectedSession?.authority.rootDirectoryURL == nil
        default:
            return false
        }
    }

    private static func isToolsDisabled(
        _ command: AppShortcutCommandID,
        container: AppEnvironmentContainer
    ) -> Bool {
        switch command {
        case .contextGraphZoomIn, .contextGraphZoomOut, .contextGraphFitToScreen:
            container.shellNavigation.centerMainTab != .context
        default:
            false
        }
    }
}

/// Системное меню приложения macOS (7 компактных пунктов по Apple HIG) с динамической привязкой всех 40 команд.
public struct WorkbenchSidebarCommands: Commands {
    private static let settingsCommands: [AppShortcutCommandID] = [
        .openSettings,
        .openActiveProjectSettings
    ]
    private static let fileCreateCommands: [AppShortcutCommandID] = [
        .newConversation,
        .newProject
    ]
    private static let fileExternalCommands: [AppShortcutCommandID] = [
        .openInExternalIDE,
        .openLiveBrowser
    ]
    private static let fileSessionCommands: [AppShortcutCommandID] = [
        .togglePinSession,
        .toggleArchiveSession,
        .toggleShowArchived
    ]
    private static let editCommands: [AppShortcutCommandID] = [
        .focusSearch
    ]
    private static let viewPanelCommands: [AppShortcutCommandID] = [
        .toggleLeftSidebar,
        .toggleRightSidebar,
        .swapSidebars,
        .toggleLeadingSidebarTab,
        .toggleBottomTerminal
    ]
    private static let viewCenterTabCommands: [AppShortcutCommandID] = [
        .selectCenterTabChat,
        .selectCenterTabPipeline,
        .selectCenterTabHarness,
        .selectCenterTabContext,
        .selectCenterTabTelemetry
    ]
    private static let viewInspectorTabCommands: [AppShortcutCommandID] = [
        .selectInspectorTabChanges,
        .selectInspectorTabArtifacts,
        .selectInspectorTabLogs
    ]
    private static let viewContextGraphCommands: [AppShortcutCommandID] = [
        .contextGraphZoomIn,
        .contextGraphZoomOut,
        .contextGraphFitToScreen
    ]
    private static let viewUtilityCommands: [AppShortcutCommandID] = [
        .refreshActivePanel,
        .toggleAppearanceTheme
    ]
    private static let agentComposerCommands: [AppShortcutCommandID] = [
        .focusPromptComposer,
        .attachComposerFiles,
        .toggleVoiceInput,
        .cyclePermissionMode,
        .toggleRaceMode
    ]
    private static let agentExecutionCommands: [AppShortcutCommandID] = [
        .cancelActiveTurn,
        .cascadeStopAgents
    ]
    private static let agentNavigationCommands: [AppShortcutCommandID] = [
        .selectPreviousConversation,
        .selectNextConversation
    ]
    private static let agentCodeAndTerminalCommands: [AppShortcutCommandID] = [
        .openDiffViewer,
        .openCommitDialog,
        .clearTerminalBuffer
    ]

    /// Полный плоский реестр всех команд, выведенных в системное меню (для проверки 100% покрытия в тестах).
    static let registeredMenuCommands: [AppShortcutCommandID] =
        settingsCommands
            + fileCreateCommands
            + fileExternalCommands
            + fileSessionCommands
            + editCommands
            + viewPanelCommands
            + viewCenterTabCommands
            + viewInspectorTabCommands
            + viewContextGraphCommands
            + viewUtilityCommands
            + agentComposerCommands
            + agentExecutionCommands
            + agentNavigationCommands
            + agentCodeAndTerminalCommands

    @FocusedValue(\.navigationSearchHandler) private var searchHandler
    private let container: AppEnvironmentContainer

    public init(container: AppEnvironmentContainer) {
        self.container = container
    }

    public var body: some Commands {
        let manager = container.languageManager
        let shortcuts = container.workbench.settings.keyboardShortcuts

        CommandGroup(after: .appInfo) {
            Button(AppStrings.Updates.menuCheckForUpdates(manager: manager)) {
                Task { await container.workbench.settings.checkForAppUpdates() }
            }
            .disabled(container.workbench.settings.appUpdateStatus.isBusy)
        }

        CommandGroup(replacing: .appSettings) {
            commandButtons(Self.settingsCommands, manager: manager, shortcuts: shortcuts)
        }

        CommandGroup(replacing: .newItem) {
            fileMenuItems(manager: manager, shortcuts: shortcuts)
        }

        CommandGroup(after: .textEditing) {
            commandButtons(Self.editCommands, manager: manager, shortcuts: shortcuts)
        }

        CommandGroup(after: .sidebar) {
            viewMenuItems(manager: manager, shortcuts: shortcuts)
        }

        CommandMenu(AppStrings.Settings.menuAgentTitle(manager: manager)) {
            agentMenuItems(manager: manager, shortcuts: shortcuts)
        }

        CommandGroup(replacing: .help) {
            Button(AppStrings.Feedback.menuSendFeedback(manager: manager)) {
                container.workbench.modalRouter.present(.feedback)
            }
        }
    }

    @ViewBuilder
    private func fileMenuItems(
        manager: LanguageManager,
        shortcuts: KeyboardShortcutConfiguration
    ) -> some View {
        commandButtons(Self.fileCreateCommands, manager: manager, shortcuts: shortcuts)
        Divider()
        commandButtons(Self.fileExternalCommands, manager: manager, shortcuts: shortcuts)
        Divider()
        commandButtons(Self.fileSessionCommands, manager: manager, shortcuts: shortcuts)
    }

    @ViewBuilder
    private func viewMenuItems(
        manager: LanguageManager,
        shortcuts: KeyboardShortcutConfiguration
    ) -> some View {
        commandButtons(Self.viewPanelCommands, manager: manager, shortcuts: shortcuts)
        Divider()
        Menu(AppStrings.Settings.menuViewTabsTitle(manager: manager)) {
            commandButtons(Self.viewCenterTabCommands, manager: manager, shortcuts: shortcuts)
            Divider()
            commandButtons(Self.viewInspectorTabCommands, manager: manager, shortcuts: shortcuts)
        }
        Menu(AppStrings.Settings.menuViewContextGraphTitle(manager: manager)) {
            commandButtons(Self.viewContextGraphCommands, manager: manager, shortcuts: shortcuts)
        }
        Divider()
        commandButtons(Self.viewUtilityCommands, manager: manager, shortcuts: shortcuts)
    }

    @ViewBuilder
    private func agentMenuItems(
        manager: LanguageManager,
        shortcuts: KeyboardShortcutConfiguration
    ) -> some View {
        commandButtons(Self.agentComposerCommands, manager: manager, shortcuts: shortcuts)
        Divider()
        commandButtons(Self.agentExecutionCommands, manager: manager, shortcuts: shortcuts)
        Divider()
        commandButtons(Self.agentNavigationCommands, manager: manager, shortcuts: shortcuts)
        Divider()
        Menu(AppStrings.Settings.menuAgentCodeAndTerminalTitle(manager: manager)) {
            commandButtons(Self.agentCodeAndTerminalCommands, manager: manager, shortcuts: shortcuts)
        }
    }

    private func commandButtons(
        _ commands: [AppShortcutCommandID],
        manager: LanguageManager,
        shortcuts: KeyboardShortcutConfiguration
    ) -> some View {
        ForEach(commands) { command in
            shortcutMenuButton(for: command, manager: manager, shortcuts: shortcuts)
        }
    }

    private func shortcutMenuButton(
        for command: AppShortcutCommandID,
        manager: LanguageManager,
        shortcuts: KeyboardShortcutConfiguration
    ) -> some View {
        Button(AppStrings.Settings.shortcutCommandTitle(command, manager: manager)) {
            WorkbenchShortcutCommandExecutor.execute(
                command,
                container: container,
                searchHandler: searchHandler
            )
        }
        .keyboardShortcut(shortcuts.primaryChord(for: command)?.swiftUIKeyboardShortcut)
        .disabled(WorkbenchShortcutCommandAvailability.isDisabled(command, container: container))
    }
}

/// Невидимый хост дополнительных (2-го и 3-го) сочетаний клавиш, работающих через `NSWindow.performKeyEquivalent`.
struct WorkbenchSecondaryShortcutTriggersView: View {
    let container: AppEnvironmentContainer
    let searchHandler: any NavigationSearchCommandHandling?

    var body: some View {
        let shortcuts = container.workbench.settings.keyboardShortcuts
        ZStack {
            ForEach(AppShortcutCommandID.allCases) { command in
                let isDisabled = WorkbenchShortcutCommandAvailability.isDisabled(command, container: container)
                ForEach(Array(shortcuts.secondaryChords(for: command).enumerated()), id: \.offset) { _, chord in
                    if let nativeShortcut = chord.swiftUIKeyboardShortcut {
                        Button(String()) {
                            WorkbenchShortcutCommandExecutor.execute(
                                command,
                                container: container,
                                searchHandler: searchHandler
                            )
                        }
                        .keyboardShortcut(nativeShortcut)
                        .disabled(isDisabled)
                    }
                }
            }
        }
        .opacity(0)
        .frame(width: 0, height: 0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
