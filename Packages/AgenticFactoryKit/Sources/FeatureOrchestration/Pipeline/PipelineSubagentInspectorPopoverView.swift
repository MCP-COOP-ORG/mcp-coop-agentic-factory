// ABOUTME: FeatureOrchestration/Pipeline/PipelineSubagentInspectorPopoverView.swift
// ROLE: Компактный поповер-инспектор субагента с брифом, файлами, декларативными правами роли, .context/ и тёплой памятью.
// BOUNDARIES: Чистое SwiftUI-представление внутри DSPopoverContainer без прямых вызовов Engine*.
// CONTEXT: Вызывается по клику на ячейку субагента в PipelineSubagentsGridView.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Поповер-инспектор рабочего контекста, прав роли и жизненного цикла субагента.
struct PipelineSubagentInspectorPopoverView: View {
    private enum Tokens {
        static let maxFilesVisible: Int = 5
        static let listSeparator = HarnessTokens.commaSeparator
    }

    @Environment(OrchestrationStore.self) private var orchestrationStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    let entry: PipelineSubagentGridEntry

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    var body: some View {
        DSPopoverContainer(
            width: DSControlMetrics.popoverInspectorWidth,
            spacing: DSSpacing.sm,
            surface: .nativeGlass
        ) {
            headerSection
            briefSection
            if !entry.workingContext.touchedFiles.isEmpty {
                filesSection
            }
            if let roleSpec = entry.roleSpec {
                permissionsSection(roleSpec: roleSpec)
            }
            contextAndMemorySection
            if showsActionsFooter {
                DSDivider()
                actionsFooter
            }
        }
        .accessibilityIdentifier(
            AppAccessibilityIDs.Orchestration.pipelineSubagentInspectorPopover(entry.actorTag.code)
        )
    }

    private var canDismissHiredAgent: Bool {
        !entry.actorTag.isDefaultRoot && orchestrationStore.hiredAgentsByID[entry.actorTag] != nil
    }

    private var showsActionsFooter: Bool {
        entry.lifecycleState == .working
            || entry.lifecycleState == .standby
            || entry.lifecycleState == .stopped
            || canDismissHiredAgent
    }

    private var headerSection: some View {
        DSPopoverHeader(
            systemImage: AppSymbols.telemetryAgents,
            title: entry.displayName,
            tone: entry.lifecycleState.pipelineStatusTone
        ) {
            DSBadge(
                text: entry.actorTag.displayLabel,
                tone: entry.lifecycleState == .working ? .accent : .neutral,
                isMonospaced: true
            )
            DSBadge(
                text: AppStrings.subagentStateTitle(entry.lifecycleState, manager: languageManager),
                tone: entry.lifecycleState.pipelineStatusTone
            )
        }
    }

    private var briefSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            Text(AppStrings.Orchestration.subagentBriefTitle(manager: languageManager))
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textSecondary)

            Text(
                entry.workingContext.activeBrief
                    ?? AppStrings.Orchestration.subagentNoBrief(manager: languageManager)
            )
            .font(DSTypography.caption)
            .foregroundStyle(
                entry.workingContext.activeBrief == nil ? theme.textMuted : theme.textPrimary
            )
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var filesSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            ForEach(entry.workingContext.touchedFiles.prefix(Tokens.maxFilesVisible)) { file in
                HStack(spacing: DSSpacing.xs) {
                    DSBadge(
                        text: file.wasModified
                            ? AppStrings.Orchestration.subagentModifiedTag(manager: languageManager)
                            : AppStrings.Orchestration.subagentReadTag(manager: languageManager),
                        tone: file.wasModified ? .warning : .info
                    )
                    Text(file.relativePath)
                        .font(DSTypography.monoMicro)
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
        }
    }

    private func permissionsSection(roleSpec: SystemHarnessAgentRoleSpec) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            Text(AppStrings.Orchestration.pipelineSubagentPermissionsTitle(manager: languageManager))
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textSecondary)

            HStack(spacing: DSSpacing.xs) {
                DSChip(
                    text: roleSpec.filesystemWriteAllowed
                        ? AppStrings.Orchestration.pipelineSubagentWriteAllowed(manager: languageManager)
                        : AppStrings.Orchestration.pipelineSubagentReadOnly(manager: languageManager),
                    systemImage: roleSpec.filesystemWriteAllowed ? AppSymbols.pencil : AppSymbols.readOnly,
                    tone: roleSpec.filesystemWriteAllowed ? .warning : .neutral
                )

                DSChip(
                    text: mcpPolicyLabel(for: roleSpec.mcpAccessPolicy),
                    systemImage: AppSymbols.serverRack,
                    tone: roleSpec.mcpAccessPolicy.allowsMCPAccess ? .info : .neutral
                )
            }

            if !roleSpec.allowedToolKinds.isEmpty {
                Text(roleSpec.allowedToolKinds.map(\.rawValue).joined(separator: Tokens.listSeparator))
                    .font(DSTypography.monoMicro)
                    .foregroundStyle(theme.textMuted)
                    .lineLimit(2)
            }
        }
    }

    private var contextAndMemorySection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            let scopedNodes = entry.workingContext.queriedNodeIDs.isEmpty
                ? entry.workingContext.recommendedNodeIDs
                : entry.workingContext.queriedNodeIDs
            if !scopedNodes.isEmpty {
                HStack(spacing: DSSpacing.xs) {
                    Image(systemName: AppSymbols.contextGraph)
                        .font(DSTypography.microBadge)
                        .foregroundStyle(theme.textSecondary)
                    Text(scopedNodes.joined(separator: Tokens.listSeparator))
                        .font(DSTypography.monoMicro)
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }

            HStack(spacing: DSSpacing.xs) {
                Image(systemName: AppSymbols.memoryChip)
                    .font(DSTypography.microBadge)
                    .foregroundStyle(theme.textSecondary)
                Text(AppStrings.Orchestration.pipelineSubagentWarmMemoryTitle(manager: languageManager))
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textSecondary)
                Spacer(minLength: DSSpacing.xs)
                Text(warmMemoryLabel)
                    .font(DSTypography.monoMicro)
                    .foregroundStyle(theme.textPrimary)
            }
        }
    }

    private var actionsFooter: some View {
        HStack(spacing: DSSpacing.md) {
            Spacer(minLength: .zero)
            lifecycleActionButton
            if canDismissHiredAgent {
                dismissHiredAgentButton
            }
        }
    }

    @ViewBuilder
    private var lifecycleActionButton: some View {
        if entry.lifecycleState == .working {
            Button {
                Task {
                    await orchestrationStore.setSubagentOverride(.stopped, for: entry.actorTag)
                }
            } label: {
                DSButtonLabel(
                    AppStrings.Orchestration.subagentStopButton(manager: languageManager),
                    leadingSymbol: AppSymbols.stop
                )
            }
            .buttonStyle(.ds(.pill(tone: .danger, size: .m)))
            .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.subagentStopButton)
        } else if entry.lifecycleState == .standby || entry.lifecycleState == .stopped {
            Button {
                Task {
                    await orchestrationStore.setSubagentOverride(.sleeping, for: entry.actorTag)
                }
            } label: {
                DSButtonLabel(
                    AppStrings.Orchestration.subagentSleepResetButton(manager: languageManager),
                    leadingSymbol: AppSymbols.memoryChip
                )
            }
            .buttonStyle(.ds(.pill(tone: .neutral, size: .m)))
            .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.subagentSleepButton)
        }
    }

    private var dismissHiredAgentButton: some View {
        Button {
            Task {
                await orchestrationStore.dismissAgent(entry.actorTag)
            }
        } label: {
            DSButtonLabel(
                AppStrings.SquadHandoffs.pipelineDismissAction(manager: languageManager),
                leadingSymbol: AppSymbols.dismissAgent
            )
        }
        .buttonStyle(.ds(.pill(
            tone: .danger,
            size: .m,
            behavior: DSButtonBehavior(
                tooltip: AppStrings.SquadHandoffs.pipelineDismissTooltip(manager: languageManager)
            )
        )))
        .accessibilityIdentifier(
            AppAccessibilityIDs.Orchestration.pipelineAgentDismissButton(entry.actorTag.code)
        )
    }

    private var warmMemoryLabel: String {
        let tokens = entry.workingContext.estimatedWindowTokens
        guard tokens > 0 else {
            return AppStrings.Orchestration.pipelineSubagentWarmMemoryEmpty(manager: languageManager)
        }
        return AppStrings.Orchestration.contextTokens(tokens, manager: languageManager)
    }

    private func mcpPolicyLabel(for policy: SubagentMCPAccessPolicy) -> String {
        switch policy {
        case .inherited:
            AppStrings.Orchestration.pipelineSubagentMCPInherited(manager: languageManager)
        case .readOnly:
            AppStrings.Orchestration.pipelineSubagentMCPReadOnly(manager: languageManager)
        case .none:
            AppStrings.Orchestration.pipelineSubagentMCPDisabled(manager: languageManager)
        }
    }
}

extension SubagentLifecycleState {
    /// Единый семантический тон жизненного цикла субагента для сетки и инспектора Pipeline.
    var pipelineStatusTone: DSTone {
        switch self {
        case .working:
            .accent
        case .standby:
            .success
        case .stopped:
            .warning
        case .sleeping:
            .neutral
        }
    }
}
