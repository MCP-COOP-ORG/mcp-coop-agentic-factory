//
//  WorkspaceView.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/Views
//  Центральная рабочая область (70% ширины) с единым верхним блоком шапки (заголовок слева + вкладки по центру), сплитом 30%/70% по вертикали, безрамочным окном вывода диалога агента и композером промпта внизу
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
    @State private var agentOutputViewModel = AgentOutputViewModel()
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
                        agentOutputViewModel: agentOutputViewModel,
                        promptComposerViewModel: promptComposerViewModel,
                        width: widths.workspaceWidth
                    )
                } else {
                    WorkspaceView(
                        viewModel: viewModel,
                        agentOutputViewModel: agentOutputViewModel,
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
///   верхняя область `30%` (`minHeight = 220pt`), разделитель `1pt`, нижняя область `70%` (`minHeight = 300pt`),
///   внутри которой располагается безрамочное окно вывода текста `AgentOutputView` (с отступами `30pt` сверху и снизу) и прибитый к низу `PromptComposerView`.
public struct WorkspaceView: View {
    @Bindable var viewModel: WorkspaceViewModel
    @Bindable var agentOutputViewModel: AgentOutputViewModel
    @Bindable var promptComposerViewModel: PromptComposerViewModel
    public let width: CGFloat

    @Environment(\.theme) private var theme

    public init(
        viewModel: WorkspaceViewModel,
        agentOutputViewModel: AgentOutputViewModel? = nil,
        promptComposerViewModel: PromptComposerViewModel? = nil,
        width: CGFloat
    ) {
        self.viewModel = viewModel
        let resolvedOutputVM = agentOutputViewModel ?? AgentOutputViewModel()
        let resolvedComposerVM = promptComposerViewModel ?? PromptComposerViewModel()
        if resolvedComposerVM.onSubmitPrompt == nil {
            resolvedComposerVM.onSubmitPrompt = { [weak resolvedOutputVM] submittedPrompt in
                resolvedOutputVM?.appendUserPrompt(submittedPrompt)
            }
        }
        self.agentOutputViewModel = resolvedOutputVM
        self.promptComposerViewModel = resolvedComposerVM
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

                    // Нижняя область Workspace: 70% высоты (минимум 300pt), внутри безрамочный вывод текста диалога (отступы 30pt сверху/снизу) и композер промпта внизу
                    VStack(spacing: 0) {
                        AgentOutputView(viewModel: agentOutputViewModel)

                        PromptComposerView(viewModel: promptComposerViewModel)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(
                        minHeight: theme.dimensions.workspaceBottomMinHeight,
                        idealHeight: heights.bottomHeight,
                        maxHeight: heights.bottomHeight,
                        alignment: .bottom
                    )
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier(AppAccessibilityIDs.workspaceBottomArea)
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
