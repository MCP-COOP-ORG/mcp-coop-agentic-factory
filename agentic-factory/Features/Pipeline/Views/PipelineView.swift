//
//  PipelineView.swift
//  MCP Coop: Agentic Factory
//  Features/Pipeline/Views
//  Представление независимой колонки «Пайплайн» с центрированным заголовком (иконка + текст) и выделенной обёрткой
//

import SwiftUI

/// Независимое представление колонки «Пайплайн» (30% рабочей области, но не менее `200pt`).
/// Содержит постоянный центрированный заголовок с иконкой пайплайна и визуально выделенный контейнер на всё оставшееся место.
struct PipelineView: View {
    let width: CGFloat
    @State private var viewModel = PipelineViewModel()

    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .center, spacing: theme.dimensions.detailHeaderBottomSpacing) {
            AppColumnHeaderView(
                title: viewModel.title,
                systemImage: AppSymbols.pipeline,
                alignment: .center,
                titleAccessibilityID: AppAccessibilityIDs.detailPipelineTitle
            )

            // Выделенная область-обёртка на всё оставшееся место под заголовком «Пайплайн»
            AppSurfaceCardView(
                surfaceColor: theme.surfaceSidebar,
                expandsVertically: true
            ) {
                Color.clear
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(viewModel.title)
            .accessibilityIdentifier(AppAccessibilityIDs.detailPipelineContainer)
        }
        .frame(width: width)
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

#Preview {
    let theme = WarmGraphiteTheme()
    return PipelineView(width: theme.dimensions.detailPipelineMinWidth)
        .padding(theme.dimensions.detailWorkspacePadding)
        .background(theme.surfaceContent)
        .appTheme(theme)
}
