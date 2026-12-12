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

/// Системное меню приложения macOS с динамической привязкой всех 40 команд из `SettingsStore.keyboardShortcuts`.
public struct WorkbenchSidebarCommands: Commands {
    private static let settingsCommands: [AppShortcutCommandID] = [
        .openSettings,
        .openActiveProjectSettings
    ]
    private static let newItemCommands: [AppShortcutCommandID] = [
        .newConversation,
        .newProject
    ]
    private static let sidebarNavigationCommands: [AppShortcutCommandID] = [
        .selectPreviousConversation,
        .selectNextConversation,
        .togglePinSession,
        .toggleArchiveSession,
        .toggleShowArchived,
        .toggleLeadingSidebarTab
    ]
    private static let workspaceMenuCommands: [AppShortcutCommandID] = AppShortcutCommandID
        .commands(in: .workspace)
        .filter { $0 != .openSettings && $0 != .openActiveProjectSettings }

    @FocusedValue(\.navigationSearchHandler) private var searchHandler
    private let container: AppEnvironmentContainer

    public init(container: AppEnvironmentContainer) {
        self.container = container
    }

    public var body: some Commands {
        let manager = container.languageManager
        let shortcuts = container.workbench.settings.keyboardShortcuts

        CommandGroup(replacing: .appSettings) {
            ForEach(Self.settingsCommands) { command in
                shortcutMenuButton(for: command, manager: manager, shortcuts: shortcuts)
            }
        }

        CommandGroup(replacing: .newItem) {
            ForEach(Self.newItemCommands) { command in
                shortcutMenuButton(for: command, manager: manager, shortcuts: shortcuts)
            }
        }

        CommandGroup(after: .textEditing) {
            shortcutMenuButton(for: .focusSearch, manager: manager, shortcuts: shortcuts)
            Divider()
            ForEach(Self.sidebarNavigationCommands) { command in
                shortcutMenuButton(for: command, manager: manager, shortcuts: shortcuts)
            }
        }

        categoryCommandMenu(
            .workspace,
            commands: Self.workspaceMenuCommands,
            manager: manager,
            shortcuts: shortcuts
        )
        categoryCommandMenu(
            .agent,
            commands: AppShortcutCommandID.commands(in: .agent),
            manager: manager,
            shortcuts: shortcuts
        )
        categoryCommandMenu(
            .codeAndTerminal,
            commands: AppShortcutCommandID.commands(in: .codeAndTerminal),
            manager: manager,
            shortcuts: shortcuts
        )
        categoryCommandMenu(
            .tools,
            commands: AppShortcutCommandID.commands(in: .tools),
            manager: manager,
            shortcuts: shortcuts
        )
    }

    private func categoryCommandMenu(
        _ category: AppShortcutCategory,
        commands: [AppShortcutCommandID],
        manager: LanguageManager,
        shortcuts: KeyboardShortcutConfiguration
    ) -> some Commands {
        CommandMenu(AppStrings.Settings.shortcutCategoryTitle(category, manager: manager)) {
            ForEach(commands) { command in
                shortcutMenuButton(for: command, manager: manager, shortcuts: shortcuts)
            }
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
