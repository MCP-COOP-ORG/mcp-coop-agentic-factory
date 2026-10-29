//
//  WorkspaceView.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/Views
//  Представление рабочей области (Workspace): сплит 70%/30% с Pipeline и внутреннее вертикальное деление 30%/70%
//

import SwiftUI

/// Корневой сплит-контейнер рабочей сцены (70% `Workspace` / 30% `AuxiliaryColumn` с `minWidth = 200pt`).
/// При переносе сайдбара на правую сторону (`isMirrored == true`) зеркально меняет колонки местами.
struct WorkspaceSplitView<AuxiliaryColumn: View>: View {
    var isMirrored: Bool = false
    @ViewBuilder let auxiliaryColumn: (CGFloat) -> AuxiliaryColumn

    @Environment(\.theme) private var theme
    @FocusedValue(\.sidebarCommandHandler) private var sidebarCommandHandler
    @State private var viewModel = WorkspaceViewModel()

    var body: some View {
        GeometryReader { sceneGeo in
            let widths = viewModel.columnWidths(
                forTotalWidth: sceneGeo.size.width,
                dimensions: theme.dimensions
            )

            HStack(alignment: .top, spacing: theme.dimensions.detailColumnSpacing) {
                if isMirrored {
                    auxiliaryColumn(widths.pipelineWidth)
                    workspaceColumn(width: widths.workspaceWidth)
                } else {
                    workspaceColumn(width: widths.workspaceWidth)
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

    private func workspaceColumn(width: CGFloat) -> some View {
        WorkspaceView(viewModel: viewModel, width: width)
    }
}

// MARK: - Центральная колонка Workspace (70% ширины, внутри: 30% верх / 70% низ по вертикали)

/// Независимое представление центральной рабочей области (`Workspace`):
/// - сверху центрированный заголовок с иконкой проекта («Проект-1»);
/// - под ним вертикальное разделение без внутренних заголовков:
///   верхняя область `30%` (`minHeight = 220pt`), временный разделитель `1pt`, нижняя область `70%` (`minHeight = 300pt`).
struct WorkspaceView: View {
    @Bindable var viewModel: WorkspaceViewModel
    let width: CGFloat

    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .center, spacing: theme.dimensions.detailHeaderBottomSpacing) {
            AppColumnHeaderView(
                title: viewModel.projectTitle,
                systemImage: AppSymbols.folder,
                alignment: .center,
                titleAccessibilityID: AppAccessibilityIDs.detailProjectTitle
            )

            GeometryReader { columnGeo in
                let heights = viewModel.sectionHeights(
                    forAvailableHeight: columnGeo.size.height,
                    dimensions: theme.dimensions
                )

                VStack(spacing: 0) {
                    // Верхняя область Workspace: максимум 30% высоты, минимум 220pt
                    workspaceSection(
                        height: heights.topHeight,
                        minHeight: theme.dimensions.workspaceTopMinHeight,
                        accessibilityID: AppAccessibilityIDs.workspaceTopArea
                    )

                    // Временная линия 1pt для визуального контроля пропорции 30% / 70%
                    AppDivider(.horizontal)
                        .accessibilityElement(children: .ignore)
                        .accessibilityIdentifier(AppAccessibilityIDs.workspaceSectionDivider)

                    // Нижняя область Workspace: 70% высоты, минимум 300pt
                    workspaceSection(
                        height: heights.bottomHeight,
                        minHeight: theme.dimensions.workspaceBottomMinHeight,
                        accessibilityID: AppAccessibilityIDs.workspaceBottomArea
                    )
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .frame(width: width)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    /// Унифицированная секция вертикального сплита внутри `WorkspaceView` (DRY).
    private func workspaceSection(
        height: CGFloat,
        minHeight: CGFloat,
        accessibilityID: String
    ) -> some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(
                minHeight: minHeight,
                idealHeight: height,
                maxHeight: height
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(viewModel.projectTitle)
            .accessibilityIdentifier(accessibilityID)
    }
}

#Preview {
    WorkspaceSplitView { pipelineWidth in
        PipelineView(width: pipelineWidth)
    }
    .appTheme(WarmGraphiteTheme())
}
