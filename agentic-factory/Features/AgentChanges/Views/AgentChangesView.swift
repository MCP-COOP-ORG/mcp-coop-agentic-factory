//
//  AgentChangesView.swift
//  MCP Coop: Agentic Factory
//  Features/AgentChanges/Views
//  Изолированное представление фичи отслеживания изменённых файлов ИИ-агента (AgentChanges): использует универсальный каркас InspectorTabScaffoldView со встроенным скролл-списком карточек папок (SRP / SOLID / DRY)
//

import SwiftUI

/// Корневое представление изолированной фичи отслеживания изменённых файлов ИИ-агента (`Features/AgentChanges`),
/// встраиваемое во вкладку `Changes` панели инспектора (`InspectorView`).
/// Использует универсальный `InspectorTabScaffoldView` со встроенным `InspectorItemStreamListView` (`100% DRY` с `AgentLogsView`),
/// передавая отфильтрованные группы папок `viewModel.filteredGroups` и карточку папки `AgentChangeDirectoryCardView`.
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
            AgentChangeDirectoryCardView(
                group: group,
                isExpanded: viewModel.isDirectoryExpanded(group.directoryPath),
                headerAccessibilityID: viewModel.directoryHeaderAccessibilityID(for: group.directoryPath),
                rowAccessibilityIDProvider: { fileItem in
                    viewModel.rowAccessibilityID(for: fileItem)
                },
                onToggleExpand: {
                    viewModel.toggleDirectory(group.directoryPath)
                }
            )
        }
    }
}

#Preview {
    let theme = WarmGraphiteTheme()
    return AgentChangesView(viewModel: AgentChangesViewModel())
        .frame(
            width: theme.dimensions.sidebarIdealWidth,
            height: theme.dimensions.previewSidebarHeight
        )
        .background(theme.surfaceSidebar)
        .appTheme(theme)
}
