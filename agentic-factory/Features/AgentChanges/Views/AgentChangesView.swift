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
        InspectorTabScaffoldView(viewModel: viewModel.tabViewModel) {
            VStack(alignment: .leading, spacing: .zero) {
                workingTreeChangesContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                if !viewModel.unpushedCommits.isEmpty {
                    AppDivider(.horizontal)

                    AgentUnpushedCommitsSectionView(viewModel: viewModel)
                }
            }
        }
    }

    @ViewBuilder
    private var workingTreeChangesContent: some View {
        if viewModel.filteredGroups.isEmpty && !viewModel.unpushedCommits.isEmpty {
            VStack(spacing: .zero) {
                Spacer(minLength: .zero)

                Text(AppStrings.inspectorChangesWorkingTreeClean)
                    .font(theme.typography.logMessage)
                    .foregroundStyle(theme.textMuted)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, theme.dimensions.inspectorListHorizontalPadding)
                    .accessibilityIdentifier(AppAccessibilityIDs.inspectorChangesWorkingTreeCleanLabel)

                Spacer(minLength: .zero)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityIdentifier(AppAccessibilityIDs.inspectorChangesScrollView)
        } else {
            InspectorItemStreamListView(
                items: viewModel.filteredGroups,
                scrollFadeState: viewModel.tabViewModel.scrollFadeState,
                scrollViewAccessibilityID: AppAccessibilityIDs.inspectorChangesScrollView,
                onScrollFadeChanged: { newState in
                    viewModel.tabViewModel.updateScrollFadeState(newState)
                }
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

    @Environment(\.theme) private var theme
}

/// Нижняя скроллируемая область фиксированной высоты `160pt` (`unpushedCommitsSectionHeight`) со списком незапушенных локальных коммитов (`AC-9`, `AC-10`).
private struct AgentUnpushedCommitsSectionView: View {
    @Bindable var viewModel: AgentChangesViewModel

    @Environment(\.theme) private var theme

    var body: some View {
        let dimensions = theme.dimensions
        let inspectorMetrics = dimensions.inspector

        VStack(alignment: .leading, spacing: .zero) {
            Text(AppStrings.inspectorChangesUnpushedCommitsHeader(count: viewModel.unpushedCommits.count))
                .font(theme.typography.sectionHeader)
                .foregroundStyle(theme.textSecondary)
                .padding(.horizontal, dimensions.inspectorListHorizontalPadding)
                .padding(.top, inspectorMetrics.unpushedCommitsHeaderTopPadding)
                .padding(.bottom, inspectorMetrics.unpushedCommitsHeaderBottomPadding)
                .accessibilityIdentifier(AppAccessibilityIDs.inspectorChangesUnpushedHeader)

            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: inspectorMetrics.unpushedCommitsRowSpacing) {
                    ForEach(viewModel.unpushedCommits) { commit in
                        AgentUnpushedCommitRowView(
                            item: commit,
                            accessibilityID: viewModel.unpushedRowAccessibilityID(for: commit)
                        )
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, dimensions.inspectorListHorizontalPadding)
                .padding(.bottom, dimensions.inspectorListVerticalPadding)
            }
            .scrollIndicators(.automatic)
            .accessibilityIdentifier(AppAccessibilityIDs.inspectorChangesUnpushedScrollView)
            .appScrollEdgeFadeTracking(
                state: viewModel.unpushedScrollFadeState,
                fadeHeight: dimensions.inspectorListScrollFadeHeight,
                threshold: dimensions.layoutSubpixelThreshold,
                onStateChange: { newState in
                    viewModel.updateUnpushedScrollFadeState(newState)
                }
            )
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(height: inspectorMetrics.unpushedCommitsSectionHeight)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.inspectorChangesUnpushedSection)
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
