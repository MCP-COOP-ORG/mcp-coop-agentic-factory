//
//  InspectorView.swift
//  MCP Coop: Agentic Factory
//  Features/Inspector/Views
//  Панель инспектора (Logs / Changes / Artifacts) с переключателем вкладок в шапке и модульным контентом внутри карточки
//

import SwiftUI

/// Независимая колонка инспектора (`Inspector`, 30% ширины рабочего пространства, минимум 200pt).
/// Содержит переключатель вкладок (`Logs`, `Changes`, `Artifacts`) в верхней шапке и выделенную карточку (`AppSurfaceCardView`),
/// внутри которой отображается изолированная фича активной вкладки со своей капсульной сортировкой сверху и контентной областью снизу.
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
        VStack(alignment: .center, spacing: theme.dimensions.workspaceHeaderBottomSpacing) {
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
                activeTabFeatureView
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(viewModel.title)
            .accessibilityIdentifier(AppAccessibilityIDs.inspectorContainer)
        }
        .frame(
            minWidth: theme.dimensions.inspectorColumnMinWidth,
            idealWidth: width,
            maxWidth: width,
            maxHeight: .infinity,
            alignment: .top
        )
    }

    @ViewBuilder
    private var activeTabFeatureView: some View {
        switch viewModel.selectedTab {
        case .logs:
            LogsInspectorView(viewModel: viewModel.logsViewModel)
        case .changes:
            ChangesInspectorView(viewModel: viewModel.changesViewModel)
        case .artifacts:
            ArtifactsInspectorView(viewModel: viewModel.artifactsViewModel)
        }
    }
}

#Preview {
    let theme = WarmGraphiteTheme()
    return InspectorView(width: 280)
        .padding(theme.dimensions.workspacePadding)
        .background(theme.surfaceContent)
        .appTheme(theme)
}
