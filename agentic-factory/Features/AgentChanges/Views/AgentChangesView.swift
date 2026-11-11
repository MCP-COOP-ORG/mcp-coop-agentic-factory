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
/// рекурсивно рендеря компактное дерево изменённых папок `viewModel.filteredDirectoryTree` и строки файлов `AgentChangedFileRowView`.
public struct AgentChangesView: View {
    @Bindable var viewModel: AgentChangesViewModel

    @Environment(\.theme) private var theme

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
        if viewModel.showsWorkingTreeCleanState {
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
                items: viewModel.filteredDirectoryTree,
                scrollFadeState: viewModel.tabViewModel.scrollFadeState,
                scrollViewAccessibilityID: AppAccessibilityIDs.inspectorChangesScrollView,
                onScrollFadeChanged: { newState in
                    viewModel.tabViewModel.updateScrollFadeState(newState)
                }
            ) { node in
                AgentChangeDirectoryTreeNodeView(
                    node: node,
                    viewModel: viewModel
                )
            }
        }
    }
}

/// Изолированный рекурсивный узел компактного дерева изменённых папок (`AttributeGraph`-friendly, `100% DRY`).
/// Рендерит раскрывающуюся папку через `InspectorCollapsibleGroupView` (`8pt` отступ на уровень иерархии),
/// размещая внутри сначала вложенные подпапки (`A -> Z`), а затем файлы текущей папки (`A -> Z`).
private struct AgentChangeDirectoryTreeNodeView: View {
    let node: AgentChangeDirectoryTreeNode
    let viewModel: AgentChangesViewModel

    var body: some View {
        let isExpanded = viewModel.isDirectoryExpanded(node.directoryPath)

        InspectorCollapsibleGroupView(
            systemImage: AppSymbols.folder,
            title: node.displayTitle,
            titleTruncationMode: .middle,
            isExpanded: isExpanded,
            headerAccessibilityID: viewModel.directoryHeaderAccessibilityID(for: node.directoryPath),
            onToggleExpand: {
                viewModel.toggleDirectory(node.directoryPath)
            }
        ) {
            ForEach(node.children) { childNode in
                AgentChangeDirectoryTreeNodeView(
                    node: childNode,
                    viewModel: viewModel
                )
            }

            ForEach(node.files) { fileItem in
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

/// Нижняя скроллируемая область фиксированной высоты `160pt` (`unpushedCommitsSectionHeight`) со списком незапушенных локальных коммитов (`AC-9`, `AC-10`).
/// Переиспользует `InspectorItemStreamListView` (`100% DRY`) для скролла, анимаций и градиентной маски краёв.
private struct AgentUnpushedCommitsSectionView: View {
    @Bindable var viewModel: AgentChangesViewModel

    @Environment(\.theme) private var theme
    @State private var isPushButtonHovered = false

    var body: some View {
        let dimensions = theme.dimensions
        let inspectorMetrics = dimensions.inspector

        VStack(alignment: .leading, spacing: .zero) {
            HStack(alignment: .center, spacing: dimensions.iconGroupSpacing) {
                Text(AppStrings.inspectorChangesUnpushedCommitsHeader(count: viewModel.unpushedCommits.count))
                    .font(theme.typography.sectionHeader)
                    .foregroundStyle(theme.textSecondary)
                    .accessibilityIdentifier(AppAccessibilityIDs.inspectorChangesUnpushedHeader)

                Spacer(minLength: dimensions.iconGroupSpacing)

                unpushedPushButton(inspectorMetrics: inspectorMetrics)
            }
            .padding(.horizontal, dimensions.inspectorListHorizontalPadding)
            .padding(.top, inspectorMetrics.unpushedCommitsHeaderTopPadding)
            .padding(.bottom, inspectorMetrics.unpushedCommitsHeaderBottomPadding)

            InspectorItemStreamListView(
                items: viewModel.unpushedCommits,
                scrollFadeState: viewModel.unpushedScrollFadeState,
                scrollViewAccessibilityID: AppAccessibilityIDs.inspectorChangesUnpushedScrollView,
                itemSpacing: inspectorMetrics.unpushedCommitsRowSpacing,
                topPadding: .zero,
                onScrollFadeChanged: { newState in
                    viewModel.updateUnpushedScrollFadeState(newState)
                }
            ) { commit in
                AgentUnpushedCommitRowView(
                    item: commit,
                    accessibilityID: viewModel.unpushedRowAccessibilityID(for: commit)
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(height: inspectorMetrics.unpushedCommitsSectionHeight)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.inspectorChangesUnpushedSection)
    }

    private func unpushedPushButton(inspectorMetrics: ThemeDimensions.Inspector) -> some View {
        let fillOpacity = isPushButtonHovered
            ? AppAnimations.tileChipHoverFillOpacity
            : AppAnimations.tileChipFillOpacity
        let borderOpacity = isPushButtonHovered
            ? AppAnimations.tileChipHoverBorderOpacity
            : AppAnimations.tileChipBorderOpacity

        return Button {
            viewModel.requestPushUnpushedCommits()
        } label: {
            HStack(spacing: inspectorMetrics.unpushedPushButtonIconSpacing) {
                if viewModel.isPushingCommits {
                    ProgressView()
                        .controlSize(.mini)
                        .frame(
                            width: inspectorMetrics.unpushedPushButtonIconSize,
                            height: inspectorMetrics.unpushedPushButtonIconSize
                        )
                } else {
                    Image(systemName: AppSymbols.gitPush)
                        .font(theme.typography.logActorBadge)
                        .foregroundStyle(theme.statusWarning)
                }

                Text(AppStrings.inspectorChangesPushButtonTitle)
                    .font(theme.typography.logActorBadge)
                    .foregroundStyle(theme.statusWarning)
            }
            .padding(.horizontal, inspectorMetrics.unpushedPushButtonHorizontalPadding)
            .padding(.vertical, inspectorMetrics.unpushedPushButtonVerticalPadding)
            .background(
                RoundedRectangle(cornerRadius: inspectorMetrics.unpushedPushButtonCornerRadius, style: .continuous)
                    .fill(theme.statusWarning.opacity(fillOpacity))
            )
            .overlay(
                RoundedRectangle(cornerRadius: inspectorMetrics.unpushedPushButtonCornerRadius, style: .continuous)
                    .strokeBorder(theme.statusWarning.opacity(borderOpacity), lineWidth: theme.dimensions.tile.borderWidth)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(viewModel.isPushingCommits)
        .help(AppStrings.inspectorChangesPushButtonTooltip)
        .onHover { isPushButtonHovered = $0 }
        .accessibilityIdentifier(AppAccessibilityIDs.inspectorChangesUnpushedPushButton)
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
