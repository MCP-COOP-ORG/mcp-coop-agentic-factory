//
//  AgentOutputConfirmUndoModalView.swift
//  MCP Coop: Agentic Factory
//  Features/AgentOutput/Views
//  Модальное окно подтверждения отката диалога к чекпоинту с опциональным откатом изменённых файлов (AC-3 / Zero Magic / SRP)
//

import SwiftUI

/// Модальное окно подтверждения отката диалога к выбранному чекпоинту (AC-3).
/// Позволяет пользователю подтвердить сброс истории сообщений и опционально откатить изменения в кодовой базе.
public struct AgentOutputConfirmUndoModalView: View {
    public let state: ConversationUndoConfirmationState
    public let onToggleRevertFiles: (Bool) -> Void
    public let onCancel: () -> Void
    public let onConfirm: () -> Void

    @Environment(\.theme) private var theme
    @State private var isCloseHovered: Bool = false
    @State private var isCancelHovered: Bool = false
    @State private var isConfirmHovered: Bool = false

    public init(
        state: ConversationUndoConfirmationState,
        onToggleRevertFiles: @escaping (Bool) -> Void,
        onCancel: @escaping () -> Void,
        onConfirm: @escaping () -> Void
    ) {
        self.state = state
        self.onToggleRevertFiles = onToggleRevertFiles
        self.onCancel = onCancel
        self.onConfirm = onConfirm
    }

    public var body: some View {
        let dimensions = theme.dimensions

        VStack(alignment: .leading, spacing: dimensions.workspace.outputUndoModalSectionSpacing) {
            headerRow(dimensions: dimensions)
            subtitleRow(dimensions: dimensions)
            revertFilesCheckboxRow(dimensions: dimensions)
            actionButtonsRow(dimensions: dimensions)
        }
        .padding(dimensions.workspace.outputUndoModalPadding)
        .frame(width: dimensions.workspace.outputUndoModalWidth)
        .background(
            RoundedRectangle(
                cornerRadius: dimensions.workspace.outputUndoModalCornerRadius,
                style: .continuous
            )
            .fill(theme.surfaceSidebar)
        )
        .overlay(
            RoundedRectangle(
                cornerRadius: dimensions.workspace.outputUndoModalCornerRadius,
                style: .continuous
            )
            .strokeBorder(theme.borderSubtle, lineWidth: dimensions.dividerThickness)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.workspaceOutputUndoModal)
    }

    // MARK: - Subviews

    @ViewBuilder
    private func headerRow(dimensions: ThemeDimensions) -> some View {
        HStack(alignment: .center) {
            Text(AppStrings.workspaceOutputUndoModalTitle)
                .font(theme.typography.windowTitle)
                .foregroundStyle(theme.textPrimary)

            Spacer()

            Button(action: onCancel) {
                Image(systemName: AppSymbols.close)
                    .font(theme.typography.chevron)
                    .foregroundStyle(isCloseHovered ? theme.textPrimary : theme.textSecondary)
                    .frame(
                        width: dimensions.workspace.outputUndoCheckboxSize,
                        height: dimensions.workspace.outputUndoCheckboxSize
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(AppAccessibilityIDs.workspaceOutputUndoModalCloseButton)
            .onHover { hovering in
                withAnimation(AppAnimations.hoverTransition) {
                    isCloseHovered = hovering
                }
            }
        }
    }

    @ViewBuilder
    private func subtitleRow(dimensions: ThemeDimensions) -> some View {
        Text(
            state.hasFileChangesFromTurnOnward
                ? AppStrings.workspaceOutputUndoWithCodeChangesSubtitle
                : AppStrings.workspaceOutputUndoNoCodeChangesSubtitle
        )
        .font(theme.typography.logMessage)
        .foregroundStyle(theme.textSecondary)
        .lineSpacing(dimensions.workspace.outputLineSpacing)
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func revertFilesCheckboxRow(dimensions: ThemeDimensions) -> some View {
        Button(action: {
            onToggleRevertFiles(!state.revertFileChanges)
        }) {
            HStack(spacing: dimensions.workspace.topColumnHeaderIconSpacing) {
                ZStack {
                    RoundedRectangle(
                        cornerRadius: dimensions.workspace.outputUndoCheckboxCornerRadius,
                        style: .continuous
                    )
                    .fill(state.revertFileChanges ? theme.accentTeal : theme.surfaceContent)
                    .frame(
                        width: dimensions.workspace.outputUndoCheckboxSize,
                        height: dimensions.workspace.outputUndoCheckboxSize
                    )
                    .overlay(
                        RoundedRectangle(
                            cornerRadius: dimensions.workspace.outputUndoCheckboxCornerRadius,
                            style: .continuous
                        )
                        .strokeBorder(
                            state.revertFileChanges ? theme.accentTeal : theme.borderSubtle,
                            lineWidth: dimensions.dividerThickness
                        )
                    )

                    if state.revertFileChanges {
                        Image(systemName: AppSymbols.checkmark)
                            .font(theme.typography.chevron.weight(.bold))
                            .foregroundStyle(theme.surfaceWindow)
                    }
                }

                Text(AppStrings.workspaceOutputUndoRevertFilesCheckbox)
                    .font(theme.typography.body)
                    .foregroundStyle(theme.textPrimary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!state.hasFileChangesFromTurnOnward)
        .opacity(state.hasFileChangesFromTurnOnward ? 1.0 : AppAnimations.tilePinLockedGrayOpacity)
        .accessibilityIdentifier(AppAccessibilityIDs.workspaceOutputUndoModalRevertCheckbox)
    }

    @ViewBuilder
    private func actionButtonsRow(dimensions: ThemeDimensions) -> some View {
        HStack(spacing: dimensions.workspace.outputUndoModalSectionSpacing) {
            Spacer()

            Button(action: onCancel) {
                Text(AppStrings.workspaceOutputUndoCancelButton)
                    .font(theme.typography.body)
                    .foregroundStyle(isCancelHovered ? theme.textPrimary : theme.textSecondary)
                    .padding(.horizontal, dimensions.workspace.outputUndoModalButtonHorizontalPadding)
                    .padding(.vertical, dimensions.workspace.outputUndoModalButtonVerticalPadding)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction)
            .accessibilityIdentifier(AppAccessibilityIDs.workspaceOutputUndoModalCancelButton)
            .onHover { hovering in
                withAnimation(AppAnimations.hoverTransition) {
                    isCancelHovered = hovering
                }
            }

            Button(action: onConfirm) {
                HStack(spacing: dimensions.prompt.attachmentChipItemSpacing) {
                    Text(AppStrings.workspaceOutputUndoConfirmButton)
                        .font(theme.typography.body.weight(.medium))
                    Image(systemName: AppSymbols.chatConfirmReturn)
                        .font(theme.typography.chevron)
                }
                .foregroundStyle(theme.surfaceWindow)
                .padding(.horizontal, dimensions.workspace.outputUndoModalButtonHorizontalPadding)
                .padding(.vertical, dimensions.workspace.outputUndoModalButtonVerticalPadding)
                .background(
                    RoundedRectangle(
                        cornerRadius: dimensions.workspace.outputUndoModalButtonCornerRadius,
                        style: .continuous
                    )
                    .fill(isConfirmHovered ? theme.textSecondary : theme.textPrimary)
                )
                .contentShape(
                    RoundedRectangle(
                        cornerRadius: dimensions.workspace.outputUndoModalButtonCornerRadius,
                        style: .continuous
                    )
                )
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.defaultAction)
            .accessibilityIdentifier(AppAccessibilityIDs.workspaceOutputUndoModalConfirmButton)
            .onHover { hovering in
                withAnimation(AppAnimations.hoverTransition) {
                    isConfirmHovered = hovering
                }
            }
        }
    }
}
