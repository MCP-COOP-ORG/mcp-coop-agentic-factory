//
//  AgentLogsView.swift
//  MCP Coop: Agentic Factory
//  Features/AgentLogs/Views
//  Изолированное представление фичи потока логов ИИ-агента (AgentLogs): использует универсальный каркас InspectorTabScaffoldView со встроенным скролл-списком (SRP / SOLID / DRY)
//

import SwiftUI

/// Корневое представление изолированной фичи потока логов работы ИИ-агента (`Features/AgentLogs`),
/// встраиваемое во вкладку `Logs` панели инспектора (`InspectorView`).
/// Использует универсальный `InspectorTabScaffoldView` со встроенным `InspectorItemStreamListView` (`100% DRY` для `Logs`, `Changes` и `Artifacts`),
/// передавая отфильтрованные записи `viewModel.filteredEntries` и карточку строки `AgentLogRowView`.
public struct AgentLogsView: View {
    @Bindable var viewModel: AgentLogsViewModel

    public init(viewModel: AgentLogsViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        InspectorTabScaffoldView(
            viewModel: viewModel.tabViewModel,
            items: viewModel.filteredEntries,
            scrollViewAccessibilityID: AppAccessibilityIDs.inspectorLogsScrollView
        ) { entry in
            AgentLogRowView(
                entry: entry,
                accessibilityID: viewModel.rowAccessibilityID(for: entry)
            )
        }
    }
}

#Preview {
    let theme = WarmGraphiteTheme()
    return AgentLogsView(viewModel: AgentLogsViewModel(initialEntries: AgentLogsViewModel.defaultSampleEntries()))
        .frame(
            width: theme.dimensions.sidebarIdealWidth,
            height: theme.dimensions.previewSidebarHeight
        )
        .background(theme.surfaceSidebar)
        .appTheme(theme)
}
