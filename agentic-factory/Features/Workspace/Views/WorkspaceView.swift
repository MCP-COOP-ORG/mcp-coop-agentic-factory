//
//  WorkspaceView.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/Views
//  Центральная рабочая область (70% ширины) с единым верхним блоком шапки (заголовок слева + вкладки по центру) и сплитом 30%/70% по вертикали
//

import SwiftUI
#if os(macOS)
import AppKit
#endif

/// Корневой сплит-контейнер рабочей сцены (70% `Workspace` / 30% `AuxiliaryColumn` с `minWidth = 200pt`).
/// При переносе сайдбара на правую сторону (`isMirrored == true`) зеркально меняет колонки местами.
public struct WorkspaceSplitView<AuxiliaryColumn: View>: View {
    public var isMirrored: Bool = false
    @ViewBuilder let auxiliaryColumn: (CGFloat) -> AuxiliaryColumn

    @Environment(\.theme) private var theme
    @FocusedValue(\.sidebarCommandHandler) private var sidebarCommandHandler
    @State private var viewModel = WorkspaceViewModel()
    @State private var promptComposerViewModel = PromptComposerViewModel()

    public init(
        isMirrored: Bool = false,
        @ViewBuilder auxiliaryColumn: @escaping (CGFloat) -> AuxiliaryColumn
    ) {
        self.isMirrored = isMirrored
        self.auxiliaryColumn = auxiliaryColumn
    }

    public var body: some View {
        GeometryReader { sceneGeo in
            let widths = viewModel.columnWidths(
                forTotalWidth: sceneGeo.size.width,
                dimensions: theme.dimensions
            )

            HStack(alignment: .top, spacing: theme.dimensions.workspaceColumnSpacing) {
                if isMirrored {
                    auxiliaryColumn(widths.auxiliaryWidth)
                    WorkspaceView(
                        viewModel: viewModel,
                        promptComposerViewModel: promptComposerViewModel,
                        width: widths.workspaceWidth
                    )
                } else {
                    WorkspaceView(
                        viewModel: viewModel,
                        promptComposerViewModel: promptComposerViewModel,
                        width: widths.workspaceWidth
                    )
                    auxiliaryColumn(widths.auxiliaryWidth)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(theme.dimensions.workspacePadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            theme.surfaceContent
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture {
                    sidebarCommandHandler?.unfocusSearch()
                    promptComposerViewModel.unfocus()
#if os(macOS)
                    NSApp.keyWindow?.makeFirstResponder(nil)
#endif
                }
        )
    }
}

// MARK: - Центральная колонка Workspace (70% ширины, внутри: 30% верх / 70% низ по вертикали)

/// Независимое представление центральной рабочей области (`Workspace`):
/// - сверху в одном блоке: слева постоянный заголовок `Workspace` с иконкой, по центру переключатель вкладок (`Pipeline / Harness / Context`);
/// - под ним вертикальное разделение без внешней карточки-рамки:
///   верхняя область `30%` (`minHeight = 220pt`), разделитель `1pt`, нижняя область `70%` (`minHeight = 300pt`) с композером промпта внизу.
public struct WorkspaceView: View {
    @Bindable var viewModel: WorkspaceViewModel
    @Bindable var promptComposerViewModel: PromptComposerViewModel
    public let width: CGFloat

    @Environment(\.theme) private var theme

    public init(
        viewModel: WorkspaceViewModel,
        promptComposerViewModel: PromptComposerViewModel? = nil,
        width: CGFloat
    ) {
        self.viewModel = viewModel
        self.promptComposerViewModel = promptComposerViewModel ?? PromptComposerViewModel()
        self.width = width
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: theme.dimensions.workspaceHeaderBottomSpacing) {
            workspaceHeaderBar

            GeometryReader { columnGeo in
                let heights = viewModel.sectionHeights(
                    forAvailableHeight: columnGeo.size.height,
                    dimensions: theme.dimensions
                )

                VStack(spacing: 0) {
                    // Верхняя область Workspace: максимум 30% высоты, минимум 220pt
                    AppTabPlaceholderView(tab: viewModel.selectedTab)
                        .frame(maxWidth: .infinity)
                        .frame(
                            minHeight: theme.dimensions.workspaceTopMinHeight,
                            idealHeight: heights.topHeight,
                            maxHeight: heights.topHeight
                        )
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(viewModel.selectedTab.title)
                        .accessibilityIdentifier(AppAccessibilityIDs.workspaceTopArea)

                    // Линия 1pt между верхней (30%) и нижней (70%) областями
                    AppDivider(.horizontal)
                        .accessibilityElement(children: .ignore)
                        .accessibilityIdentifier(AppAccessibilityIDs.workspaceSectionDivider)

                    // Нижняя область Workspace: 70% высоты, минимум 300pt, снизу прибит композер промпта
                    VStack(spacing: 0) {
                        Color.clear
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(viewModel.title)
                            .accessibilityIdentifier(AppAccessibilityIDs.workspaceBottomArea)

                        PromptComposerView(viewModel: promptComposerViewModel)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(
                        minHeight: theme.dimensions.workspaceBottomMinHeight,
                        idealHeight: heights.bottomHeight,
                        maxHeight: heights.bottomHeight,
                        alignment: .bottom
                    )
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .frame(width: width)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    /// Единая верхняя шапка колонки `Workspace`: заголовок с иконкой прижат влево (`.leading`),
    /// а переключатель вкладок `Pipeline / Harness / Context` отцентрирован в этой же строке (`.center`).
    private var workspaceHeaderBar: some View {
        ZStack(alignment: .center) {
            AppColumnHeaderView(
                title: viewModel.title,
                systemImage: AppSymbols.workspace,
                alignment: .leading,
                titleAccessibilityID: AppAccessibilityIDs.workspaceTitle
            )

            AppSegmentedTabPicker(
                items: viewModel.availableTabs,
                selectedItem: viewModel.selectedTab,
                accessibilityID: AppAccessibilityIDs.workspaceTopTabPicker,
                onSelect: { tab in
                    viewModel.selectTab(tab)
                }
            )
        }
        .frame(maxWidth: .infinity)
    }
}

#Preview {
    WorkspaceSplitView { inspectorWidth in
        InspectorView(width: inspectorWidth)
    }
    .appTheme(WarmGraphiteTheme())
}
