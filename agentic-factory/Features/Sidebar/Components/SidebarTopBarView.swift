//
//  SidebarTopBarView.swift
//  MCP Coop: Agentic Factory
//  Features/Sidebar/Components
//  Верхний блок сайдбара (кнопка New Conversation и поле поиска Search с единым вертикальным ритмом)
//

import SwiftUI

/// Верхний фиксированный блок сайдбара:
/// содержит кнопку «New Conversation» и строку поиска «Search», разделённые единым шагом `sidebarBlockSpacing`.
struct SidebarTopBarView: View {
    @Bindable var viewModel: SidebarViewModel
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: theme.dimensions.sidebarBlockSpacing) {
            SidebarActionRowButton(
                title: AppStrings.newConversationTitle,
                systemImage: AppSymbols.newConversation,
                tooltip: AppStrings.newConversationTooltip,
                isCompact: false,
                action: viewModel.createNewConversation
            )
            .accessibilityIdentifier(AppAccessibilityIDs.newConversationButton)
            .keyboardShortcut(AppShortcuts.newConversationKey, modifiers: .command)

            SidebarSearchBarView(viewModel: viewModel)
        }
    }
}

#Preview {
    let theme = WarmGraphiteTheme()
    return SidebarTopBarView(viewModel: SidebarViewModel())
        .padding()
        .frame(width: theme.dimensions.sidebarIdealWidth)
        .background(theme.surfaceSidebar)
        .appTheme(theme)
}
