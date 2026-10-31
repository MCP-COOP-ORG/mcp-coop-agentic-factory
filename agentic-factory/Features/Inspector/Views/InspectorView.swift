//
//  InspectorView.swift
//  MCP Coop: Agentic Factory
//  Features/Inspector/Views
//  Правая панель инспектора с переключателем вкладок (Logs / Changes / Artifacts) в шапке и единым карточным контейнером для всех вкладок (Clean Architecture / SOLID / DRY)
//

import SwiftUI

/// Правая панель инспектора (`30%` ширины центральной сцены, не менее `inspectorColumnMinWidth`).
/// В шапке отображает переключатель вкладок (`Logs`, `Changes`, `Artifacts`),
/// а под ним — единый скруглённый контейнер `AppSurfaceCardView`, внутри которого монтируется активная изолированная фича:
/// - `AgentLogsView` (`Features/AgentLogs`)
/// - `AgentChangesView` (`Features/AgentChanges`)
/// - `AgentArtifactsView` (`Features/AgentArtifacts`)
public struct InspectorView: View {
    public let width: CGFloat
    @State private var viewModel: InspectorViewModel

    @Environment(\.theme) private var theme

    public init(
        width: CGFloat,
        viewModel: InspectorViewModel? = nil
    ) {
        self.width = width
        self._viewModel = State(initialValue: viewModel ?? InspectorViewModel())
    }

    public var body: some View {
        let dimensions = theme.dimensions

        VStack(alignment: .leading, spacing: dimensions.workspaceHeaderBottomSpacing) {
            AppSegmentedTabPicker(
                items: viewModel.availableTabs,
                selectedItem: viewModel.selectedTab,
                accessibilityID: AppAccessibilityIDs.inspectorTabPicker,
                onSelect: { tab in
                    viewModel.selectTab(tab)
                }
            )
            .frame(maxWidth: .infinity, alignment: .center)

            AppSurfaceCardView(
                surfaceColor: theme.surfaceSidebar,
                expandsVertically: true
            ) {
                selectedTabContent
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(AppAccessibilityIDs.inspectorContainer)
        }
        .frame(width: max(width, dimensions.inspectorColumnMinWidth))
        .frame(maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private var selectedTabContent: some View {
        switch viewModel.selectedTab {
        case .logs:
            AgentLogsView(viewModel: viewModel.logsViewModel)
        case .changes:
            AgentChangesView(viewModel: viewModel.changesViewModel)
        case .artifacts:
            AgentArtifactsView(viewModel: viewModel.artifactsViewModel)
        }
    }
}

#Preview {
    let theme = WarmGraphiteTheme()
    return HStack(spacing: theme.dimensions.workspaceColumnSpacing) {
        InspectorView(width: theme.dimensions.sidebarIdealWidth)
        InspectorView(
            width: theme.dimensions.sidebarIdealWidth,
            viewModel: InspectorViewModel(initialTab: .artifacts)
        )
    }
    .padding(theme.dimensions.workspacePadding)
    .frame(height: theme.dimensions.previewSidebarHeight)
    .background(theme.surfaceContent)
    .appTheme(theme)
}
