//
//  PromptActiveModeChipView.swift
//  MCP Coop: Agentic Factory
//  Features/PromptComposer/Components
//  Компактный чип активного липкого режима (Sticky Read-Only) в нижней панели PromptAccessoryBarView (AC-5 / Zero Magic / SRP)
//

import SwiftUI

/// Компактный чип активного липкого режима (`Sticky Read-Only`) для слота `leadingContent` в `PromptAccessoryBarView` (`AC-5`).
/// Отображает замочек `AppSymbols.slashModeReadOnlyLock`, метку режима с командой и кнопку `×` для выхода в свободный режим.
public struct PromptActiveModeChipView: View {
    public let mode: SessionStickySlashMode
    public let onDismiss: () -> Void

    @Environment(\.theme) private var theme
    @State private var isDismissHovered: Bool = false

    public init(
        mode: SessionStickySlashMode,
        onDismiss: @escaping () -> Void
    ) {
        self.mode = mode
        self.onDismiss = onDismiss
    }

    public var body: some View {
        let tileMetrics = theme.dimensions.tile

        HStack(spacing: tileMetrics.chipContentSpacing) {
            // Иконка замка Read-Only
            Image(systemName: AppSymbols.slashModeReadOnlyLock)
                .font(theme.typography.chevron)
                .foregroundStyle(theme.accentViolet)

            // Заголовок активного режима (/plan · Read-Only или /grill-me · Read-Only)
            Text(AppStrings.slashStickyModeChipTitle(commandSlug: mode.slug))
                .font(theme.typography.tileTag)
                .foregroundStyle(theme.textPrimary)

            // Кнопка быстрого снятия липкого режима (×)
            Button(action: onDismiss) {
                Image(systemName: AppSymbols.close)
                    .font(theme.typography.chevron)
                    .foregroundStyle(isDismissHovered ? theme.textPrimary : theme.textSecondary)
                    .padding(tileMetrics.codeBadgeVerticalPadding)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(AppStrings.slashStickyModeDismissTooltip)
            .onHover { hovering in
                isDismissHovered = hovering
            }
            .accessibilityIdentifier(AppAccessibilityIDs.workspacePromptStickyModeDismissButton)
        }
        .padding(.horizontal, tileMetrics.chipHorizontalPadding)
        .padding(.vertical, tileMetrics.codeBadgeVerticalPadding)
        .background(theme.accentViolet.opacity(AppAnimations.tileChipFillOpacity))
        .clipShape(RoundedRectangle(cornerRadius: tileMetrics.chipCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: tileMetrics.chipCornerRadius, style: .continuous)
                .strokeBorder(
                    theme.accentViolet.opacity(AppAnimations.tileChipBorderOpacity),
                    lineWidth: theme.dimensions.dividerThickness
                )
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.workspacePromptStickyModeChip)
    }
}
