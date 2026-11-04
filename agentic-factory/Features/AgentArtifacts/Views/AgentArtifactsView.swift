//
//  AgentArtifactsView.swift
//  MCP Coop: Agentic Factory
//  Features/AgentArtifacts/Views
//  Изолированное представление вкладки артефактов ИИ-агента с раскрывающимися группами категорий, строками файлов, выбором и контекстным меню (Clean Architecture / SOLID / DRY)
//

import SwiftUI

/// Изолированная вьюха вкладки `Artifacts` (`Features/AgentArtifacts/Views`).
/// Использует единый `InspectorTabScaffoldView` для верхней капсулы сортировки (`All`, `Plans`, `Walkthroughs`, `Images`, `Attached Files`)
/// и рендерит сгруппированные по категориям раскрывающиеся секции (`InspectorCollapsibleGroupView`) со строками файлов (`AgentArtifactRowView`).
public struct AgentArtifactsView: View {
    @Bindable var viewModel: AgentArtifactsViewModel

    @Environment(\.theme) private var theme

    public init(viewModel: AgentArtifactsViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        InspectorTabScaffoldView(
            viewModel: viewModel.tabViewModel,
            items: viewModel.filteredGroups,
            scrollViewAccessibilityID: AppAccessibilityIDs.inspectorArtifactsScrollView
        ) { group in
            InspectorCollapsibleGroupView(
                systemImage: group.kind.systemImage,
                title: group.kind.title,
                titleTruncationMode: .tail,
                isExpanded: viewModel.isCategoryExpanded(group.kind),
                headerAccessibilityID: viewModel.groupHeaderAccessibilityID(for: group),
                items: group.items,
                onToggleExpand: {
                    viewModel.toggleCategory(group.kind)
                }
            ) { artifactItem in
                AgentArtifactRowView(
                    item: artifactItem,
                    accessibilityID: viewModel.rowAccessibilityID(for: artifactItem),
                    isSelected: viewModel.selectedArtifactID == artifactItem.id,
                    onSelect: {
                        viewModel.selectArtifact(artifactItem)
                    },
                    onRevealInFinder: {
                        viewModel.revealInFinder(artifactItem)
                    },
                    onCopyPath: {
                        viewModel.copyPath(artifactItem)
                    }
                )
            }
        }
    }
}

#Preview {
    let theme = WarmGraphiteTheme()
    return AgentArtifactsView(
        viewModel: AgentArtifactsViewModel(items: AgentArtifactViewModelPreviewCatalog.items)
    )
    .frame(
        width: theme.dimensions.sidebarIdealWidth,
        height: theme.dimensions.previewSidebarHeight
    )
    .background(theme.surfaceSidebar)
    .appTheme(theme)
}

private enum AgentArtifactViewModelPreviewCatalog {
    @MainActor
    static var items: [AgentArtifactItem] {
        AgentArtifactsViewModel.defaultSampleItems()
    }
}
