//
//  LogsView.swift
//  MCP Coop: Agentic Factory
//  Features/Logs/Views
//  Представление независимой колонки «Логи» с центрированным заголовком (иконка + текст) и выделенной обёрткой
//

import SwiftUI

/// Независимое представление колонки «Логи» (30% рабочей области, но не менее `200pt`).
/// Содержит постоянный центрированный заголовок с иконкой логов и визуально выделенный контейнер на всё оставшееся место.
struct LogsView: View {
    let width: CGFloat
    @State private var viewModel = LogsViewModel()

    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .center, spacing: theme.dimensions.workspaceHeaderBottomSpacing) {
            AppColumnHeaderView(
                title: viewModel.title,
                systemImage: AppSymbols.logs,
                alignment: .center,
                titleAccessibilityID: AppAccessibilityIDs.logsTitle
            )

            // Выделенная область-обёртка на всё оставшееся место под заголовком «Логи»
            AppSurfaceCardView(
                surfaceColor: theme.surfaceSidebar,
                expandsVertically: true
            ) {
                Color.clear
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(viewModel.title)
            .accessibilityIdentifier(AppAccessibilityIDs.logsContainer)
        }
        .frame(width: width)
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

#Preview {
    let theme = WarmGraphiteTheme()
    return LogsView(width: theme.dimensions.logsColumnMinWidth)
        .padding(theme.dimensions.workspacePadding)
        .background(theme.surfaceContent)
        .appTheme(theme)
}
