//
//  DetailView.swift
//  MCP Coop: Agentic Factory
//  Features/Detail/Views
//  Тонкий сплит-контейнер рабочей области (70% Проект / 30% Боковая колонка) с инверсией зависимостей (DIP)
//

import SwiftUI

/// Основная рабочая область приложения, незаметно разделённая на две колонки (70% Проект / 30% правая колонка с `minWidth = 200pt`).
/// Не зависит напрямую от `Features/Pipeline` (Dependency Inversion): дочерняя 30%-я колонка передаётся через `@ViewBuilder`.
/// При переносе сайдбара на правую сторону (`isMirrored == true`) зеркально меняет колонки местами.
struct DetailView<AuxiliaryColumn: View>: View {
    var isMirrored: Bool = false
    @ViewBuilder let auxiliaryColumn: (CGFloat) -> AuxiliaryColumn

    @Environment(\.theme) private var theme
    @FocusedValue(\.sidebarCommandHandler) private var sidebarCommandHandler
    @State private var viewModel = DetailViewModel()

    var body: some View {
        GeometryReader { detailGeo in
            let widths = viewModel.columnWidths(
                forTotalWidth: detailGeo.size.width,
                dimensions: theme.dimensions
            )

            HStack(alignment: .top, spacing: theme.dimensions.detailColumnSpacing) {
                if isMirrored {
                    auxiliaryColumn(widths.pipelineWidth)

                    DetailProjectColumnView(
                        title: viewModel.projectTitle,
                        width: widths.projectWidth
                    )
                } else {
                    DetailProjectColumnView(
                        title: viewModel.projectTitle,
                        width: widths.projectWidth
                    )

                    auxiliaryColumn(widths.pipelineWidth)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(theme.dimensions.detailWorkspacePadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            theme.surfaceContent
                .ignoresSafeArea()
        )
        .contentShape(Rectangle())
        .onTapGesture {
            sidebarCommandHandler?.unfocusSearch()
        }
    }
}

// MARK: - Центральная колонка рабочей области проекта (70%)

/// Центральная колонка рабочей области (70%) с некликабельной иконкой проекта и динамическим заголовком по центру блока.
private struct DetailProjectColumnView: View {
    let title: String
    let width: CGFloat

    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .center, spacing: theme.dimensions.detailHeaderBottomSpacing) {
            AppColumnHeaderView(
                title: title,
                systemImage: AppSymbols.folder,
                alignment: .center,
                titleAccessibilityID: AppAccessibilityIDs.detailProjectTitle
            )

            Spacer(minLength: 0)
        }
        .frame(width: width)
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

#Preview {
    DetailView { pipelineWidth in
        PipelineView(width: pipelineWidth)
    }
    .appTheme(WarmGraphiteTheme())
}
