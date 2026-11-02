//
//  ContentView.swift
//  MCP Coop: Agentic Factory - AI Workflows & Harness Wizard
//  Корневой координатор окна и адаптивного сплит-контейнера (Clean Architecture / AC-1..AC-10)
//  Навигация для ИИ (Related Files):
//  - Боковая панель: Features/Sidebar/Views/SidebarView.swift, Features/Sidebar/ViewModels/SidebarViewModel.swift
//  - Модальное окно настроек: Features/Settings/Views/SettingsModalView.swift
//  - Координатор рантайма: Core/Runtime/Kernel/WorkspaceRuntimeCoordinator.swift
//
//  Created by Виталий Шпаковский on 28/10/2026.
//

import SwiftUI

/// Корневое представление приложения, связывающее тему, модальные окна и сплит-навигацию.
struct ContentView: View {
    @State private var themeManager = ThemeManager.shared
    @State private var languageManager = LanguageManager.shared
    @State private var sidebarViewModel = SidebarViewModel()
    @State private var showSettings: Bool = false
    @State private var requestedSettingsSection: SettingsSection = .general

    private var activePalette: any ThemePalette {
        themeManager.activePalette
    }

    private var activeLocale: Locale {
        languageManager.activeLocale
    }

    var body: some View {
        GeometryReader { windowProxy in
            RootSplitView(
                sidebarViewModel: sidebarViewModel,
                showSettings: $showSettings,
                requestedSettingsSection: $requestedSettingsSection
            )
            .sheet(isPresented: $showSettings) {
                SettingsModalView(
                    isPresented: $showSettings,
                    parentSize: windowProxy.size,
                    initialSection: requestedSettingsSection,
                    projects: sidebarViewModel.projects,
                    themeManager: themeManager,
                    languageManager: languageManager
                )
                .appAppearanceEnvironment(palette: activePalette, locale: activeLocale)
            }
        }
        .appAppearanceEnvironment(palette: activePalette, locale: activeLocale)
        .focusedSceneValue(\.sidebarCommandHandler, sidebarViewModel)
    }
}

// MARK: - Root Split View

/// Адаптивный двухколоночный контейнер (`Sidebar` + `Workspace / Inspector`).
private struct RootSplitView: View {
    @Environment(\.theme) private var theme
    @Bindable var sidebarViewModel: SidebarViewModel
    @Binding var showSettings: Bool
    @Binding var requestedSettingsSection: SettingsSection
    @State private var workspaceViewModel = WorkspaceViewModel()
    @State private var inspectorViewModel = InspectorViewModel()
    @State private var runtimeCoordinator = WorkspaceRuntimeCoordinator()

    var body: some View {
#if os(macOS)
        HStack(spacing: 0) {
            if sidebarViewModel.placement == .leading {
                sidebarColumn
                verticalDivider
                workspaceScene
            } else {
                workspaceScene
                verticalDivider
                sidebarColumn
            }
        }
        .toolbar {
            ToolbarItem(placement: .navigation) {
                HStack(spacing: theme.dimensions.iconGroupSpacing) {
                    AppIconButton(
                        systemImage: sidebarViewModel.placement.toggleSidebarSymbol,
                        tooltip: sidebarViewModel.mode.toggleTooltip,
                        variant: .minimal,
                        controlSize: .regular,
                        imageScale: .large,
                        action: sidebarViewModel.toggleSidebarMode
                    )
                    .accessibilityIdentifier(AppAccessibilityIDs.toggleSidebarButton)
                    .keyboardShortcut(AppShortcuts.toggleSidebarKey, modifiers: [.command, .control])

                    AppIconButton(
                        systemImage: sidebarViewModel.placement.moveSidebarSymbol,
                        tooltip: sidebarViewModel.placement.moveSidebarTooltip,
                        variant: .minimal,
                        controlSize: .regular,
                        imageScale: .large,
                        action: sidebarViewModel.toggleSidebarPlacement
                    )
                    .accessibilityIdentifier(AppAccessibilityIDs.moveSidebarButton)
                    .keyboardShortcut(AppShortcuts.toggleSidebarKey, modifiers: [.command, .shift])
                }
            }
            .sharedBackgroundVisibility(.hidden)

            ToolbarItem(placement: .principal) {
                Text(AppStrings.appTitle)
                    .font(theme.typography.windowTitle)
                    .foregroundStyle(theme.textPrimary)
            }
            .sharedBackgroundVisibility(.hidden)
        }
#else
        NavigationStack {
            sidebarColumn
        }
#endif
    }

    private var sidebarColumn: some View {
        SidebarView(
            viewModel: sidebarViewModel,
            onOpenSettings: {
                requestedSettingsSection = .general
                showSettings = true
            }
        )
    }

    private var workspaceScene: some View {
        WorkspaceSplitView(
            isMirrored: sidebarViewModel.placement.isTrailing,
            viewModel: workspaceViewModel
        ) { inspectorWidth in
            InspectorView(
                width: inspectorWidth,
                viewModel: inspectorViewModel
            )
        }
        .onAppear(perform: bindRuntimeCoordinator)
    }

    /// Связывает `WorkspaceRuntimeCoordinator` с `Inspector`, `SidebarViewModel` и `WorkspaceViewModel` (`AC-1..AC-10`).
    private func bindRuntimeCoordinator() {
        let inspectorVM = inspectorViewModel
        let workspaceVM = workspaceViewModel
        let sidebarVM = sidebarViewModel
        let coordinator = runtimeCoordinator

        coordinator.onLogRecordEmitted = { [weak inspectorVM] record in
            inspectorVM?.logsViewModel.appendEntry(level: record.level, actorTag: record.actorTag, message: record.message)
        }
        coordinator.onSidebarCatalogDidChange = { [weak sidebarVM] projects, manifests, activeSessionID in
            sidebarVM?.applyCatalog(projects: projects, manifests: manifests, activeSessionID: activeSessionID)
        }
        coordinator.onConversationHistoryLoaded = { [weak workspaceVM] history in
            workspaceVM?.replaceConversationMessages(history)
        }
        sidebarVM.onCreateNewConversation = { [weak coordinator, weak workspaceVM] in
            guard let coordinator else { return }
            let hookTileIDs = workspaceVM?.activeSession.activeHookTileIDs ?? []
            Task { _ = try? await coordinator.startNewSession(activeHookTileIDs: hookTileIDs) }
        }
        sidebarVM.onAddProjectFolder = { [weak coordinator] folderURL in
            guard let coordinator else { return }
            Task { _ = try? await coordinator.registerProjectFolder(at: folderURL) }
        }
        sidebarVM.onDeleteProject = { [weak coordinator] projectID in
            guard let coordinator else { return }
            Task { try? await coordinator.removeProject(id: projectID) }
        }
        sidebarVM.onOpenProjectSettings = { project in
            requestedSettingsSection = .project(project)
            showSettings = true
        }
        sidebarVM.onCreateNewProjectConversation = { [weak coordinator, weak workspaceVM] project in
            guard let coordinator else { return }
            let hookTileIDs = workspaceVM?.activeSession.activeHookTileIDs ?? []
            Task { _ = try? await coordinator.startNewProjectSession(for: project, activeHookTileIDs: hookTileIDs) }
        }
        sidebarVM.onSelectConversation = { [weak coordinator, weak workspaceVM] sessionID in
            guard let coordinator else { return }
            let hookTileIDs = workspaceVM?.activeSession.activeHookTileIDs ?? []
            Task { _ = try? await coordinator.switchToSession(sessionID: sessionID, activeHookTileIDs: hookTileIDs) }
        }
        sidebarVM.onRenameConversation = { [weak coordinator] sessionID, newTitle in
            Task { await coordinator?.renameSession(id: sessionID, newTitle: newTitle) }
        }
        sidebarVM.onTogglePinConversation = { [weak coordinator] sessionID in
            Task { await coordinator?.togglePinSession(id: sessionID) }
        }
        sidebarVM.onToggleArchiveConversation = { [weak coordinator] sessionID in
            Task { await coordinator?.toggleArchiveSession(id: sessionID) }
        }
        sidebarVM.onToggleUnreadConversation = { [weak coordinator] sessionID in
            Task { await coordinator?.toggleUnreadSession(id: sessionID) }
        }
        sidebarVM.onDeleteConversation = { [weak coordinator, weak workspaceVM] sessionID in
            let hookTileIDs = workspaceVM?.activeSession.activeHookTileIDs ?? []
            Task { await coordinator?.deleteSession(id: sessionID, activeHookTileIDs: hookTileIDs) }
        }
        sidebarVM.onPromoteConversationToProject = { [weak coordinator, weak workspaceVM] sessionID, project in
            let hookTileIDs = workspaceVM?.activeSession.activeHookTileIDs ?? []
            Task { await coordinator?.promoteScratchSession(id: sessionID, to: project, activeHookTileIDs: hookTileIDs) }
        }
        workspaceVM.onPromptSubmitted = { [weak coordinator] actorTag, prompt, hookTileIDs in
            Task { _ = try? await coordinator?.submitPrompt(prompt, actorTag: actorTag, activeHookTileIDs: hookTileIDs) }
        }
        Task { await coordinator.refreshSidebarCatalog() }
    }

    private var verticalDivider: some View {
        AppDivider(.vertical)
            .ignoresSafeArea()
    }
}
