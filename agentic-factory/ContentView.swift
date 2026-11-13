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
#if os(macOS)
import AppKit
#endif

/// Корневое представление приложения, связывающее тему, модальные окна и сплит-навигацию.
struct ContentView: View {
    @State private var themeManager = ThemeManager.shared
    @State private var languageManager = LanguageManager.shared
    @State private var sidebarViewModel = SidebarViewModel()
    @State private var runtimeCoordinator = WorkspaceRuntimeCoordinator()
    @State private var showSettings: Bool = false
    @State private var requestedSettingsSection: SettingsSection = .general
    @State private var showDiffViewer: Bool = false
    @State private var diffViewerViewModel = AgentDiffViewerViewModel()
    @State private var showBrowserViewer: Bool = false
    @State private var browserViewerViewModel = AgentBrowserViewModel()

    private var activePalette: any ThemePalette { themeManager.activePalette }
    private var activeLocale: Locale { languageManager.activeLocale }

    var body: some View {
        GeometryReader { windowProxy in
            RootSplitView(
                sidebarViewModel: sidebarViewModel,
                runtimeCoordinator: runtimeCoordinator,
                diffViewerViewModel: diffViewerViewModel,
                browserViewerViewModel: browserViewerViewModel,
                showSettings: $showSettings,
                requestedSettingsSection: $requestedSettingsSection,
                showDiffViewer: $showDiffViewer,
                showBrowserViewer: $showBrowserViewer
            )
            .sheet(isPresented: $showSettings) {
                SettingsModalView(
                    isPresented: $showSettings,
                    parentSize: windowProxy.size,
                    initialSection: requestedSettingsSection,
                    projects: sidebarViewModel.projects,
                    models: runtimeCoordinator.modelCatalogConfiguration.models,
                    mcpServers: runtimeCoordinator.activeHarnessCatalog.mcpServers,
                    mcpSnapshots: runtimeCoordinator.mcpServerSnapshots,
                    onSaveModel: { descriptor, apiKey in
                        runtimeCoordinator.saveModel(descriptor, apiKey: apiKey)
                    },
                    onSetDefaultModel: { modelID in
                        runtimeCoordinator.setDefaultModel(id: modelID)
                    },
                    onDeleteModel: { modelID in
                        runtimeCoordinator.deleteModel(id: modelID)
                    },
                    onSaveMCPConnector: { draft, secrets in
                        Task { try? await runtimeCoordinator.saveMCPServerConfiguration(draft, secrets: secrets) }
                    },
                    onTestMCPConnector: { server in
                        Task { await runtimeCoordinator.connectOrTestMCPServer(server) }
                    },
                    onDeleteMCPConnector: { server in
                        Task { try? await runtimeCoordinator.deleteMCPServerConfiguration(server) }
                    },
                    onSetProjectTrust: { projectID, isTrusted in
                        Task { await runtimeCoordinator.setProjectTrust(isTrusted, for: projectID) }
                    },
                    onAddProjectAllowedDomain: { projectID, domain in
                        Task { _ = await runtimeCoordinator.addAllowedNetworkDomain(domain, for: projectID) }
                    },
                    onRemoveProjectAllowedDomain: { projectID, domain in
                        Task { _ = await runtimeCoordinator.removeAllowedNetworkDomain(domain, for: projectID) }
                    },
                    sandboxRoutingPolicy: runtimeCoordinator.sandboxRoutingPolicy,
                    microVMRuntimeStatus: runtimeCoordinator.microVMRuntimeStatus,
                    onSelectSandboxRoutingPolicy: { policy in
                        runtimeCoordinator.setSandboxRoutingPolicy(policy)
                    },
                    onDownloadMicroVMRuntime: {
                        Task { await runtimeCoordinator.downloadMicroVMRuntime() }
                    },
                    onRemoveMicroVMRuntime: {
                        Task { await runtimeCoordinator.removeMicroVMRuntime() }
                    },
                    themeManager: themeManager,
                    languageManager: languageManager
                )
                .appAppearanceEnvironment(palette: activePalette, locale: activeLocale)
            }
            .sheet(isPresented: $showDiffViewer) {
                AgentDiffViewerModalView(
                    isPresented: $showDiffViewer,
                    viewModel: diffViewerViewModel,
                    parentSize: windowProxy.size
                )
                .appAppearanceEnvironment(palette: activePalette, locale: activeLocale)
            }
            .sheet(isPresented: $showBrowserViewer) {
                AgentBrowserModalView(
                    isPresented: $showBrowserViewer,
                    viewModel: browserViewerViewModel,
                    parentSize: windowProxy.size
                )
                .appAppearanceEnvironment(palette: activePalette, locale: activeLocale)
            }
        }
        .appAppearanceEnvironment(palette: activePalette, locale: activeLocale)
        .background(
            ZStack {
                activePalette.surfaceWindow
                AppBackgroundPatternView()
            }
            .ignoresSafeArea()
        )
        .focusedSceneValue(\.sidebarCommandHandler, sidebarViewModel)
    }
}

// MARK: - Root Split View

/// Адаптивный двухколоночный контейнер (`Sidebar` + `Workspace / Inspector`).
private struct RootSplitView: View {
    @Environment(\.theme) private var theme
    @Bindable var sidebarViewModel: SidebarViewModel
    @Bindable var runtimeCoordinator: WorkspaceRuntimeCoordinator
    @Bindable var diffViewerViewModel: AgentDiffViewerViewModel
    @Bindable var browserViewerViewModel: AgentBrowserViewModel
    @Binding var showSettings: Bool
    @Binding var requestedSettingsSection: SettingsSection
    @Binding var showDiffViewer: Bool
    @Binding var showBrowserViewer: Bool
    @State private var workspaceViewModel = WorkspaceViewModel()
    @State private var inspectorViewModel = InspectorViewModel()
    @State private var hasBoundRuntimeCoordinator: Bool = false
    private let systemService: any WorkspaceSystemIntegrating = MacOSWorkspaceSystemService()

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
        .onAppear(perform: bindRuntimeCoordinator)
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
        NavigationStack { sidebarColumn }
#endif
    }

    private var sidebarColumn: some View {
        SidebarView(viewModel: sidebarViewModel) {
            requestedSettingsSection = .general
            showSettings = true
        }
    }

    private var workspaceScene: some View {
        WorkspaceSplitView(
            isMirrored: sidebarViewModel.placement.isTrailing,
            viewModel: workspaceViewModel
        ) { inspectorWidth in
            InspectorView(width: inspectorWidth, viewModel: inspectorViewModel)
        }
        .focusedSceneValue(\.workspaceCommandHandler, workspaceViewModel)
        .onChange(of: theme.id) { _, _ in
            workspaceViewModel.terminalSessionPool.applyThemeToAll(theme)
        }
#if os(macOS)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Self.refreshInspectorTab(inspectorViewModel.selectedTab, using: runtimeCoordinator)
        }
#endif
    }

    /// Реактивно актуализирует поток `Changes` или `Artifacts` активной сессии при переключении вкладки инспектора или возврате фокуса окна приложения (`100% DRY`).
    private static func refreshInspectorTab(
        _ tab: InspectorTab,
        using coordinator: WorkspaceRuntimeCoordinator?
    ) {
        guard !SandboxTokens.isRunningInUnitTestProcess else {
            return
        }
        switch tab {
        case .changes:
            Task { await coordinator?.refreshActiveSessionChanges() }
        case .artifacts:
            Task { await coordinator?.refreshActiveSessionArtifacts() }
        case .logs:
            break
        }
    }

    /// Связывает `WorkspaceRuntimeCoordinator` с `Inspector`, `SidebarViewModel` и `WorkspaceViewModel` ровно один раз на жизненный цикл сцены (`AC-1..AC-10`).
    private func bindRuntimeCoordinator() {
        guard !hasBoundRuntimeCoordinator else { return }
        hasBoundRuntimeCoordinator = true
        let inspectorVM = inspectorViewModel
        let workspaceVM = workspaceViewModel
        let sidebarVM = sidebarViewModel
        let coordinator = runtimeCoordinator
        let browserVM = browserViewerViewModel

        coordinator.onLogRecordEmitted = { [weak inspectorVM] record in
            inspectorVM?.logsViewModel.appendEntry(level: record.level, actorTag: record.actorTag, message: record.message)
        }
        coordinator.onSessionLogsReplaced = { [weak inspectorVM] records in
            inspectorVM?.logsViewModel.replaceWithRuntimeRecords(records)
        }
        coordinator.onSessionChangesReplaced = { [weak inspectorVM] files in
            inspectorVM?.changesViewModel.replaceWithRuntimeChanges(files)
        }
        coordinator.onSessionUnpushedCommitsReplaced = { [weak inspectorVM] commits in
            inspectorVM?.changesViewModel.setUnpushedCommits(commits)
        }
        coordinator.onGitPushStateChanged = { [weak inspectorVM] isPushing in
            inspectorVM?.changesViewModel.setPushingCommits(isPushing)
        }
        inspectorVM.changesViewModel.onPushUnpushedCommits = { [weak coordinator] in
            Task { await coordinator?.pushActiveSessionUnpushedCommits() }
        }
        inspectorVM.changesViewModel.onFileSelected = { clickedFile in
            presentDiffViewerModal(for: clickedFile)
        }
        coordinator.onSessionArtifactsReplaced = { [weak inspectorVM] artifacts in
            inspectorVM?.artifactsViewModel.replaceWithRuntimeArtifacts(artifacts)
        }
        inspectorVM.artifactsViewModel.onRevealArtifactInFinder = { [systemService] path in
            systemService.revealInFinder(url: URL(fileURLWithPath: path))
        }
        inspectorVM.artifactsViewModel.onCopyArtifactPath = { [systemService] path in
            systemService.copyToPasteboard(path)
        }
        coordinator.onActiveAuthorityDidChange = { [weak workspaceVM] authority, projects in
            workspaceVM?.applyCheckoutAuthority(authority, projects: projects)
        }
        coordinator.onSessionSceneStateLoaded = { [weak workspaceVM, weak inspectorVM] workspaceSnapshot, inspectorSnapshot in
            workspaceVM?.applyWorkspaceSnapshot(workspaceSnapshot)
            inspectorVM?.applyInspectorSnapshot(inspectorSnapshot)
        }
        coordinator.onSidebarCatalogDidChange = { [weak sidebarVM] projects, manifests, activeSessionID in
            sidebarVM?.applyCatalog(projects: projects, manifests: manifests, activeSessionID: activeSessionID)
        }
        coordinator.onConversationHistoryLoaded = { [weak workspaceVM] history in
            workspaceVM?.replaceConversationMessages(history)
        }
        coordinator.onAgentCatalogDidChange = { [weak workspaceVM] configuration in
            workspaceVM?.applyAgentCatalogConfiguration(configuration)
        }
        coordinator.onHarnessCatalogDidChange = { [weak workspaceVM] catalog in
            workspaceVM?.applyHarnessCatalog(catalog)
        }
        coordinator.onMCPServerSnapshotsDidChange = { [weak workspaceVM] snapshots in
            workspaceVM?.applyMCPServerSnapshots(snapshots)
        }
        coordinator.onMCPEscalationRequestDidChange = { [weak workspaceVM] request in
            workspaceVM?.applyMCPEscalationRequest(request)
        }
        coordinator.onLocalPermissionModeDidChange = { [weak workspaceVM] mode in
            workspaceVM?.applyLocalPermissionMode(mode)
        }
        coordinator.onAvailableSlashCommandsDidChange = { [weak workspaceVM] commandsByAgent in
            workspaceVM?.applyAvailableSlashCommands(commandsByAgent)
        }
        coordinator.onActiveStickyModesDidChange = { [weak workspaceVM] modes in
            workspaceVM?.applyActiveStickyModes(modes)
        }
        coordinator.onPendingLearnProposalDidChange = { [weak workspaceVM] proposal in
            workspaceVM?.applyPendingLearnProposal(proposal)
        }
        coordinator.onPendingShadowDeltaDidChange = { [weak workspaceVM] delta in
            workspaceVM?.applyPendingShadowDelta(delta)
        }
        coordinator.onPendingBrowserHandoffDidChange = { [weak workspaceVM, weak browserVM] handoff in
            workspaceVM?.applyPendingBrowserHandoff(handoff)
            browserVM?.applyPendingHandoff(handoff)
        }
        coordinator.onBrowserHostFactsDidChange = { [weak browserVM] facts in
            browserVM?.applyHostFacts(facts)
        }
        coordinator.onAgentTurnMetadataResolved = { [weak workspaceVM] actorTag, eventID, cleanedText, grillQuestion, hasActionablePlan in
            workspaceVM?.applyCompletedTurnSlashMetadata(
                for: actorTag,
                eventID: eventID,
                cleanedText: cleanedText,
                grillQuestion: grillQuestion,
                hasActionablePlan: hasActionablePlan
            )
        }
        coordinator.onCompactionCheckpointRecorded = { [weak workspaceVM] actorTag, message in
            workspaceVM?.appendCompactionCheckpoint(message, for: actorTag)
        }
        coordinator.onContextGraphDidChange = { [weak workspaceVM] snapshot in
            workspaceVM?.applyContextGraph(snapshot)
        }
        coordinator.onAtMentionCatalogDidChange = { [weak workspaceVM] snapshot in
            workspaceVM?.applyAtMentionCatalogSnapshot(snapshot)
        }
        coordinator.onSessionTelemetryDidChange = { [weak workspaceVM] snapshots, sessionID in
            workspaceVM?.applySessionTelemetry(snapshots, defaultSessionID: sessionID)
        }
        coordinator.onModelCatalogDidChange = { [weak workspaceVM] configuration in
            workspaceVM?.applyModelCatalogConfiguration(configuration)
        }
        coordinator.onStreamingStateChanged = { [weak workspaceVM] actorTag, isStreaming, failureStatus in
            workspaceVM?.applyStreamingState(
                for: actorTag,
                isStreaming: isStreaming,
                failureStatus: failureStatus
            )
        }
        coordinator.onActiveCognitiveModuleChanged = { [weak workspaceVM] actorTag, activeModule in
            workspaceVM?.applyStreamingState(
                for: actorTag,
                isStreaming: true,
                activeModule: activeModule
            )
        }
        coordinator.onStreamingChunkEmitted = { [weak workspaceVM] actorTag, chunk in
            workspaceVM?.appendStreamingChunk(chunk, for: actorTag)
        }
        coordinator.onStreamingPartialReset = { [weak workspaceVM] actorTag in
            workspaceVM?.resetPartialStreamingMessage(for: actorTag)
        }
        coordinator.onStreamingFinished = { [weak workspaceVM] actorTag, errorMessage in
            workspaceVM?.finishStreaming(for: actorTag, errorMessage: errorMessage)
        }
        coordinator.onUserPromptRecorded = { [weak workspaceVM] actorTag, eventID in
            workspaceVM?.synchronizeLastUserMessageID(eventID, for: actorTag)
        }
        coordinator.onExternalHookExecuted = { [weak workspaceVM] actorTag, step in
            workspaceVM?.appendExternalHookStep(step, for: actorTag)
        }
        coordinator.onAgentStepStarted = { [weak workspaceVM] actorTag, step in
            workspaceVM?.upsertAgentExecutionStep(step, for: actorTag)
        }
        coordinator.onAgentStepCompleted = { [weak workspaceVM] actorTag, step in
            workspaceVM?.upsertAgentExecutionStep(step, for: actorTag)
        }
        coordinator.onSubagentStatesDidChange = { [weak workspaceVM] states in
            workspaceVM?.applySubagentLifecycleStates(states)
        }
        coordinator.onSubagentWorkingContextsDidChange = { [weak workspaceVM] contexts in
            workspaceVM?.applySubagentWorkingContexts(contexts)
        }
        workspaceVM.onStopAgentRequested = { [weak coordinator] actorTag in
            coordinator?.stopAgent(actorTag)
        }
        workspaceVM.onPutSubagentToSleepRequested = { [weak coordinator] actorTag in
            Task { await coordinator?.putSubagentToSleep(actorTag) }
        }
        workspaceVM.onUndoTurnRequested = { [weak coordinator] actorTag, undoState in
            Task {
                await coordinator?.rollbackConversationToUserPrompt(
                    messageID: undoState.messageID,
                    actorTag: actorTag,
                    revertFileChanges: undoState.revertFileChanges
                )
            }
        }
        workspaceVM.onCopyTextRequested = { [systemService] text in
            systemService.copyToPasteboard(text)
        }
        workspaceVM.onRevealInFinderRequested = { [systemService] path in
            systemService.revealInFinder(url: URL(fileURLWithPath: path))
        }
        workspaceVM.onOpenContextNodeRequested = { [weak coordinator, systemService] nodeID in
            if let path = coordinator?.canonicalContextNodeFilePath(for: nodeID) {
                systemService.openInObsidianOrFinder(canonicalFilePath: path)
            }
        }
        workspaceVM.onToggleModelInModule = { [weak coordinator] actorTag, module, modelID, isEnabled in
            coordinator?.setModelEnabled(
                isEnabled,
                modelID: modelID,
                for: actorTag,
                module: module
            )
        }
        workspaceVM.onHarnessBindingDidChange = { [weak coordinator] actorTag, disabledIDs in
            coordinator?.setHarnessDisabledIDs(disabledIDs, for: actorTag)
        }
        workspaceVM.onWorkspaceStateDidChange = { [weak coordinator] snapshot in
            coordinator?.saveActiveSessionWorkspaceSnapshot(snapshot)
        }
        workspaceVM.onTerminalActivityDidOccur = { [weak coordinator] in
            Task {
                await coordinator?.refreshActiveSessionChanges()
                await coordinator?.refreshActiveSessionArtifacts()
            }
        }
        inspectorVM.onInspectorStateDidChange = { [weak coordinator] snapshot in
            coordinator?.saveActiveSessionInspectorSnapshot(snapshot)
        }
        inspectorVM.onTabSelected = { [weak coordinator] selectedTab in
            Self.refreshInspectorTab(selectedTab, using: coordinator)
        }
        workspaceVM.onOpenModelsSettingsRequested = {
            requestedSettingsSection = .models
            showSettings = true
        }
        sidebarVM.onCreateNewConversation = { [weak coordinator, weak workspaceVM] in
            let hookIDs = workspaceVM?.activeSession.activeHookTileIDs ?? []
            Task { _ = try? await coordinator?.startNewSession(activeHookTileIDs: hookIDs) }
        }
        sidebarVM.onAddProjectFolder = { [weak coordinator] folderURL in
            Task { _ = try? await coordinator?.registerProjectFolder(at: folderURL) }
        }
        sidebarVM.onDeleteProject = { [weak coordinator] projectID in
            Task { try? await coordinator?.removeProject(id: projectID) }
        }
        sidebarVM.onOpenProjectSettings = { project in
            requestedSettingsSection = .project(project)
            showSettings = true
        }
        sidebarVM.onCreateNewProjectConversation = { [weak coordinator, weak workspaceVM] project in
            let hookIDs = workspaceVM?.activeSession.activeHookTileIDs ?? []
            Task { _ = try? await coordinator?.startNewProjectSession(for: project, activeHookTileIDs: hookIDs) }
        }
        sidebarVM.onSelectConversation = { [weak coordinator, weak workspaceVM] sessionID in
            let hookIDs = workspaceVM?.activeSession.activeHookTileIDs ?? []
            Task { _ = try? await coordinator?.switchToSession(sessionID: sessionID, activeHookTileIDs: hookIDs) }
        }
        sidebarVM.onRenameConversation = { [weak coordinator] sessionID, newTitle in
            Task { await coordinator?.renameSession(id: sessionID, newTitle: newTitle) }
        }
        sidebarVM.onTogglePinConversation = { [weak coordinator] sessionID in
            Task { await coordinator?.togglePinSession(id: sessionID) }
        }
        sidebarVM.onToggleArchiveConversation = { [weak coordinator, weak workspaceVM] sessionID in
            let hookIDs = workspaceVM?.activeSession.activeHookTileIDs ?? []
            Task { await coordinator?.toggleArchiveSession(id: sessionID, activeHookTileIDs: hookIDs) }
        }
        sidebarVM.onToggleUnreadConversation = { [weak coordinator] sessionID in
            Task { await coordinator?.toggleUnreadSession(id: sessionID) }
        }
        sidebarVM.onDeleteConversation = { [weak coordinator, weak workspaceVM] sessionID in
            workspaceVM?.removeTerminalSession(for: sessionID)
            let hookIDs = workspaceVM?.activeSession.activeHookTileIDs ?? []
            Task { await coordinator?.deleteSession(id: sessionID, activeHookTileIDs: hookIDs) }
        }
        sidebarVM.onPromoteConversationToProject = { [weak coordinator, weak workspaceVM] sessionID, project in
            let hookIDs = workspaceVM?.activeSession.activeHookTileIDs ?? []
            Task { await coordinator?.promoteScratchSession(id: sessionID, to: project, activeHookTileIDs: hookIDs) }
        }
        workspaceVM.onPromptSubmittedWithMentions = { [weak coordinator] actorTag, prompt, hookTileIDs, attachments, mentions in
            Task {
                _ = try? await coordinator?.submitPrompt(
                    prompt,
                    attachments: attachments,
                    mentions: mentions,
                    actorTag: actorTag,
                    activeHookTileIDs: hookTileIDs
                )
            }
        }
        workspaceVM.onRequestAttachContext = { [weak coordinator, weak workspaceVM, systemService] actorTag, mode in
            if mode == .connectors {
                workspaceVM?.isMCPResourcePickerPresented = true
                return
            }
            let pickedURLs = systemService.pickContextFiles(mode: mode)
            guard !pickedURLs.isEmpty else { return }
            Task {
                let attached = await coordinator?.attachContextFiles(
                    pickedURLs,
                    actorTag: actorTag
                ) ?? []
                workspaceVM?.appendPendingAttachments(attached, for: actorTag)
            }
        }
        workspaceVM.onQuickAuthSaveAndReconnect = { [weak coordinator] server, secrets in
            Task { await coordinator?.saveQuickAuthSecretsAndReconnect(for: server, secrets: secrets) }
        }
        workspaceVM.onTestMCPServerRequested = { [weak coordinator] server in
            Task { await coordinator?.connectOrTestMCPServer(server) }
        }
        workspaceVM.onResolveMCPEscalation = { [weak coordinator] approved in
            coordinator?.resolveActiveMCPEscalation(approved: approved)
        }
        workspaceVM.onResolveEscalationResolution = { [weak coordinator] resolution in
            coordinator?.resolveActiveMCPEscalation(resolution: resolution)
        }
        workspaceVM.onSelectLocalPermissionMode = { [weak coordinator] mode in
            coordinator?.setLocalPermissionMode(mode)
        }
        workspaceVM.applyLocalPermissionMode(coordinator.activeLocalPermissionMode)
        workspaceVM.onDismissStickySlashMode = { [weak coordinator] actorTag in
            coordinator?.dismissStickySlashMode(for: actorTag)
        }
        workspaceVM.onSelectGrillOption = { [weak coordinator] actorTag, messageID, option, hookTileIDs in
            Task {
                await coordinator?.selectGrillQuestionOption(
                    option,
                    forMessageID: messageID,
                    actorTag: actorTag,
                    activeHookTileIDs: hookTileIDs
                )
            }
        }
        workspaceVM.onProceedWithPlan = { [weak coordinator] actorTag, _, hookTileIDs in
            Task {
                await coordinator?.proceedWithApprovedPlan(
                    for: actorTag,
                    activeHookTileIDs: hookTileIDs
                )
            }
        }
        workspaceVM.onConfirmLearnProposal = { [weak coordinator] scope, actorTag in
            Task {
                await coordinator?.confirmPendingLearnProposal(
                    targetScope: scope,
                    actorTag: actorTag
                )
            }
        }
        workspaceVM.onDismissLearnProposal = { [weak coordinator] in
            coordinator?.dismissPendingLearnProposal()
        }
        workspaceVM.applyPendingShadowDelta(coordinator.pendingShadowExecutionDelta)
        workspaceVM.onInspectShadowDiffRequested = {
            presentShadowDiffViewerModal()
        }
        workspaceVM.onDiscardShadowRunRequested = { [weak coordinator] in
            Task { await coordinator?.discardPendingShadowDelta() }
        }
        workspaceVM.onConfirmApplyShadowRunRequested = { [weak coordinator] in
            Task { _ = await coordinator?.applyPendingShadowDelta() }
        }
        workspaceVM.applyPendingBrowserHandoff(coordinator.activePendingBrowserHandoff)
        workspaceVM.onOpenBrowserViewerRequested = { enableTakeover in
            presentBrowserViewerModal(enableInteractiveTakeover: enableTakeover)
        }
        workspaceVM.onResumeBrowserHandoffRequested = { [weak coordinator] hookTileIDs in
            Task {
                await coordinator?.resumeAfterBrowserHandoff(activeHookTileIDs: hookTileIDs)
            }
        }
        workspaceVM.onAttachMCPResourceRequested = { [weak coordinator, weak workspaceVM] serverID, uri in
            Task {
                if let artifact = await coordinator?.attachMCPResourceToActiveSession(serverID: serverID, uri: uri) {
                    workspaceVM?.appendPendingAttachments([artifact], for: .mainAgent)
                }
            }
        }
        workspaceVM.onOpenConnectorsSettingsRequested = {
            requestedSettingsSection = .connectors
            showSettings = true
        }
        workspaceVM.onRemovePendingAttachment = { [weak coordinator] actorTag, item in
            Task {
                await coordinator?.removeAttachedArtifact(item, actorTag: actorTag)
            }
        }
        workspaceVM.onSelectIsolationMode = { [weak coordinator] mode in
            Task { await coordinator?.setSessionIsolationMode(mode) }
        }
        workspaceVM.onPromoteActiveScratchToProject = { [weak coordinator, weak workspaceVM] project in
            guard let sessionID = coordinator?.activeSessionID else { return }
            let hookIDs = workspaceVM?.activeSession.activeHookTileIDs ?? []
            Task { await coordinator?.promoteScratchSession(id: sessionID, to: project, activeHookTileIDs: hookIDs) }
        }
        workspaceVM.onSetActiveWorkspaceTrust = { [weak coordinator] isTrusted in
            Task { await coordinator?.setActiveProjectTrust(isTrusted) }
        }
        guard !SandboxTokens.isRunningInUnitTestProcess else {
            return
        }
        coordinator.loadAgentCatalog()
        coordinator.loadModelCatalog()
        coordinator.refreshActiveSessionHarness()
        workspaceVM.applyHarnessCatalog(coordinator.activeHarnessCatalog)
        workspaceVM.applySubagentLifecycleStates(coordinator.subagentLifecycleStates)
        workspaceVM.applySubagentWorkingContexts(coordinator.subagentWorkingContexts)
        workspaceVM.applyAtMentionCatalogSnapshot(coordinator.atMentionCatalogSnapshot)
        let initialHookIDs = workspaceVM.activeSession.activeHookTileIDs
        Task {
            await coordinator.bootstrapInitialCatalogAndSession(activeHookTileIDs: initialHookIDs)
        }
    }

    /// Открывает центрированное модальное окно `AgentDiffViewerModalView` для всех изменённых файлов рабочей области (`AC-1..AC-5`).
    private func presentDiffViewerModal(for clickedFile: AgentChangedFileItem) {
        guard !showDiffViewer else { return }
        let inspectorVM = inspectorViewModel
        let coordinator = runtimeCoordinator
        let diffVM = diffViewerViewModel
        let allFiles = inspectorVM.changesViewModel.files
        guard !allFiles.isEmpty else { return }

        let placeholderDocs = AgentChangedFileItem.sortDeterministically(allFiles).map {
            AgentFileDiffDocument(fileItem: $0, segments: [])
        }
        diffVM.configure(
            documents: placeholderDocs,
            initialFocusedFileID: clickedFile.id,
            externalIDE: AppProfileStore.shared.externalIDE
        )

        diffVM.onLoadFileDiff = { [weak coordinator] fileItem in
            guard let coordinator else {
                return AgentFileDiffDocument(fileItem: fileItem, segments: [])
            }
            return await coordinator.loadActiveSessionFileDiffDocumentAsync(for: fileItem)
        }
        diffVM.onDismiss = {
            showDiffViewer = false
        }
        diffVM.onRevertFile = { [weak coordinator, weak inspectorVM] fileItem in
            if coordinator?.activeAuthority != nil {
                return await coordinator?.revertActiveSessionFile(fileItem) ?? false
            }
            let remaining = (inspectorVM?.changesViewModel.files ?? []).filter {
                $0.id != fileItem.id && $0.relativePath != fileItem.relativePath
            }
            inspectorVM?.changesViewModel.setFiles(remaining)
            return true
        }
        diffVM.onRevertAllFiles = { [weak coordinator, weak inspectorVM] in
            if coordinator?.activeAuthority != nil {
                _ = await coordinator?.revertAllActiveSessionFiles()
                return true
            }
            inspectorVM?.changesViewModel.setFiles([])
            return true
        }
        diffVM.onOpenFileInIDE = { [weak coordinator, systemService] fileItem, ide in
            guard let fileURL = coordinator?.resolveFileURLForExternalIDE(fileItem) else { return }
            _ = systemService.openInExternalIDE(targetURL: fileURL, ide: ide)
        }
        diffVM.onOpenProjectInIDE = { [weak coordinator, systemService] ide in
            guard let rootURL = coordinator?.resolveProjectRootURLForExternalIDE(fallbackFiles: allFiles) else { return }
            _ = systemService.openInExternalIDE(targetURL: rootURL, ide: ide)
        }
        diffVM.onRequestAddIDE = {
            requestedSettingsSection = .appearance
            Task { @MainActor in
                showSettings = true
            }
        }

        showDiffViewer = true
        diffVM.loadInitialFocusedFileDiff()
    }

    /// Открывает штатный модальный мультифайловый просмотрщик `AgentDiffViewerModalView` для предпросмотра теневой дельты `ShadowExecutionDelta` (`AC-8`).
    private func presentShadowDiffViewerModal() {
        guard !showDiffViewer else { return }
        let coordinator = runtimeCoordinator
        let diffVM = diffViewerViewModel
        Task { @MainActor in
            let preview = await coordinator.buildPendingShadowDiffPreview()
            let sortedDocuments = preview.changedFiles.compactMap { preview.documentsByPath[$0.relativePath] }
            guard let firstDoc = sortedDocuments.first else { return }

            diffVM.configure(
                documents: sortedDocuments,
                initialFocusedFileID: firstDoc.id,
                externalIDE: AppProfileStore.shared.externalIDE
            )
            diffVM.onLoadFileDiff = { fileItem in
                preview.documentsByPath[fileItem.relativePath] ?? AgentFileDiffDocument(fileItem: fileItem, segments: [])
            }
            diffVM.onDismiss = {
                showDiffViewer = false
            }
            diffVM.onRevertFile = nil
            diffVM.onRevertAllFiles = { [weak coordinator] in
                await coordinator?.discardPendingShadowDelta()
                return true
            }
            diffVM.onOpenFileInIDE = { [weak coordinator, systemService] fileItem, ide in
                guard let fileURL = coordinator?.resolveFileURLForExternalIDE(fileItem) else { return }
                _ = systemService.openInExternalIDE(targetURL: fileURL, ide: ide)
            }
            diffVM.onOpenProjectInIDE = { [weak coordinator, systemService] ide in
                guard let rootURL = coordinator?.resolveProjectRootURLForExternalIDE(fallbackFiles: preview.changedFiles) else { return }
                _ = systemService.openInExternalIDE(targetURL: rootURL, ide: ide)
            }
            diffVM.onRequestAddIDE = {
                requestedSettingsSection = .appearance
                Task { @MainActor in
                    showSettings = true
                }
            }
            showDiffViewer = true
        }
    }

    /// Открывает центрированное модальное окно защищённого браузера `AgentBrowserModalView` с синхронизацией `<browser_host_facts>` и `Interactive Takeover` (`con-runtime-hardened-browser AC-7, AC-8`).
    private func presentBrowserViewerModal(enableInteractiveTakeover: Bool) {
        let coordinator = runtimeCoordinator
        let workspaceVM = workspaceViewModel
        let browserVM = browserViewerViewModel
        Task { @MainActor [workspaceVM] in
            let webViewSession = await coordinator.ensureActiveBrowserWebViewSession()
            browserVM.onSetInteractiveTakeover = { [weak coordinator] isEnabled in
                coordinator?.setBrowserInteractiveTakeover(isEnabled)
            }
            browserVM.onCaptureScreenshot = { [weak coordinator] in
                await coordinator?.captureActiveBrowserScreenshotToArtifacts()
            }
            browserVM.onResumeAgentAfterHandoff = { [weak coordinator, weak workspaceVM] in
                let hookIDs = workspaceVM?.activeSession.activeHookTileIDs ?? []
                await coordinator?.resumeAfterBrowserHandoff(activeHookTileIDs: hookIDs)
            }
            browserVM.onDismiss = {
                showBrowserViewer = false
            }
            browserVM.configure(
                webViewSession: webViewSession,
                hostFacts: coordinator.activeBrowserHostFacts,
                pendingHandoff: coordinator.activePendingBrowserHandoff,
                enableInteractiveTakeoverImmediately: enableInteractiveTakeover
            )
            showBrowserViewer = true
        }
    }

    private var verticalDivider: some View {
        AppDivider(.vertical).ignoresSafeArea()
    }
}
