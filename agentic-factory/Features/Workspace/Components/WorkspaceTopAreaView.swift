//
//  WorkspaceTopAreaView.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/Components
//  Верхняя секция рабочей области (30% высоты): слева панель Agents (250pt) + вертикальная линия 1pt + справа 0...5 карточек-колонок в стиле Inspector из переменных WorkspaceViewModel (Clean Architecture / SOLID / DRY)
//

import SwiftUI

/// Верхняя область `WorkspaceView` (30% высоты, минимум `220pt`), разделённая по горизонтали на:
/// 1. Левый контейнер `250pt` (`workspaceAgentsPanelWidth`) с компактным заголовком `Agents` (с иконкой) и списком агентов (`[MA]`, `[SA-1]`, `[SA-2]`).
/// 2. Вертикальный разделитель `1pt` (`AppDivider(.vertical)`).
/// 3. Правый многоколоночный контейнер во всю оставшуюся ширину (`0...5` карточек-колонок `AppSurfaceCardView` в стиле `Inspector`, без внутренних вертикальных разделителей, рендерящихся динамически из переменных `pipelineColumnCount` / `harnessColumnCount` / `contextColumnCount`).
public struct WorkspaceTopAreaView: View {
    public let viewModel: WorkspaceViewModel

    @Environment(\.theme) private var theme

    public init(viewModel: WorkspaceViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        HStack(spacing: 0) {
            agentsLeftContainer
                .frame(width: theme.dimensions.workspaceAgentsPanelWidth)
                .frame(maxHeight: .infinity, alignment: .topLeading)

            AppDivider(.vertical)
                .accessibilityIdentifier(AppAccessibilityIDs.workspaceAgentsPanelDivider)

            rightColumnsContainer
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(viewModel.selectedTab.title)
        .accessibilityIdentifier(AppAccessibilityIDs.workspaceTopArea)
    }

    /// Левый контейнер `250pt`: компактный заголовок `Agents` с иконкой сверху и список агентов для переключения контекста `Workspace`.
    private var agentsLeftContainer: some View {
        let dimensions = theme.dimensions

        return VStack(alignment: .leading, spacing: 0) {
            AppColumnHeaderView(
                title: viewModel.agentsHeaderTitle,
                systemImage: AppSymbols.agents,
                style: .compactSection,
                alignment: .leading,
                titleAccessibilityID: AppAccessibilityIDs.workspaceAgentsHeader
            )
            .padding(.horizontal, dimensions.workspaceAgentsHeaderHorizontalPadding)
            .padding(.top, dimensions.workspaceAgentsHeaderTopPadding)
            .padding(.bottom, dimensions.workspaceAgentsHeaderBottomPadding)

            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: dimensions.workspaceAgentsRowSpacing) {
                    ForEach(viewModel.availableAgents) { agent in
                        SidebarActionRowButton(
                            title: agent.bracketedBadge,
                            isSelected: viewModel.selectedAgent == agent
                        ) {
                            viewModel.selectAgent(agent)
                        }
                        .accessibilityIdentifier(AppAccessibilityIDs.workspaceAgentRow(for: agent.code))
                    }
                }
                .padding(.horizontal, dimensions.workspaceAgentsListHorizontalPadding)
                .padding(.bottom, dimensions.workspaceAgentsListBottomPadding)
            }
            .scrollIndicators(.automatic)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.workspaceAgentsPanel)
    }

    /// Правый контейнер во всю оставшуюся ширину с `0...5` карточками-колонками (`AppSurfaceCardView` в стиле `Inspector`), рендерящимися по числу в переменной активной секции.
    private var rightColumnsContainer: some View {
        let dimensions = theme.dimensions
        let columnCount = viewModel.activeTopColumnCount

        return Group {
            if columnCount > 0 {
                HStack(spacing: dimensions.workspaceTopColumnsSpacing) {
                    ForEach(0..<columnCount, id: \.self) { columnIndex in
                        AppSurfaceCardView(
                            surfaceColor: theme.surfaceSidebar,
                            expandsVertically: true
                        ) {
                            Color.clear
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(
                            "\(viewModel.selectedAgent.bracketedBadge) \(viewModel.selectedTab.title) \(columnIndex + 1)"
                        )
                        .accessibilityIdentifier(
                            AppAccessibilityIDs.workspaceTopColumn(index: columnIndex)
                        )
                    }
                }
            } else {
                Color.clear
            }
        }
        .padding(.horizontal, dimensions.workspaceTopColumnsHorizontalPadding)
        .padding(.bottom, dimensions.workspaceTopColumnsBottomPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.workspaceTopColumnsContainer)
    }
}
