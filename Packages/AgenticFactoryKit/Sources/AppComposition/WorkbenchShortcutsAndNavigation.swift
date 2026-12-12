// ABOUTME: AppComposition/WorkbenchShortcutsAndNavigation.swift
// ROLE: Навигационное состояние слотов WorkbenchShell, команды системного меню и единый исполнитель глобальных шорткатов.
// BOUNDARIES: Узкая public-граница только для WorkbenchSidebarCommands; все мутации состояния идут через сторы и WorkbenchEventDispatcher.
// CONTEXT: Изолирует маршрутизацию вкладок и обработку глобальных горячих клавиш от композиции UI в WorkbenchRootView по принципу SRP.

public import SwiftUI
import DesignSystem
import Domain
import PresentationState

/// Реактивное состояние слотов и активных вкладок оболочки `WorkbenchShell` (SSOT для UI и глобальных команд).
@Observable
final class WorkbenchShellNavigationState {
    var layout = WorkbenchLayoutState()
    var leadingSidebarTab: WorkbenchLeadingSidebarTab = .projects
    var centerMainTab: WorkbenchCenterMainTab = .chat
    var pendingSearchFocus = false

    init() {}

    func focusNewConversation() {
        layout.isLeftSidebarOpen = true
        leadingSidebarTab = .conversations
        centerMainTab = .chat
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

/// Команды меню приложения для создания диалогов/проектов, поиска (`⌘F`) и быстрых действий с активной сессией.
public struct WorkbenchSidebarCommands: Commands {
    @FocusedValue(\.navigationSearchHandler) private var searchHandler
    private let container: AppEnvironmentContainer

    public init(container: AppEnvironmentContainer) {
        self.container = container
    }

    public var body: some Commands {
        let manager = container.languageManager
        let shortcuts = container.workbench.settings.keyboardShortcuts
        let hasSelectedSession = container.workbench.projects.selectedSession != nil

        CommandGroup(replacing: .newItem) {
            shortcutMenuButton(
                for: .newConversation,
                manager: manager,
                shortcuts: shortcuts,
                hasSelectedSession: hasSelectedSession
            )

            shortcutMenuButton(
                for: .newProject,
                manager: manager,
                shortcuts: shortcuts,
                hasSelectedSession: hasSelectedSession
            )
        }

        CommandGroup(after: .textEditing) {
            shortcutMenuButton(
                for: .focusSearch,
                manager: manager,
                shortcuts: shortcuts,
                hasSelectedSession: hasSelectedSession
            )

            Divider()

            shortcutMenuButton(
                for: .togglePinSession,
                manager: manager,
                shortcuts: shortcuts,
                hasSelectedSession: hasSelectedSession
            )

            shortcutMenuButton(
                for: .toggleArchiveSession,
                manager: manager,
                shortcuts: shortcuts,
                hasSelectedSession: hasSelectedSession
            )
        }
    }

    private func shortcutMenuButton(
        for command: AppShortcutCommandID,
        manager: LanguageManager,
        shortcuts: KeyboardShortcutConfiguration,
        hasSelectedSession: Bool
    ) -> some View {
        Button(AppStrings.Settings.shortcutCommandTitle(command, manager: manager)) {
            WorkbenchShortcutCommandExecutor.execute(
                command,
                container: container,
                searchHandler: searchHandler
            )
        }
        .keyboardShortcut(shortcuts.primaryChord(for: command)?.swiftUIKeyboardShortcut)
        .disabled(command.requiresSelectedSession && !hasSelectedSession)
    }
}

/// Единый исполнитель глобальных команд шорткатов (SSOT для системного меню и дополнительных сочетаний окна).
enum WorkbenchShortcutCommandExecutor {
    static func execute(
        _ command: AppShortcutCommandID,
        container: AppEnvironmentContainer,
        searchHandler: any NavigationSearchCommandHandling?
    ) {
        switch command {
        case .newConversation:
            container.shellNavigation.focusNewConversation()
            container.workbench.dispatcher.dispatch(.beginNewChatDraft(projectID: nil))
        case .newProject:
            Task { await container.workbench.projects.pickAndAddProject() }
        case .focusSearch:
            container.shellNavigation.requestSearchFocus(handler: searchHandler)
        case .togglePinSession:
            guard let session = container.workbench.projects.selectedSession else { return }
            Task {
                await container.workbench.projects.setSessionPinned(
                    id: session.sessionID,
                    isPinned: !session.isPinned
                )
            }
        case .toggleArchiveSession:
            guard let session = container.workbench.projects.selectedSession else { return }
            Task {
                await container.workbench.projects.setSessionArchived(
                    id: session.sessionID,
                    isArchived: !session.isArchived
                )
            }
        }
    }
}

/// Невидимый хост дополнительных (2-го и 3-го) сочетаний клавиш, работающих через `NSWindow.performKeyEquivalent`.
struct WorkbenchSecondaryShortcutTriggersView: View {
    let container: AppEnvironmentContainer
    let searchHandler: any NavigationSearchCommandHandling?

    var body: some View {
        let shortcuts = container.workbench.settings.keyboardShortcuts
        let hasSelectedSession = container.workbench.projects.selectedSession != nil
        ZStack {
            ForEach(AppShortcutCommandID.allCases) { command in
                let isDisabled = command.requiresSelectedSession && !hasSelectedSession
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
