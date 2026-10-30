//
//  PromptAccessoryBarView.swift
//  MCP Coop: Agentic Factory
//  Features/PromptComposer/Components
//  Нижняя панель управления композера промпта агента со слотами расширения слева и справа (SOLID / Open-Closed / DRY)
//

import SwiftUI

/// Изолированная нижняя панель элементов управления композера промпта (`PromptComposerView`).
/// Спроектирована по принципу Open-Closed (OCP):
/// - `leadingContent`: точка расширения для будущих левых элементов управления (например, кнопка `+`, выбор модели агента).
/// - `trailingContent`: точка расширения для дополнительных правых элементов перед кнопками микрофона и отправки.
/// По умолчанию содержит в правом нижнем углу кнопки голосового ввода (микрофон) и отправки сообщения.
public struct PromptAccessoryBarView<LeadingContent: View, TrailingContent: View>: View {
    public let canSend: Bool
    public let onVoiceInput: () -> Void
    public let onSend: () -> Void
    private let leadingContent: LeadingContent
    private let trailingContent: TrailingContent

    @Environment(\.theme) private var theme

    public init(
        canSend: Bool,
        onVoiceInput: @escaping () -> Void,
        onSend: @escaping () -> Void,
        @ViewBuilder leadingContent: () -> LeadingContent = { EmptyView() },
        @ViewBuilder trailingContent: () -> TrailingContent = { EmptyView() }
    ) {
        self.canSend = canSend
        self.onVoiceInput = onVoiceInput
        self.onSend = onSend
        self.leadingContent = leadingContent()
        self.trailingContent = trailingContent()
    }

    public var body: some View {
        HStack(alignment: .bottom, spacing: theme.dimensions.workspacePromptControlsSpacing) {
            leadingContent

            Spacer(minLength: 0)

            trailingContent

            AppIconButton(
                systemImage: AppSymbols.promptVoiceInput,
                tooltip: AppStrings.workspacePromptVoiceTooltip,
                variant: .minimal,
                controlSize: .regular,
                imageScale: .medium,
                action: onVoiceInput
            )
            .accessibilityIdentifier(AppAccessibilityIDs.workspacePromptVoiceButton)

            PromptSendButton(
                isEnabled: canSend,
                action: onSend
            )
            .accessibilityIdentifier(AppAccessibilityIDs.workspacePromptSendButton)
        }
    }
}

/// Круглая кнопка отправки промпта в правом нижнем углу панели управления композера.
/// Реактивно переключается из приглушённого неактивного состояния в контрастное активное, когда в поле есть текст.
private struct PromptSendButton: View {
    let isEnabled: Bool
    let action: () -> Void

    @Environment(\.theme) private var theme
    @State private var isHovered: Bool = false

    private var backgroundFillColor: Color {
        guard isEnabled else {
            return theme.surfaceHover
        }
        return isHovered ? theme.textSecondary : theme.textPrimary
    }

    private var iconForegroundColor: Color {
        isEnabled ? theme.surfaceWindow : theme.textMuted
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: AppSymbols.promptSend)
                .font(theme.typography.chevron)
                .foregroundStyle(iconForegroundColor)
                .frame(
                    width: theme.dimensions.workspacePromptSendButtonSize,
                    height: theme.dimensions.workspacePromptSendButtonSize
                )
                .background(
                    Circle()
                        .fill(backgroundFillColor)
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .help(AppStrings.workspacePromptSendTooltip)
        .animation(AppAnimations.microInteraction, value: isEnabled)
        .onHover { hovering in
            withAnimation(AppAnimations.microInteraction) {
                isHovered = hovering
            }
        }
    }
}

#Preview {
    let theme = WarmGraphiteTheme()
    return VStack(spacing: theme.dimensions.workspaceHeaderBottomSpacing) {
        PromptAccessoryBarView(
            canSend: false,
            onVoiceInput: {},
            onSend: {}
        )
        PromptAccessoryBarView(
            canSend: true,
            onVoiceInput: {},
            onSend: {}
        )
    }
    .padding(theme.dimensions.workspacePadding)
    .frame(width: 400)
    .background(theme.surfaceSidebar)
    .appTheme(theme)
}
