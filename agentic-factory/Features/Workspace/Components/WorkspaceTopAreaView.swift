//
//  WorkspaceTopAreaView.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/Components
//  Верхняя секция рабочей области (30% высоты): слева безрамочная скроллящаяся колонка Agents (250pt) с универсальными информационными плитками + справа 0...5 безрамочных колонок со скроллящимися списками информационных плиток в едином каркасе WorkspaceTopColumnScaffoldView (Clean Architecture / SOLID / DRY)
//

import SwiftUI

/// Верхняя область `WorkspaceView` (30% высоты, минимум `220pt`), разделённая по горизонтали на:
/// 1. Левую безрамочную колонку `250pt` (`agentsPanelWidth`) с центрированным компактным заголовком `Agents` (с иконкой) и вертикально скроллящимся списком универсальных плиток агентов (`[MA]`, `[SA-1]`, `[SA-2]`, `[SA-3]`) на базе `AppInfoTileListView`.
/// 2. Правый многоколоночный контейнер во всю оставшуюся ширину (`0...5` безрамочных колонок `WorkspaceTopColumnScaffoldView`), внутри каждой колонки которого отображается независимый скроллящийся список универсальных плиток `AppInfoTileListView`:
///    - `Pipeline`: `Hooks`, `MCP`, `Models` (для отображения рантайм-состояния агента);
///    - `Harness`: `Rules / Skills`, `MCP`, `Hooks` (для отображения доступных и инжектированных команд/ресурсов харнеса);
///    - `Context`: одиночная колонка контекста с центрированным подзаголовком `Context`.
public struct WorkspaceTopAreaView: View {
    @Bindable public var viewModel: WorkspaceViewModel

    @Environment(\.theme) private var theme

    public init(viewModel: WorkspaceViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        let workspaceMetrics = theme.dimensions.workspace
        return HStack(spacing: .zero) {
            agentsLeftContainer
                .frame(width: workspaceMetrics.agentsPanelWidth)
                .frame(maxHeight: .infinity, alignment: .topLeading)

            rightColumnsContainer
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(viewModel.selectedTab.title)
        .accessibilityIdentifier(AppAccessibilityIDs.workspaceTopArea)
    }

    /// Левая безрамочная колонка `250pt`: центрированный компактный подзаголовок `Agents` и вертикально скроллящийся список универсальных плиток агентов (`AppInfoTileListView`).
    private var agentsLeftContainer: some View {
        WorkspaceTopColumnScaffoldView(
            headerTitle: viewModel.agentsHeaderTitle,
            headerSystemImage: AppSymbols.agents,
            headerCount: viewModel.agentTileListState.items.count,
            headerAccessibilityID: AppAccessibilityIDs.workspaceAgentsHeader,
            scrollViewAccessibilityID: AppAccessibilityIDs.workspaceAgentsScrollView
        ) {
            AppInfoTileListView(
                state: $viewModel.agentTileListState,
                tileAccessibilityIDProvider: { tile in
                    AppAccessibilityIDs.workspaceAgentRow(for: tile.id)
                },
                onSelect: { tile in
                    viewModel.selectAgentTile(id: tile.id)
                }
            )
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.workspaceAgentsPanel)
    }

    /// Правый контейнер во всю оставшуюся ширину с `0...5` безрамочными колонками (`WorkspaceTopColumnScaffoldView`),
    /// использующий тот же унифицированный каркас подзаголовка и вертикального скролла со списком универсальных плиток `AppInfoTileListView`, что и колонка `Agents`.
    private var rightColumnsContainer: some View {
        let workspaceMetrics = theme.dimensions.workspace
        let columns = viewModel.activeTopColumns

        return ZStack(alignment: .topLeading) {
            if !columns.isEmpty {
                HStack(spacing: workspaceMetrics.topColumnsSpacing) {
                    ForEach(columns) { column in
                        WorkspaceTopColumnScaffoldView(
                            headerTitle: column.headerTitle,
                            headerSystemImage: column.headerSystemImage,
                            headerCount: viewModel.columnTileListState(for: column).items.count,
                            headerAccessibilityID: column.headerAccessibilityID,
                            scrollViewAccessibilityID: column.scrollViewAccessibilityID
                        ) {
                            AppInfoTileListView(
                                state: Binding(
                                    get: { viewModel.columnTileListState(for: column) },
                                    set: { viewModel.updateColumnTileListState($0, for: column) }
                                ),
                                onTopAccessoryTap: { tile in
                                    viewModel.handleColumnTileTopAccessoryTap(tile, in: column)
                                },
                                onBottomAccessoryTap: { tile in
                                    viewModel.handleColumnTileBottomAccessoryTap(tile, in: column)
                                }
                            )
                        }
                        .popover(
                            item: Binding<AgentModelModuleKind?>(
                                get: { column.kind == .models ? viewModel.activeModelPopoverModule : nil },
                                set: { viewModel.activeModelPopoverModule = $0 }
                            ),
                            arrowEdge: .bottom
                        ) { moduleKind in
                            let isSubagentLoop = viewModel.selectedAgent.isSubAgent && moduleKind == .execution
                            WorkspaceModelModulePopoverView(
                                module: moduleKind,
                                models: viewModel.modelCatalogConfiguration.sortedModelsForModulePopover(
                                    for: viewModel.selectedAgent,
                                    module: moduleKind
                                ),
                                headerBadgeOverride: isSubagentLoop
                                    ? InfoTileSyntaxTokens.formatBracketedCode(WorkspaceSampleTileCatalog.defaultSubagentLoopCodeBadge)
                                    : nil,
                                headerTitleOverride: isSubagentLoop
                                    ? AppStrings.workspaceSubagentLoopModelTitle
                                    : nil,
                                shouldShowDefaultBadge: { model in
                                    viewModel.modelCatalogConfiguration.shouldDisplayDefaultBadge(
                                        for: model,
                                        inModule: moduleKind
                                    )
                                },
                                isModelEnabled: { modelID in
                                    viewModel.isModelEnabledInModule(modelID, module: moduleKind)
                                },
                                onToggleModel: { modelID, isEnabled in
                                    viewModel.toggleModelInModule(modelID: modelID, isEnabled: isEnabled, module: moduleKind)
                                },
                                onAddModelInSettings: {
                                    viewModel.requestOpenModelsSettingsFromPopover()
                                }
                            )
                        }
                        .popover(
                            isPresented: Binding<Bool>(
                                get: { column.kind == .mcp && viewModel.activeMCPPopoverServerID != nil },
                                set: { if !$0 { viewModel.activeMCPPopoverServerID = nil } }
                            ),
                            arrowEdge: .bottom
                        ) {
                            if let descriptor = viewModel.activeMCPPopoverServerDescriptor {
                                WorkspaceMCPServerPopoverView(
                                    descriptor: descriptor,
                                    snapshot: viewModel.activeMCPPopoverSnapshot,
                                    onSaveSecrets: { secrets in
                                        viewModel.handleQuickAuthSave(for: descriptor, secrets: secrets)
                                    },
                                    onTestServer: {
                                        viewModel.handleTestMCPServer(descriptor)
                                    },
                                    onOpenSettings: {
                                        viewModel.requestOpenConnectorsSettings()
                                    }
                                )
                            }
                        }
                        .accessibilityElement(children: .contain)
                        .accessibilityLabel(columnAccessibilityLabel(for: column))
                        .accessibilityIdentifier(column.columnAccessibilityID)
                    }
                }
            }

            if columns.count == 1 {
                Color.clear
                    .frame(
                        width: theme.dimensions.dividerThickness,
                        height: theme.dimensions.dividerThickness
                    )
                    .allowsHitTesting(false)
                    .accessibilityElement(children: .ignore)
            }
        }
        .padding(.horizontal, workspaceMetrics.topColumnsHorizontalPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.workspaceTopColumnsContainer)
    }

    private func columnAccessibilityLabel(for column: WorkspaceTopColumnDescriptor) -> String {
        if let headerTitle = column.headerTitle {
            return "\(viewModel.selectedAgent.bracketedBadge) \(viewModel.selectedTab.title) \(headerTitle)"
        }
        return "\(viewModel.selectedAgent.bracketedBadge) \(viewModel.selectedTab.title) \(column.displayColumnNumber)"
    }
}
