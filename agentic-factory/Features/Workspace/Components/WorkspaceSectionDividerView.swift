//
//  WorkspaceSectionDividerView.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/Components
//  Горизонтальный разделитель (1pt) между верхней (30%) и нижней (70%) секциями Workspace с центральным бейджем активного агента ([MA] / [SA-1])
//

import SwiftUI

/// Горизонтальный разделитель `1pt` между верхней (`30%`) и нижней (`70%`) секциями `WorkspaceView`,
/// отображающий ровно посередине линии бейдж выбранного агента (`[MA]`, `[SA-1]`, `[SA-2]`),
/// чтобы пользователь всегда видел, какому агенту принадлежит нижняя рабочая область.
public struct WorkspaceSectionDividerView: View {
    public let agentBadge: String

    @Environment(\.theme) private var theme

    public init(agentBadge: String) {
        self.agentBadge = agentBadge
    }

    public var body: some View {
        ZStack {
            AppDivider(.horizontal)
                .accessibilityIdentifier(AppAccessibilityIDs.workspaceSectionDivider)

            Text(agentBadge)
                .font(theme.typography.logActorBadge)
                .foregroundStyle(theme.textSecondary)
                .fixedSize()
                .accessibilityLabel(agentBadge)
                .accessibilityIdentifier(AppAccessibilityIDs.workspaceSectionDividerAgentBadge)
                .padding(.horizontal, theme.dimensions.workspaceSectionDividerBadgeHorizontalPadding)
                .background(theme.surfaceContent)
        }
        .frame(maxWidth: .infinity)
        .frame(height: theme.dimensions.dividerThickness)
    }
}
