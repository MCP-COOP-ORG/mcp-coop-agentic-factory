//
//  PromptAccessoryBarView.swift
//  MCP Coop: Agentic Factory
//  Features/PromptComposer/Components
//  Нижняя панель управления композера промпта агента со слотами расширения слева и справа и круглыми кнопками голоса и отправки (SOLID / Open-Closed / DRY)
//

import SwiftUI

/// Изолированная нижняя панель элементов управления композера промпта (`PromptComposerView`).
/// Спроектирована по принципу Open-Closed (OCP):
/// - `leadingContent`: точка расширения для будущих левых элементов управления (например, кнопка `+`, выбор модели агента).
/// - `trailingContent`: точка расширения для дополнительных правых элементов перед кнопками микрофона и отправки.
/// По умолчанию содержит в правом нижнем углу круглые кнопки голосового ввода (`PromptVoiceButton`) и отправки сообщения (`PromptSendButton`).
public struct PromptAccessoryBarView<LeadingContent: View, TrailingContent: View>: View {
    public let canSend: Bool
    public let voiceRecordingState: VoiceRecordingState
    public let onRequestAddContext: ((PromptContextAttachmentMode) -> Void)?
    public let onVoiceInput: () -> Void
    public let onSend: () -> Void
    private let leadingContent: LeadingContent
    private let trailingContent: TrailingContent

    @Environment(\.theme) private var theme

    public init(
        canSend: Bool,
        voiceRecordingState: VoiceRecordingState = .idle,
        onRequestAddContext: ((PromptContextAttachmentMode) -> Void)? = nil,
        onVoiceInput: @escaping () -> Void,
        onSend: @escaping () -> Void,
        @ViewBuilder leadingContent: () -> LeadingContent = { EmptyView() },
        @ViewBuilder trailingContent: () -> TrailingContent = { EmptyView() }
    ) {
        self.canSend = canSend
        self.voiceRecordingState = voiceRecordingState
        self.onRequestAddContext = onRequestAddContext
        self.onVoiceInput = onVoiceInput
        self.onSend = onSend
        self.leadingContent = leadingContent()
        self.trailingContent = trailingContent()
    }

    public var body: some View {
        HStack(alignment: .bottom, spacing: theme.dimensions.workspacePromptControlsSpacing) {
            PromptAddContextMenuButton(
                onSelectMode: onRequestAddContext
            )

            leadingContent

            Spacer(minLength: .zero)

            trailingContent

            PromptVoiceButton(
                state: voiceRecordingState,
                action: onVoiceInput
            )
            .accessibilityIdentifier(AppAccessibilityIDs.workspacePromptVoiceButton)

            PromptSendButton(
                isEnabled: canSend,
                action: onSend
            )
            .accessibilityIdentifier(AppAccessibilityIDs.workspacePromptSendButton)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.workspacePromptAccessoryBar)
    }
}

/// Кнопка `+` (`Add Context`) для прикрепления файлов и изображений в контекст промпта.
public struct PromptAddContextMenuButton: View {
    public let onSelectMode: ((PromptContextAttachmentMode) -> Void)?

    @Environment(\.theme) private var theme
    @State private var isHovered: Bool = false

    public init(
        onSelectMode: ((PromptContextAttachmentMode) -> Void)? = nil
    ) {
        self.onSelectMode = onSelectMode
    }

    public var body: some View {
        Menu {
            Section(AppStrings.workspacePromptAddContextTooltip) {
                ForEach(PromptContextAttachmentMode.allCases) { mode in
                    Button {
                        onSelectMode?(mode)
                    } label: {
                        Label(mode.title, systemImage: mode.systemImage)
                    }
                    .accessibilityIdentifier(mode.accessibilityID)
                }
            }
        } label: {
            Image(systemName: AppSymbols.promptAddContext)
                .font(theme.typography.promptAddContextIcon)
                .foregroundStyle(isHovered ? theme.textPrimary : theme.textSecondary)
                .frame(
                    width: theme.dimensions.workspacePromptSendButtonSize,
                    height: theme.dimensions.workspacePromptSendButtonSize
                )
                .background(
                    Circle()
                        .fill(isHovered ? theme.surfaceHover : theme.surfaceWindow)
                )
                .overlay(
                    Circle()
                        .strokeBorder(theme.borderSubtle, lineWidth: theme.dimensions.dividerThickness)
                )
                .contentShape(Circle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(AppStrings.workspacePromptAddContextTooltip)
        .accessibilityIdentifier(AppAccessibilityIDs.workspacePromptAddContextMenu)
        .onHover { hovering in
            withAnimation(AppAnimations.microInteraction) {
                isHovered = hovering
            }
        }
    }
}

/// Круглая кнопка голосового ввода по подобию кнопки `Enter` (`PromptSendButton`) в стиле Cursor / ChatGPT:
/// - В покое (`.idle`): круглая плашка `26pt` с иконкой микрофона.
/// - При активной записи (`.recording`): контрастная заливка, анимированная звуковая волна `waveform` и пульсирующее кольцо-индикатор.
/// - При запрете доступа к микрофону (`.failed(.microphonePermissionDenied)`): иконка `mic.slash` и тултип с переходом в Системные настройки macOS по клику.
private struct PromptVoiceButton: View {
    let state: VoiceRecordingState
    let action: () -> Void

    @Environment(\.theme) private var theme
    @State private var isPulseExpanded: Bool = false

    private var symbolName: String {
        if state.isActive {
            return AppSymbols.promptVoiceRecording
        }
        if state.isPermissionDenied {
            return AppSymbols.promptVoicePermissionDenied
        }
        return AppSymbols.promptVoiceInput
    }

    private var tooltipText: String {
        if state.isActive {
            return AppStrings.workspacePromptVoiceStopTooltip
        }
        if state.isPermissionDenied {
            return AppStrings.workspacePromptVoicePermissionDeniedTooltip
        }
        return AppStrings.workspacePromptVoiceTooltip
    }

    var body: some View {
        PromptCircularActionButton(
            symbolName: symbolName,
            tooltip: tooltipText,
            isSymbolVariableColorActive: state.isActive,
            borderColor: state.isPermissionDenied ? theme.borderSubtle : .clear,
            backgroundFill: { isHovered in
                if state.isActive {
                    return isHovered ? theme.textSecondary : theme.textPrimary
                }
                return isHovered ? theme.surfaceHover : .clear
            },
            iconForeground: { isHovered in
                if state.isActive {
                    return theme.surfaceWindow
                }
                return isHovered ? theme.textPrimary : theme.textSecondary
            },
            backgroundDecoration: {
                if state.isActive {
                    Circle()
                        .strokeBorder(
                            theme.textPrimary.opacity(
                                isPulseExpanded
                                    ? AppAnimations.voiceRingMinOpacity
                                    : AppAnimations.voiceRingMaxOpacity
                            ),
                            lineWidth: theme.dimensions.dividerThickness
                        )
                        .frame(
                            width: theme.dimensions.workspacePromptSendButtonSize,
                            height: theme.dimensions.workspacePromptSendButtonSize
                        )
                        .scaleEffect(
                            isPulseExpanded
                                ? AppAnimations.voiceRingExpandedScale
                                : AppAnimations.voiceRingBaseScale
                        )
                        .accessibilityIdentifier(AppAccessibilityIDs.workspacePromptVoiceRecordingIndicator)
                }
            },
            action: action
        )
        .animation(AppAnimations.microInteraction, value: state)
        .onChange(of: state.isActive, initial: true) { _, isActive in
            withAnimation(isActive ? AppAnimations.voicePulse : AppAnimations.microInteraction) {
                isPulseExpanded = isActive
            }
        }
    }
}

/// Круглая кнопка отправки промпта в правом нижнем углу панели управления композера.
private struct PromptSendButton: View {
    let isEnabled: Bool
    let action: () -> Void

    @Environment(\.theme) private var theme

    var body: some View {
        PromptCircularActionButton(
            symbolName: AppSymbols.promptSend,
            tooltip: AppStrings.workspacePromptSendTooltip,
            isEnabled: isEnabled,
            backgroundFill: { isHovered in
                guard isEnabled else {
                    return theme.surfaceHover
                }
                return isHovered ? theme.textSecondary : theme.textPrimary
            },
            iconForeground: { _ in
                isEnabled ? theme.surfaceWindow : theme.textMuted
            },
            action: action
        )
        .animation(AppAnimations.microInteraction, value: isEnabled)
    }
}

/// Унифицированный каркас круглой кнопки действия (`26×26pt`) нижней панели композера (DRY).
private struct PromptCircularActionButton<BackgroundDecoration: View>: View {
    let symbolName: String
    let tooltip: String
    var isEnabled: Bool = true
    var isSymbolVariableColorActive: Bool = false
    var borderColor: Color = .clear
    let backgroundFill: (Bool) -> Color
    let iconForeground: (Bool) -> Color
    let backgroundDecoration: BackgroundDecoration
    let action: () -> Void

    @Environment(\.theme) private var theme
    @State private var isHovered: Bool = false

    init(
        symbolName: String,
        tooltip: String,
        isEnabled: Bool = true,
        isSymbolVariableColorActive: Bool = false,
        borderColor: Color = .clear,
        backgroundFill: @escaping (Bool) -> Color,
        iconForeground: @escaping (Bool) -> Color,
        @ViewBuilder backgroundDecoration: () -> BackgroundDecoration = { EmptyView() },
        action: @escaping () -> Void
    ) {
        self.symbolName = symbolName
        self.tooltip = tooltip
        self.isEnabled = isEnabled
        self.isSymbolVariableColorActive = isSymbolVariableColorActive
        self.borderColor = borderColor
        self.backgroundFill = backgroundFill
        self.iconForeground = iconForeground
        self.backgroundDecoration = backgroundDecoration()
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            ZStack {
                backgroundDecoration

                Image(systemName: symbolName)
                    .font(theme.typography.chevron)
                    .foregroundStyle(iconForeground(isHovered))
                    .symbolEffect(.variableColor.iterative.reversing, isActive: isSymbolVariableColorActive)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(
                        width: theme.dimensions.workspacePromptSendButtonSize,
                        height: theme.dimensions.workspacePromptSendButtonSize
                    )
                    .background(
                        Circle()
                            .fill(backgroundFill(isHovered))
                    )
                    .overlay(
                        Circle()
                            .strokeBorder(borderColor, lineWidth: theme.dimensions.dividerThickness)
                    )
            }
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .help(tooltip)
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
            voiceRecordingState: .idle,
            onVoiceInput: {},
            onSend: {}
        )
        PromptAccessoryBarView(
            canSend: true,
            voiceRecordingState: .recording,
            onVoiceInput: {},
            onSend: {}
        )
        PromptAccessoryBarView(
            canSend: false,
            voiceRecordingState: .failed(.microphonePermissionDenied),
            onVoiceInput: {},
            onSend: {}
        )
    }
    .padding(theme.dimensions.workspacePadding)
    .frame(width: theme.dimensions.sidebarIdealWidth)
    .background(theme.surfaceSidebar)
    .appTheme(theme)
}
