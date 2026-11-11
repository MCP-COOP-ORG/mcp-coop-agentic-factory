//
//  AgentOutputProcessAccordionRowView.swift
//  MCP Coop: Agentic Factory
//  Features/AgentOutput/Views
//  Интерактивная строка-аккордеон шага/процесса хода агента с визуальной картой, статусом и контекстным меню (AC-4, AC-5, AC-6 / SRP / Zero Magic)
//

import Foundation
import SwiftUI

/// Интерактивная строка процесса или инструмента внутри хода агента (`AC-4`, `AC-5`, `AC-6`).
/// В свёрнутом виде занимает ровно одну компактную строку (`26pt`), а по клику плавно раскрывает детальный вывод.
public struct AgentOutputProcessAccordionRowView: View {
    public let step: ConversationAgentStepItem
    public let isExpanded: Bool
    public let onToggle: () -> Void
    public let onRevealInFinder: ((String) -> Void)?
    public let onCopyPath: ((String) -> Void)?
    public let onOpenLiveBrowser: (() -> Void)?

    @Environment(\.theme) private var theme
    @State private var isHovered = false
    @State private var isSpinning = false

    public init(
        step: ConversationAgentStepItem,
        isExpanded: Bool,
        onToggle: @escaping () -> Void,
        onRevealInFinder: ((String) -> Void)? = nil,
        onCopyPath: ((String) -> Void)? = nil,
        onOpenLiveBrowser: (() -> Void)? = nil
    ) {
        self.step = step
        self.isExpanded = isExpanded
        self.onToggle = onToggle
        self.onRevealInFinder = onRevealInFinder
        self.onCopyPath = onCopyPath
        self.onOpenLiveBrowser = onOpenLiveBrowser
    }

    public var body: some View {
        let workspace = theme.dimensions.workspace
        VStack(alignment: .leading, spacing: workspace.outputStepRowVerticalSpacing) {
            HStack(alignment: .center, spacing: workspace.outputStepTrailingMetricsSpacing) {
                headerButton(workspace: workspace)

                if step.representsBrowserActivity, let onOpenLiveBrowser {
                    openLiveBrowserActionButton(action: onOpenLiveBrowser)
                }
            }

            if isExpanded, let detail = step.detailContent?.trimmedNonEmpty {
                expandedDetailContainer(detail: detail, workspace: workspace)
            }
        }
        .inspectorFileRowContextMenu(
            filePath: step.filePath,
            onRevealInFinder: onRevealInFinder,
            onCopyPath: onCopyPath
        )
    }

    @ViewBuilder
    private func openLiveBrowserActionButton(action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: theme.dimensions.tile.chipContentSpacing) {
                Image(systemName: AppSymbols.browserOpenLive)
                    .font(theme.typography.chevron)
                Text(AppStrings.workspaceOpenLiveBrowserButton)
                    .font(theme.typography.tileTag)
            }
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .help(AppStrings.workspaceOpenLiveBrowserTooltip)
        .accessibilityIdentifier(AppAccessibilityIDs.workspaceOutputStepOpenBrowserButton(id: step.id.uuidString))
    }

    // MARK: - Header Button

    @ViewBuilder
    private func headerButton(workspace: ThemeDimensions.Workspace) -> some View {
        let descriptor = AgentProcessVisualMap.descriptor(for: step.kind)

        Button(action: onToggle) {
            HStack(alignment: .center, spacing: workspace.outputStepRowHorizontalPadding) {
                leadingIconSlot(descriptor: descriptor, workspace: workspace)

                titleAndTargetSlot(workspace: workspace)

                Spacer(minLength: 0)

                trailingMetricsAndStatusSlot(descriptor: descriptor, workspace: workspace)
            }
            .frame(height: workspace.outputStepRowHeight)
            .padding(.horizontal, workspace.outputStepRowHorizontalPadding)
            .background(
                RoundedRectangle(
                    cornerRadius: workspace.outputStepBodyCornerRadius,
                    style: .continuous
                )
                .fill(isHovered ? theme.surfaceHover : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityIdentifier(AppAccessibilityIDs.workspaceOutputStepRow(id: step.id.uuidString))
    }

    // MARK: - Subviews

    @ViewBuilder
    private func leadingIconSlot(
        descriptor: AgentProcessVisualDescriptor,
        workspace: ThemeDimensions.Workspace
    ) -> some View {
        Image(systemName: descriptor.leadingSymbol)
            .font(theme.typography.sectionHeader)
            .foregroundStyle(descriptor.resolveAccentColor(theme))
            .frame(width: workspace.outputStepIconSlotWidth, alignment: .center)
    }

    @ViewBuilder
    private func titleAndTargetSlot(workspace: ThemeDimensions.Workspace) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: workspace.outputStepTitleTargetSpacing) {
            Text(AgentProcessVisualMap.localizedTitle(for: step))
                .font(theme.typography.sectionHeader)
                .foregroundStyle(theme.textSecondary)

            if let target = step.targetLabel?.trimmedNonEmpty {
                Text(target)
                    .font(theme.typography.logActorBadge)
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
    }

    @ViewBuilder
    private func trailingMetricsAndStatusSlot(
        descriptor: AgentProcessVisualDescriptor,
        workspace: ThemeDimensions.Workspace
    ) -> some View {
        HStack(alignment: .center, spacing: workspace.outputStepTrailingMetricsSpacing) {
            if let diffStat = step.diffStat, diffStat.addedLines > 0 || diffStat.deletedLines > 0 {
                AgentDiffLineStatsPairView(item: diffStat)
            }

            trailingActivityIcon(descriptor: descriptor)

            if let durationMs = step.durationMilliseconds {
                Text(AppRelativeTimeFormatter.formatDuration(milliseconds: durationMs))
                    .font(theme.typography.sidebarRelativeTime)
                    .foregroundStyle(theme.textMuted)
            }

            Image(systemName: isExpanded ? AppSymbols.chevronDown : AppSymbols.chevronRight)
                .font(theme.typography.outputStepChevron)
                .foregroundStyle(theme.textMuted)
        }
    }

    @ViewBuilder
    private func trailingActivityIcon(descriptor: AgentProcessVisualDescriptor) -> some View {
        switch step.status {
        case .failed:
            Image(systemName: AppSymbols.logError)
                .font(theme.typography.chevron)
                .foregroundStyle(theme.statusError)
        case .running:
            Image(systemName: descriptor.activitySymbol)
                .font(theme.typography.chevron)
                .foregroundStyle(statusColor(for: .running))
                .rotationEffect(.degrees(isSpinning ? AppAnimations.tileActivityFullRotationDegrees : 0))
                .animation(AppAnimations.tileActivityOrbitAnimation, value: isSpinning)
                .onAppear {
                    isSpinning = true
                }
                .onDisappear {
                    isSpinning = false
                }
        case .succeeded, .warning:
            Image(systemName: descriptor.activitySymbol)
                .font(theme.typography.chevron)
                .foregroundStyle(statusColor(for: step.status))
        }
    }

    @ViewBuilder
    private func expandedDetailContainer(
        detail: String,
        workspace: ThemeDimensions.Workspace
    ) -> some View {
        ScrollView(.vertical) {
            Text(detail)
                .font(theme.typography.logActorBadge)
                .foregroundStyle(theme.textPrimary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(workspace.outputStepBodyPadding)
                .accessibilityIdentifier(AppAccessibilityIDs.workspaceOutputStepBody(id: step.id.uuidString))
        }
        .frame(maxHeight: workspace.outputStepBodyMaxHeight)
        .background(
            RoundedRectangle(
                cornerRadius: workspace.outputStepBodyCornerRadius,
                style: .continuous
            )
            .fill(theme.surfaceSidebar)
        )
        .overlay(
            RoundedRectangle(
                cornerRadius: workspace.outputStepBodyCornerRadius,
                style: .continuous
            )
            .strokeBorder(theme.borderSubtle, lineWidth: theme.dimensions.dividerThickness)
        )
        .transition(.opacity.combined(with: .move(edge: .top)))
    }

    // MARK: - Private Helpers

    private func statusColor(for status: ConversationStepExecutionStatus) -> Color {
        switch status {
        case .running:
            return theme.statusInfo
        case .succeeded:
            return theme.textMuted
        case .warning:
            return theme.statusWarning
        case .failed:
            return theme.statusError
        }
    }
}
