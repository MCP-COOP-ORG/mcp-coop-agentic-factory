//
//  PromptPermissionModeSelectorView.swift
//  MCP Coop: Agentic Factory
//  Features/PromptComposer/Components
//  Компактная кнопка-пилюля и всплывающий поповер выбора локального режима разрешений терминала (Request Review, Default, Auto, Turbo) в нижней панели PromptAccessoryBarView (SDD con-runtime-local-permissions AC-1, AC-8 / 100% DRY / Zero Magic)
//

import SwiftUI

// MARK: - Презентационные атрибуты AgentLocalPermissionMode

extension AgentLocalPermissionMode {
    /// Системная иконка SF Symbols из централизованного реестра `AppSymbols` (`Zero Magic Strings`).
    public var uiSymbolName: String {
        switch self {
        case .requestReview:
            return AppSymbols.permissionModeRequestReview
        case .defaultMode:
            return AppSymbols.permissionModeDefault
        case .autoApprove:
            return AppSymbols.permissionModeAuto
        case .turbo:
            return AppSymbols.permissionModeTurbo
        }
    }

    /// Семантический цвет акцента активного режима в пилюле композера (`Zero Hardcoded Colors`).
    func accentColor(in theme: any ThemePalette) -> Color {
        switch self {
        case .requestReview:
            return theme.accentViolet
        case .defaultMode:
            return theme.textSecondary
        case .autoApprove:
            return theme.accentTeal
        case .turbo:
            return theme.statusWarning
        }
    }
}

// MARK: - Компактная пилюля-селектор режима разрешений (AC-1, AC-8)

/// Компактный переключатель локального режима разрешений терминала для слота `trailingContent` в `PromptAccessoryBarView`.
/// Переиспользует `AppPopoverHeaderView`, `AppPopoverOptionRowView` и `.appActionPopover` из `Core/Components` (`100% DRY`).
public struct PromptPermissionModeSelectorView: View {
    public let selectedMode: AgentLocalPermissionMode
    public let onSelectMode: (AgentLocalPermissionMode) -> Void

    @Environment(\.theme) private var theme
    @State private var isPopoverPresented: Bool = false
    @State private var isHovered: Bool = false

    public init(
        selectedMode: AgentLocalPermissionMode,
        onSelectMode: @escaping (AgentLocalPermissionMode) -> Void
    ) {
        self.selectedMode = selectedMode
        self.onSelectMode = onSelectMode
    }

    private var isElevatedTintMode: Bool {
        selectedMode != .defaultMode
    }

    public var body: some View {
        let workspaceMetrics = theme.dimensions.workspace
        let tileMetrics = theme.dimensions.tile
        let modeAccent = selectedMode.accentColor(in: theme)
        let pillShape = RoundedRectangle(
            cornerRadius: tileMetrics.chipCornerRadius,
            style: .continuous
        )

        Button {
            isPopoverPresented.toggle()
        } label: {
            HStack(spacing: workspaceMetrics.checkoutPillItemSpacing) {
                Image(systemName: selectedMode.uiSymbolName)
                    .font(theme.typography.chevron)
                    .foregroundStyle(
                        isElevatedTintMode
                            ? modeAccent
                            : ((isHovered || isPopoverPresented) ? theme.textPrimary : theme.textSecondary)
                    )
                    .accessibilityHidden(true)

                Text(AppStrings.promptPermissionPillBadge(for: selectedMode))
                    .font(theme.typography.tileTag)
                    .foregroundStyle(
                        (isHovered || isPopoverPresented || isElevatedTintMode)
                            ? theme.textPrimary
                            : theme.textSecondary
                    )
                    .lineLimit(1)

                Image(systemName: AppSymbols.chevronDown)
                    .font(theme.typography.tileStatusGlyph)
                    .foregroundStyle(theme.textMuted)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, workspaceMetrics.checkoutPillHorizontalPadding)
            .padding(.vertical, workspaceMetrics.checkoutPillVerticalPadding)
            .background(
                pillShape.fill(pillBackgroundColor(modeAccent: modeAccent))
            )
            .overlay(
                pillShape.strokeBorder(
                    pillBorderColor(modeAccent: modeAccent),
                    lineWidth: theme.dimensions.dividerThickness
                )
            )
            .contentShape(pillShape)
        }
        .buttonStyle(.plain)
        .help(AppStrings.promptPermissionsSelectorTooltip)
        .onHover { hovering in
            withAnimation(AppAnimations.microInteraction) {
                isHovered = hovering
            }
        }
        .accessibilityIdentifier(AppAccessibilityIDs.promptPermissionModeButton)
        .appActionPopover(
            isPresented: $isPopoverPresented,
            arrowEdge: .top,
            accessibilityID: AppAccessibilityIDs.promptPermissionModePopover
        ) {
            VStack(alignment: .leading, spacing: workspaceMetrics.checkoutPopoverSectionSpacing) {
                AppPopoverHeaderView(
                    systemImage: AppSymbols.permissionModeDefault,
                    title: AppStrings.promptPermissionsPopoverTitle,
                    accessibilityID: AppAccessibilityIDs.promptPermissionModeHeader
                )

                AppDivider(.horizontal)

                ForEach(AgentLocalPermissionMode.allCases) { mode in
                    AppPopoverOptionRowView(
                        systemImage: mode.uiSymbolName,
                        title: AppStrings.promptPermissionTitle(for: mode),
                        subtitle: AppStrings.promptPermissionDescription(for: mode),
                        isSelected: mode == selectedMode,
                        accessibilityID: AppAccessibilityIDs.promptPermissionModeOption(mode: mode)
                    ) {
                        isPopoverPresented = false
                        onSelectMode(mode)
                    }
                }
            }
        }
    }

    private func pillBackgroundColor(modeAccent: Color) -> Color {
        if isElevatedTintMode {
            let opacity = (isHovered || isPopoverPresented)
                ? AppAnimations.tileChipHoverFillOpacity
                : AppAnimations.tileChipFillOpacity
            return modeAccent.opacity(opacity)
        }
        return (isHovered || isPopoverPresented) ? theme.surfaceHover : .clear
    }

    private func pillBorderColor(modeAccent: Color) -> Color {
        if isElevatedTintMode {
            let opacity = (isHovered || isPopoverPresented)
                ? AppAnimations.tileChipHoverBorderOpacity
                : AppAnimations.tileChipBorderOpacity
            return modeAccent.opacity(opacity)
        }
        return (isHovered || isPopoverPresented) ? theme.borderSubtle : .clear
    }
}
