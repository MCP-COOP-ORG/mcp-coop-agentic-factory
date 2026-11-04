//
//  AgentChangesView.swift
//  MCP Coop: Agentic Factory
//  Features/AgentChanges/Views
//  Изолированное представление фичи отслеживания изменённых файлов ИИ-агента (AgentChanges): использует универсальный каркас InspectorTabScaffoldView и InspectorCollapsibleGroupView (SRP / SOLID / DRY)
//

import SwiftUI

/// Корневое представление изолированной фичи отслеживания изменённых файлов ИИ-агента (`Features/AgentChanges`),
/// встраиваемое во вкладку `Changes` панели инспектора (`InspectorView`).
/// Использует универсальный `InspectorTabScaffoldView` и общий `InspectorCollapsibleGroupView` (`100% DRY` с `AgentArtifactsView`),
/// передавая отфильтрованные группы папок `viewModel.filteredGroups` и строки файлов `AgentChangedFileRowView`.
public struct AgentChangesView: View {
    @Bindable var viewModel: AgentChangesViewModel

    public init(viewModel: AgentChangesViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        InspectorTabScaffoldView(
            viewModel: viewModel.tabViewModel,
            items: viewModel.filteredGroups,
            scrollViewAccessibilityID: AppAccessibilityIDs.inspectorChangesScrollView
        ) { group in
            let isExpanded = viewModel.isDirectoryExpanded(group.directoryPath)

            InspectorCollapsibleGroupView(
                systemImage: AppSymbols.folder,
                title: group.directoryPath,
                titleTruncationMode: .middle,
                isExpanded: isExpanded,
                headerAccessibilityID: viewModel.directoryHeaderAccessibilityID(for: group.directoryPath),
                items: group.files,
                onToggleExpand: {
                    viewModel.toggleDirectory(group.directoryPath)
                }
            ) { fileItem in
                AgentChangedFileRowView(
                    item: fileItem,
                    accessibilityID: viewModel.rowAccessibilityID(for: fileItem),
                    isSelected: viewModel.selectedFileID == fileItem.id,
                    onSelect: {
                        viewModel.selectFile(fileItem)
                    }
                )
            }
        }
    }
}

#Preview {
    let theme = WarmGraphiteTheme()
    return AgentChangesView(
        viewModel: AgentChangesViewModel(
            initialFiles: AgentChangesViewModel.defaultSampleFiles()
        )
    )
    .frame(
        width: theme.dimensions.sidebarIdealWidth,
        height: theme.dimensions.previewSidebarHeight
    )
    .background(theme.surfaceSidebar)
    .appTheme(theme)
}
