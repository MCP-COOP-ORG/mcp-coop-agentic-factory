//
//  WorkspaceTopAreaView.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/Components
//  Верхняя секция рабочей области (30% высоты): слева безрамочная скроллящаяся колонка Agents (250pt) с центрированным заголовком + вертикальная линия 1pt + справа 0...5 карточек-колонок в едином каркасе WorkspaceTopColumnScaffoldView (Clean Architecture / SOLID / DRY)
//

import SwiftUI

/// Верхняя область `WorkspaceView` (30% высоты, минимум `220pt`), разделённая по горизонтали на:
/// 1. Левую безрамочную колонку `250pt` (`agentsPanelWidth`) с центрированным компактным заголовком `Agents` (с иконкой) и вертикально скроллящимся списком агентов (`[MA]`, `[SA-1]`, `[SA-2]`).
/// 2. Вертикальный разделитель `1pt` (`AppDivider(.vertical)`).
/// 3. Правый многоколоночный контейнер во всю оставшуюся ширину (`0...5` карточек-колонок `WorkspaceTopColumnScaffoldView` в стиле `Inspector`, без внутренних вертикальных разделителей):
///    - `Pipeline`: `Hooks`, `MCP`, `Models` (для отображения рантайм-состояния агента);
///    - `Harness`: `Rules / Skills`, `MCP`, `Hooks` (для отображения доступных и инжектированных команд/ресурсов харнеса);
///    - `Context`: одиночная карточка контекста с центрированным подзаголовком `Context`.
public struct WorkspaceTopAreaView: View {
    public let viewModel: WorkspaceViewModel

    @Environment(\.theme) private var theme

    public init(viewModel: WorkspaceViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        let workspaceMetrics = theme.dimensions.workspace
        return HStack(spacing: 0) {
            agentsLeftContainer
                .frame(width: workspaceMetrics.agentsPanelWidth)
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

    /// Левая безрамочная колонка `250pt`: центрированный компактный подзаголовок `Agents` и вертикально скроллящийся список агентов.
    private var agentsLeftContainer: some View {
        let workspaceMetrics = theme.dimensions.workspace
        return WorkspaceTopColumnScaffoldView(
            headerTitle: viewModel.agentsHeaderTitle,
            headerSystemImage: AppSymbols.agents,
            headerAccessibilityID: AppAccessibilityIDs.workspaceAgentsHeader,
            scrollViewAccessibilityID: AppAccessibilityIDs.workspaceAgentsScrollView,
            chromeStyle: .borderless
        ) {
            VStack(alignment: .leading, spacing: workspaceMetrics.topColumnRowSpacing) {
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
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.workspaceAgentsPanel)
    }

    /// Правый контейнер во всю оставшуюся ширину с `0...5` карточками-колонками (`WorkspaceTopColumnScaffoldView` с `.surfaceCard`),
    /// использующий тот же унифицированный каркас подзаголовка и вертикального скролла, что и колонка `Agents`.
    private var rightColumnsContainer: some View {
        let workspaceMetrics = theme.dimensions.workspace
        let columns = viewModel.activeTopColumns

        return Group {
            if !columns.isEmpty {
                HStack(spacing: workspaceMetrics.topColumnsSpacing) {
                    ForEach(columns) { column in
                        WorkspaceTopColumnScaffoldView(
                            headerTitle: column.headerTitle,
                            headerSystemImage: column.headerSystemImage,
                            headerAccessibilityID: column.headerAccessibilityID,
                            scrollViewAccessibilityID: column.scrollViewAccessibilityID,
                            chromeStyle: .surfaceCard
                        ) {
                            Color.clear
                        }
                        .background(
                            Color.clear
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(columnAccessibilityLabel(for: column))
                                .accessibilityIdentifier(column.columnAccessibilityID)
                        )
                    }
                }
            } else {
                Color.clear
            }
        }
        .padding(.horizontal, workspaceMetrics.topColumnsHorizontalPadding)
        .padding(.bottom, workspaceMetrics.topColumnsBottomPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            Color.clear
                .accessibilityElement(children: .ignore)
                .accessibilityIdentifier(AppAccessibilityIDs.workspaceTopColumnsContainer)
        )
    }

    private func columnAccessibilityLabel(for column: WorkspaceTopColumnDescriptor) -> String {
        if let headerTitle = column.headerTitle {
            return "\(viewModel.selectedAgent.bracketedBadge) \(viewModel.selectedTab.title) \(headerTitle)"
        }
        return "\(viewModel.selectedAgent.bracketedBadge) \(viewModel.selectedTab.title) \(column.index + 1)"
    }
}
