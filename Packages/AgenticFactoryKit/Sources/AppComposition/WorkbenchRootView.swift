// ABOUTME: AppComposition/WorkbenchRootView.swift
// ROLE: Корневое представление рабочего пространства MCP COOP, собирающее все 7 функциональных виджетов внутри WorkbenchShell.
// BOUNDARIES: Узкая public-граница без утечки package-типов; все сторы и локаль инжектируются через @Environment после хоста модалок.
// CONTEXT: Корневой экран верхнего уровня, внедряющий зависимости и объединяющий 7 фиче-слайсов рабочего пространства.

public import SwiftUI
import DesignSystem
import Domain
import FeatureChat
import FeatureDiagnostics
import FeatureOrchestration
import FeatureProjects
import FeatureSourceControl
import FeatureTerminal
import PresentationState

/// Корневое представление главного окна `MCP COOP` поверх `WorkbenchShell` и `AppEnvironmentContainer`.
public struct WorkbenchRootView: View {
    @FocusedValue(\.navigationSearchHandler) private var searchHandler
    @State private var appearanceObserver = SystemAppearanceObserver()
    @State private var layoutState = WorkbenchLayoutState()
    @State private var centerMainTab: WorkbenchCenterMainTab = .chat

    private let container: AppEnvironmentContainer

    public init(container: AppEnvironmentContainer) {
        self.container = container
    }

    public var body: some View {
        let manager = container.languageManager
        let workbench = container.workbench
        let activePalette = appearanceObserver.resolvedPalette(
            for: workbench.settings.themeMode,
            lightVariant: workbench.settings.lightThemeVariant,
            darkVariant: workbench.settings.darkThemeVariant
        )

        let bottomSlotSelection = Binding<WorkbenchCenterBottomTab>(
            get: { workbench.promptComposer.bottomInputMode == .terminal ? .terminal : .prompt },
            set: { newTab in
                workbench.promptComposer.bottomInputMode = (newTab == .terminal) ? .terminal : .prompt
            }
        )

        WorkbenchShell(
            layout: layoutState,
            onSearch: {
                layoutState.isLeftSidebarOpen = true
                searchHandler?.focusSearch()
            },
            onSettings: {
                workbench.modalRouter.present(.settings())
            },
            headerCenter: {
                WorkbenchHeaderBreadcrumbsView()
            },
            leadingSidebar: {
                TabbedCardContainer(
                    items: WorkbenchLeadingSidebarTab.cardItems(manager: manager),
                    tabPlacement: .topLeading,
                    innerHorizontalPadding: TabbedCardMetrics.sidebarInnerPadding,
                    innerVerticalPadding: TabbedCardMetrics.sidebarInnerPadding
                ) { activeTab in
                    ProjectsCatalogWidget(activeTab: activeTab)
                }
            },
            centerMain: {
                TabbedCardContainer(
                    items: WorkbenchCenterMainTab.cardItems(manager: manager),
                    selection: $centerMainTab,
                    tabPlacement: .bottomLeading,
                    surfaceConfig: .sepiaRadial,
                    barVisibility: TabbedCardBarVisibility(
                        showsTop: { _, _ in false },
                        showsBottom: { tab, _ in tab == .context }
                    ),
                    bottomBar: { _ in
                        ContextGraphFooterControlBarView()
                    }
                ) { activeTab in
                    if activeTab == .chat {
                        ChatTimelineWidget()
                    } else {
                        OrchestrationDeckWidget(activeTab: activeTab)
                            .environment(\.openAgentHarness, OpenAgentHarnessAction { actorTag in
                                let resolved = workbench.orchestration.resolveHarnessAgentTag(for: actorTag)
                                workbench.orchestration.selectHarnessAgent(resolved)
                                centerMainTab = .harness
                            })
                    }
                }
                .leadingGutter { activeTab in
                    if activeTab == .chat {
                        ChatPromptAnchorRailView()
                    }
                }
            },
            centerBottom: {
                TabbedCardContainer(
                    items: WorkbenchCenterBottomTab.cardItems(),
                    selection: bottomSlotSelection,
                    tabPlacement: .topTrailing,
                    bottomBar: { activeTab in
                        switch activeTab {
                        case .prompt:
                            PromptComposerControlBarView()
                        case .terminal:
                            WorkspaceTerminalControlBarView()
                        }
                    }
                ) { activeTab in
                    switch activeTab {
                    case .prompt:
                        PromptComposerWidget(showsControlBar: false)
                    case .terminal:
                        WorkspaceTerminalWidget(showsStatusBar: false)
                    }
                }
            },
            trailingSidebar: {
                TabbedCardContainer(
                    items: WorkbenchTrailingSidebarTab.cardItems(manager: manager),
                    tabPlacement: .topLeading,
                    innerHorizontalPadding: TabbedCardMetrics.sidebarInnerPadding,
                    innerVerticalPadding: TabbedCardMetrics.sidebarInnerPadding
                ) { activeTab in
                    switch activeTab {
                    case .logs:
                        DiagnosticsLogsWidget()
                    case .changes:
                        SourceControlChangesWidget()
                    case .artifacts:
                        DiagnosticsArtifactsWidget()
                    }
                }
            }
        )
        .workbenchModalHost(
            router: workbench.modalRouter,
            manager: manager,
            browserSessionRegistry: container.services.browserSessionRegistry,
            onOpenInExternalIDE: { targetURL in
                if let ide = workbench.settings.externalIDE {
                    _ = container.services.workspaceSystem.openInExternalIDE(targetURL: targetURL, ide: ide)
                }
            }
        )
        .environment(workbench.modalRouter)
        .environment(workbench.context)
        .environment(workbench.dispatcher)
        .environment(workbench.settings)
        .environment(workbench.projects)
        .environment(workbench.chatSession)
        .environment(workbench.promptComposer)
        .environment(workbench.orchestration)
        .environment(workbench.sourceControl)
        .environment(workbench.diagnostics)
        .environment(workbench.browserSession)
        .environment(manager)
        .appAppearanceEnvironment(palette: activePalette, locale: manager.activeLocale)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.Shell.workbenchRoot)
        .task {
            await workbench.settings.refreshOCIImageStatus()
            workbench.dispatcher.dispatch(.updateMicroVMImageReady(workbench.settings.ociImageStatus.isReady))
        }
        .onChange(of: workbench.settings.ociImageStatus.isReady) { _, isReady in
            workbench.dispatcher.dispatch(.updateMicroVMImageReady(isReady))
        }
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
        CommandGroup(after: .newItem) {
            Button(AppStrings.Projects.newConversationTitle(manager: manager)) {
                container.workbench.dispatcher.dispatch(.beginNewChatDraft(projectID: nil))
            }
            .keyboardShortcut(AppShortcuts.newSessionKey, modifiers: .command)

            Button(AppStrings.Projects.newProjectAction(manager: manager)) {
                Task { await container.workbench.projects.pickAndAddProject() }
            }
            .keyboardShortcut(AppShortcuts.newSessionKey, modifiers: [.command, .shift])
        }

        CommandGroup(after: .textEditing) {
            Button(AppStrings.Projects.searchPlaceholder(manager: manager)) {
                searchHandler?.focusSearch()
            }
            .keyboardShortcut(AppShortcuts.searchKey, modifiers: .command)

            Divider()

            Button(AppStrings.Projects.conversationPin(manager: manager)) {
                guard let session = container.workbench.projects.selectedSession else { return }
                Task {
                    await container.workbench.projects.setSessionPinned(
                        id: session.sessionID,
                        isPinned: !session.isPinned
                    )
                }
            }
            .keyboardShortcut(AppShortcuts.pinSessionKey, modifiers: [.command, .option])
            .disabled(container.workbench.projects.selectedSession == nil)

            Button(AppStrings.Projects.conversationArchive(manager: manager)) {
                guard let session = container.workbench.projects.selectedSession else { return }
                Task {
                    await container.workbench.projects.setSessionArchived(
                        id: session.sessionID,
                        isArchived: !session.isArchived
                    )
                }
            }
            .keyboardShortcut(AppShortcuts.archiveSessionKey, modifiers: [.command, .option])
            .disabled(container.workbench.projects.selectedSession == nil)
        }
    }
}
