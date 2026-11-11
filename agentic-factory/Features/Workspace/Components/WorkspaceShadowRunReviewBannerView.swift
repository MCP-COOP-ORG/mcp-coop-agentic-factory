//
//  WorkspaceShadowRunReviewBannerView.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/Components
//  Неблокирующий интерактивный баннер ревью спекулятивного теневого прогона APFS Copy-on-Write (`ShadowExecutionDelta`) на базе `AppActionBannerCardView` с кнопками `Inspect Diff`, `Discard` и `Apply Changes` (SDD con-runtime-microvm-shadow AC-8 / 100% DRY / SRP / Zero Magic)
//

import SwiftUI

/// Неблокирующий баннер рабочей области для ревью мутаций теневого прогона APFS Copy-on-Write (`AC-8`).
/// Показывает выполненную команду и сводку файловой дельты (`+created / ~modified / -deleted`)
/// и предоставляет действия `Inspect Diff` (открывает `AgentDiffViewerModalView`), `Discard` и `Apply Changes`.
public struct WorkspaceShadowRunReviewBannerView: View {
    public let delta: ShadowExecutionDelta
    public let onInspectDiff: () -> Void
    public let onDiscard: () -> Void
    public let onApply: () -> Void

    @Environment(\.theme) private var theme

    public init(
        delta: ShadowExecutionDelta,
        onInspectDiff: @escaping () -> Void,
        onDiscard: @escaping () -> Void,
        onApply: @escaping () -> Void
    ) {
        self.delta = delta
        self.onInspectDiff = onInspectDiff
        self.onDiscard = onDiscard
        self.onApply = onApply
    }

    private var formattedSubtitle: String {
        let summary = AppStrings.workspaceShadowRunDeltaSummary(
            created: delta.createdCount,
            modified: delta.modifiedCount,
            deleted: delta.deletedCount
        )
        return "\(summary) \(AppSymbols.breadcrumbDotSeparator) \(delta.commandLine)"
    }

    public var body: some View {
        AppActionBannerCardView(
            leadingSymbol: AppSymbols.shadowDryRun,
            accentColor: theme.statusWarning,
            title: AppStrings.workspaceShadowRunBannerTitle,
            subtitle: formattedSubtitle,
            subtitleLineLimit: theme.dimensions.workspace.mcpEscalationBannerMaxLines,
            accessibilityID: AppAccessibilityIDs.workspaceShadowRunBanner
        ) {
            Button(action: onInspectDiff) {
                HStack(spacing: theme.dimensions.tile.chipContentSpacing) {
                    Image(systemName: AppSymbols.shadowInspectDiff)
                        .font(theme.typography.chevron)
                    Text(AppStrings.workspaceShadowRunInspectDiffButton)
                        .font(theme.typography.tileTag)
                }
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier(AppAccessibilityIDs.workspaceShadowRunInspectDiffButton)

            Button(AppStrings.workspaceShadowRunDiscardButton, action: onDiscard)
                .buttonStyle(.bordered)
                .font(theme.typography.tileTag)
                .accessibilityIdentifier(AppAccessibilityIDs.workspaceShadowRunDiscardButton)

            Button(AppStrings.workspaceShadowRunApplyButton, action: onApply)
                .buttonStyle(.borderedProminent)
                .font(theme.typography.tileTag)
                .accessibilityIdentifier(AppAccessibilityIDs.workspaceShadowRunApplyButton)
        }
    }
}
