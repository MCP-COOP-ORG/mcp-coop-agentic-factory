//
//  WorkspaceView.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/Views
//  Центральная рабочая область (70% ширины) с единым верхним блоком шапки (заголовок слева + вкладки по центру), сплитом 30%/70% по вертикали, панелью Agents (250pt) + 0...5 колонками сверху, центральным бейджем агента на разделителе и графом сессий агентов снизу
//

import SwiftUI

/// Корневой сплит-контейнер рабочей сцены (70% `Workspace` / 30% `AuxiliaryColumn` с `minWidth = 200pt`).
/// При переносе сайдбара на правую сторону (`isMirrored == true`) зеркально меняет колонки местами.
public struct WorkspaceSplitView<AuxiliaryColumn: View>: View {
    public var isMirrored: Bool = false
    @ViewBuilder let auxiliaryColumn: (CGFloat) -> AuxiliaryColumn

    @Environment(\.theme) private var theme
    @FocusedValue(\.sidebarCommandHandler) private var sidebarCommandHandler
    @State private var viewModel: WorkspaceViewModel

    public init(
        isMirrored: Bool = false,
        viewModel: WorkspaceViewModel? = nil,
        @ViewBuilder auxiliaryColumn: @escaping (CGFloat) -> AuxiliaryColumn
    ) {
        self.isMirrored = isMirrored
        self._viewModel = State(initialValue: viewModel ?? WorkspaceViewModel())
        self.auxiliaryColumn = auxiliaryColumn
    }

    public var body: some View {
        let workspaceMetrics = theme.dimensions.workspace
        return GeometryReader { sceneGeo in
            let widths = viewModel.columnWidths(
                forTotalWidth: sceneGeo.size.width,
                dimensions: theme.dimensions
            )

            HStack(alignment: .top, spacing: workspaceMetrics.columnSpacing) {
                if isMirrored {
                    auxiliaryColumn(widths.auxiliaryWidth)
                    WorkspaceView(viewModel: viewModel, width: widths.workspaceWidth)
                } else {
                    WorkspaceView(viewModel: viewModel, width: widths.workspaceWidth)
                    auxiliaryColumn(widths.auxiliaryWidth)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(workspaceMetrics.padding)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            theme.surfaceContent
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture {
                    sidebarCommandHandler?.unfocusSearch()
                    viewModel.unfocusBottomInput()
                    AppWindowFocus.resignKeyWindowFirstResponder()
                }
        )
    }
}

// MARK: - Центральная колонка Workspace (70% ширины, внутри: 30% верх / 70% низ по вертикали)

/// Независимое представление центральной рабочей области (`Workspace`):
/// - сверху в одном блоке: слева постоянный заголовок `Workspace` с иконкой, по центру переключатель вкладок (`Pipeline / Harness / Context`);
/// - под ним вертикальное разделение без внешней карточки-рамки:
///   - верхняя область `30%` (`minHeight = 220pt`): слева контейнер `Agents` (`250pt`) + вертикальная линия `1pt` + справа `0...5` карточек-колонок по переменной выбранной вкладки;
///   - горизонтальный разделитель `1pt` с бейджем активного агента (`[MA]` / `[SA-1]`) посередине;
///   - нижняя область `70%` (`minHeight = 300pt`), внутри которой располагается безрамочное окно вывода текста `AgentOutputView` и прибитый к низу `PromptComposerView` текущей сессии выбранного агента (с сохранением состояния при переключении агентов).
public struct WorkspaceView: View {
    @Bindable var viewModel: WorkspaceViewModel
    public let width: CGFloat

    @Environment(\.theme) private var theme
    @State private var composerCardHeight: CGFloat = ThemeDimensions.Prompt.standard.minHeight

    public init(
        viewModel: WorkspaceViewModel,
        width: CGFloat
    ) {
        self.viewModel = viewModel
        self.width = width
    }

    public var body: some View {
        let workspaceMetrics = theme.dimensions.workspace
        return VStack(alignment: .leading, spacing: workspaceMetrics.headerBottomSpacing) {
            workspaceHeaderBar

            GeometryReader { columnGeo in
                let heights = viewModel.sectionHeights(
                    forAvailableHeight: columnGeo.size.height,
                    dimensions: theme.dimensions
                )

                VStack(spacing: .zero) {
                    // Верхняя область Workspace: максимум 30% высоты, минимум 220pt (слева 250pt Agents + 1pt линия + справа 0...5 карточек-колонок)
                    WorkspaceTopAreaView(viewModel: viewModel)
                        .frame(maxWidth: .infinity)
                        .frame(
                            minHeight: workspaceMetrics.topMinHeight,
                            idealHeight: heights.topHeight,
                            maxHeight: heights.topHeight
                        )

                    // Линия 1pt между верхней (30%) и нижней (70%) областями с центральным бейджем активного агента ([MA] / [SA-1])
                    WorkspaceSectionDividerView(agentBadge: viewModel.activeAgentBadge)

                    // Нижняя область Workspace: 70% высоты (минимум 300pt) с плавающим слоем палитры `/` строго над композером
                    ZStack(alignment: .bottomLeading) {
                        VStack(alignment: .leading, spacing: .zero) {
                            AgentOutputView(viewModel: viewModel.activeOutputViewModel)
                                .id(viewModel.selectedAgent)

                            if viewModel.shouldShowWorkspaceTrustBanner {
                                WorkspaceTrustBannerView(
                                    onStayRestricted: { viewModel.stayRestrictedInActiveWorkspace() },
                                    onTrustWorkspace: { viewModel.trustActiveWorkspace() }
                                )
                            }

                            if let escalation = viewModel.activeMCPEscalationRequest {
                                WorkspaceMCPEscalationBannerView(
                                    request: escalation,
                                    canAllowForProject: viewModel.canAllowEscalationForProject,
                                    onResolve: { viewModel.resolveEscalation(resolution: $0) },
                                    onConfigure: { viewModel.requestOpenConnectorsSettings() }
                                )
                            }

                            if let learnProposal = viewModel.pendingLearnProposal {
                                WorkspaceLearnProposalBannerView(
                                    proposal: learnProposal,
                                    canSaveLocally: viewModel.canSaveLearnProposalLocally,
                                    onSave: { scope in viewModel.confirmLearnProposal(scope: scope) },
                                    onDismiss: { viewModel.dismissLearnProposal() }
                                )
                            }

                            if let shadowDelta = viewModel.pendingShadowExecutionDelta {
                                WorkspaceShadowRunReviewBannerView(
                                    delta: shadowDelta,
                                    onInspectDiff: { viewModel.inspectPendingShadowDiff() },
                                    onDiscard: { viewModel.discardShadowRun() },
                                    onApply: { viewModel.confirmApplyShadowRun() }
                                )
                            }

                            if let browserHandoff = viewModel.pendingBrowserHandoff {
                                WorkspaceBrowserHandoffBannerView(
                                    state: browserHandoff,
                                    onOpenBrowserAndComplete: {
                                        viewModel.requestOpenBrowserViewer(enableInteractiveTakeover: true)
                                    },
                                    onResumeAgent: {
                                        viewModel.requestResumeBrowserHandoff()
                                    }
                                )
                            }

                            WorkspaceBottomControlBarView(
                                authority: viewModel.activeWorkspaceAuthority,
                                availableProjects: viewModel.availableProjects,
                                isPopoverPresented: $viewModel.isCheckoutPopoverPresented,
                                availableInputModes: viewModel.availableBottomInputModes,
                                selectedInputMode: viewModel.selectedBottomInputMode,
                                onSelectIsolationMode: { viewModel.selectIsolationMode($0) },
                                onPromoteScratchToProject: { viewModel.promoteActiveScratch(to: $0) },
                                onSelectInputMode: { viewModel.selectBottomInputMode($0) }
                            )
                            .padding(.bottom, workspaceMetrics.checkoutBarBottomSpacing)

                            if viewModel.selectedBottomInputMode == .terminal {
                                WorkspaceTerminalView(controller: viewModel.activeTerminalController)
                            } else if viewModel.selectedAgent.isSubAgent {
                                WorkspaceSubagentControlCardView(
                                    actorTag: viewModel.selectedAgent,
                                    roleDisplayName: viewModel.selectedAgentRoleDisplayName,
                                    lifecycleState: viewModel.selectedSubagentLifecycleState,
                                    onStop: {
                                        viewModel.requestStopAgent(viewModel.selectedAgent)
                                    },
                                    onSleepReset: {
                                        viewModel.requestPutSubagentToSleep(viewModel.selectedAgent)
                                    },
                                    onSwitchToMainAgent: {
                                        viewModel.switchSelectionToMainAgent()
                                    },
                                    onOpenLiveBrowser: viewModel.isSelectedAgentBrowserSubagent
                                        ? { viewModel.requestOpenBrowserViewer(enableInteractiveTakeover: false) }
                                        : nil
                                )
                            } else {
                                PromptComposerView(
                                    viewModel: viewModel.activePromptComposerViewModel,
                                    onCardHeightChange: { measuredHeight in
                                        composerCardHeight = measuredHeight
                                    }
                                )
                            }
                        }

                        if viewModel.selectedBottomInputMode == .prompt,
                           !viewModel.selectedAgent.isSubAgent,
                           viewModel.activePromptComposerViewModel.isSlashPalettePresented {
                            SlashCommandPaletteView(
                                commands: viewModel.activePromptComposerViewModel.filteredSlashCommands,
                                selectedIndex: viewModel.activePromptComposerViewModel.selectedSlashCommandIndex,
                                onSelect: { command in
                                    viewModel.activePromptComposerViewModel.selectSlashCommand(command)
                                }
                            )
                            .padding(
                                .bottom,
                                composerCardHeight + theme.dimensions.prompt.slashPaletteBottomOffset
                            )
                            .zIndex(AppAnimations.floatingPopoverZIndex)
                        }

                        if viewModel.selectedBottomInputMode == .prompt,
                           !viewModel.selectedAgent.isSubAgent,
                           viewModel.activePromptComposerViewModel.isAtMentionPalettePresented {
                            AtMentionPaletteView(
                                items: viewModel.activePromptComposerViewModel.atMentionPaletteItems,
                                selectedIndex: viewModel.activePromptComposerViewModel.selectedAtMentionIndex,
                                selectedCategory: viewModel.activePromptComposerViewModel.selectedAtMentionCategory,
                                onSelectCategory: { category in
                                    viewModel.activePromptComposerViewModel.selectAtMentionCategory(category)
                                },
                                onSelectCandidate: { candidate in
                                    viewModel.activePromptComposerViewModel.selectAtMentionCandidate(candidate)
                                },
                                onStepBackToCategories: {
                                    viewModel.activePromptComposerViewModel.stepBackAtMentionCategory()
                                }
                            )
                            .padding(
                                .bottom,
                                composerCardHeight + theme.dimensions.prompt.atMentionPaletteBottomOffset
                            )
                            .zIndex(AppAnimations.floatingPopoverZIndex)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(
                        minHeight: workspaceMetrics.bottomMinHeight,
                        idealHeight: heights.bottomHeight,
                        maxHeight: heights.bottomHeight,
                        alignment: .bottom
                    )
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier(AppAccessibilityIDs.workspaceBottomArea)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .frame(width: width)
        .frame(maxHeight: .infinity, alignment: .top)
        .sheet(isPresented: $viewModel.isMCPResourcePickerPresented) {
            PromptConnectorsResourcePickerSheet(
                resources: viewModel.availableMCPResources,
                onAttach: { serverID, uri in
                    viewModel.attachMCPResource(serverID: serverID, uri: uri)
                },
                onOpenSettings: {
                    viewModel.requestOpenConnectorsSettings()
                }
            )
        }
    }

    private var workspaceHeaderBar: some View {
        ZStack(alignment: .center) {
            AppColumnHeaderView(
                title: viewModel.title,
                systemImage: AppSymbols.workspace,
                alignment: .leading,
                titleAccessibilityID: AppAccessibilityIDs.workspaceTitle
            )
            AppSegmentedTabPicker(
                items: viewModel.availableTabs,
                selectedItem: viewModel.selectedTab,
                accessibilityID: AppAccessibilityIDs.workspaceTopTabPicker,
                onSelect: { viewModel.selectTab($0) }
            )
        }
        .frame(maxWidth: .infinity)
    }
}

#Preview {
    let theme = WarmGraphiteTheme()
    return WorkspaceSplitView { auxiliaryWidth in
        AppSurfaceCardView(surfaceColor: theme.surfaceSidebar, expandsVertically: true) { Color.clear }
            .frame(width: auxiliaryWidth)
    }
    .appTheme(theme)
}
