//
//  PromptAccessoryBarView.swift
//  MCP Coop: Agentic Factory
//  Features/PromptComposer/Components
//  Нижняя панель управления композера промпта агента со слотами расширения слева и справа и круглыми кнопками голоса и отправки (SOLID / Open-Closed / DRY)
//

import SwiftUI

// MARK: - PromptContextAttachmentMode + UI Presentation

/// Визуальные и локализованные атрибуты режимов прикрепления контекста (`+ Add Context`) внутри модуля `Features/PromptComposer` (без кросс-фичевой связности с `Features/AgentArtifacts`).
extension PromptContextAttachmentMode {
    /// Локализованный заголовок пункта меню (`Files` / `Images` / `Connectors`).
    @MainActor
    public var title: String {
        switch self {
        case .files:
            return AppStrings.workspacePromptAddContextFilesTitle
        case .images:
            return AppStrings.workspacePromptAddContextImagesTitle
        case .connectors:
            return AppStrings.workspacePromptAddContextConnectorsTitle
        }
    }

    /// Системная иконка SF Symbols для пункта меню.
    public var systemImage: String {
        switch self {
        case .files:
            return AppSymbols.artifactAttachment
        case .images:
            return AppSymbols.artifactImage
        case .connectors:
            return AppSymbols.connectorPlug
        }
    }

    /// Идентификатор доступности для UI-тестирования.
    public var accessibilityID: String {
        switch self {
        case .files:
            return AppAccessibilityIDs.workspacePromptAddContextFilesOption
        case .images:
            return AppAccessibilityIDs.workspacePromptAddContextImagesOption
        case .connectors:
            return AppAccessibilityIDs.workspacePromptAddContextConnectorsOption
        }
    }
}

/// Изолированная нижняя панель элементов управления композера промпта (`PromptComposerView`).
/// Спроектирована по принципу Open-Closed (OCP):
/// - `leadingContent`: точка расширения для будущих левых элементов управления (например, кнопка `+`, выбор модели агента).
/// - `trailingContent`: точка расширения для дополнительных правых элементов перед кнопками микрофона и отправки.
/// По умолчанию содержит в правом нижнем углу круглые кнопки голосового ввода (`PromptVoiceButton`) и отправки сообщения (`PromptSendButton`).
public struct PromptAccessoryBarView<LeadingContent: View, TrailingContent: View>: View {
    public let canSend: Bool
    public let isStreaming: Bool
    public let voiceRecordingState: VoiceRecordingState
    public let onRequestAddContext: ((PromptContextAttachmentMode) -> Void)?
    public let onVoiceInput: () -> Void
    public let onSend: () -> Void
    public let onStop: (() -> Void)?
    private let leadingContent: LeadingContent
    private let trailingContent: TrailingContent

    @Environment(\.theme) private var theme

    public init(
        canSend: Bool,
        isStreaming: Bool = false,
        voiceRecordingState: VoiceRecordingState = .idle,
        onRequestAddContext: ((PromptContextAttachmentMode) -> Void)? = nil,
        onVoiceInput: @escaping () -> Void,
        onSend: @escaping () -> Void,
        onStop: (() -> Void)? = nil,
        @ViewBuilder leadingContent: () -> LeadingContent = { EmptyView() },
        @ViewBuilder trailingContent: () -> TrailingContent = { EmptyView() }
    ) {
        self.canSend = canSend
        self.isStreaming = isStreaming
        self.voiceRecordingState = voiceRecordingState
        self.onRequestAddContext = onRequestAddContext
        self.onVoiceInput = onVoiceInput
        self.onSend = onSend
        self.onStop = onStop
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
                isStreaming: isStreaming,
                action: onSend,
                onStop: onStop
            )
            .accessibilityIdentifier(AppAccessibilityIDs.workspacePromptSendButton)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.workspacePromptAccessoryBar)
    }
}

/// Круглая кнопка `+` (`Add Context`) в левом нижнем углу композера промпта.
/// На 100% переиспользует `PromptCircularActionButton` (единый визуальный стандарт с `PromptVoiceButton`: `26×26pt`, прозрачная в покое, `surfaceHover` при наведении/открытом поповере)
/// и открывает унифицированный поповер (`AppPopoverHeaderView` с иконкой контекста + `AppPopoverOptionRowView` для `Files` и `Images`) в едином стиле с `WorkspaceCheckoutSelectorView` (`SOLID / OCP / 100% DRY`).
public struct PromptAddContextMenuButton: View {
    public let onSelectMode: ((PromptContextAttachmentMode) -> Void)?

    @Environment(\.theme) private var theme
    @State private var isPopoverPresented: Bool = false

    public init(
        onSelectMode: ((PromptContextAttachmentMode) -> Void)? = nil
    ) {
        self.onSelectMode = onSelectMode
    }

    public var body: some View {
        let workspaceMetrics = theme.dimensions.workspace

        PromptCircularActionButton(
            symbolName: AppSymbols.promptAddContext,
            tooltip: AppStrings.workspacePromptAddContextTooltip,
            backgroundFill: { isHovered in
                (isHovered || isPopoverPresented) ? theme.surfaceHover : .clear
            },
            iconForeground: { isHovered in
                (isHovered || isPopoverPresented) ? theme.textPrimary : theme.textSecondary
            },
            action: {
                isPopoverPresented.toggle()
            }
        )
        .accessibilityIdentifier(AppAccessibilityIDs.workspacePromptAddContextMenu)
        .appActionPopover(
            isPresented: $isPopoverPresented,
            arrowEdge: .top,
            accessibilityID: AppAccessibilityIDs.workspacePromptAddContextPopover
        ) {
            VStack(alignment: .leading, spacing: workspaceMetrics.checkoutPopoverSectionSpacing) {
                AppPopoverHeaderView(
                    systemImage: AppSymbols.tabContext,
                    title: AppStrings.workspacePromptAddContextTooltip,
                    accessibilityID: AppAccessibilityIDs.workspacePromptAddContextHeader
                )

                AppDivider(.horizontal)

                ForEach(PromptContextAttachmentMode.allCases) { mode in
                    AppPopoverOptionRowView(
                        systemImage: mode.systemImage,
                        title: mode.title,
                        accessibilityID: mode.accessibilityID
                    ) {
                        isPopoverPresented = false
                        onSelectMode?(mode)
                    }
                }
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

/// Круглая кнопка отправки промпта или мгновенной остановки генерации (`Stop` при `isStreaming == true` — `AC-3`) в правом нижнем углу панели управления композера.
private struct PromptSendButton: View {
    let isEnabled: Bool
    var isStreaming: Bool = false
    let action: () -> Void
    var onStop: (() -> Void)? = nil

    @Environment(\.theme) private var theme

    private var effectiveEnabled: Bool {
        isStreaming || isEnabled
    }

    var body: some View {
        PromptCircularActionButton(
            symbolName: isStreaming ? AppSymbols.promptStop : AppSymbols.promptSend,
            tooltip: isStreaming ? AppStrings.workspacePromptStopTooltip : AppStrings.workspacePromptSendTooltip,
            isEnabled: effectiveEnabled,
            backgroundFill: { isHovered in
                guard effectiveEnabled else {
                    return theme.surfaceHover
                }
                return isHovered ? theme.textSecondary : theme.textPrimary
            },
            iconForeground: { _ in
                effectiveEnabled ? theme.surfaceWindow : theme.textMuted
            },
            action: {
                if isStreaming {
                    onStop?()
                } else {
                    action()
                }
            }
        )
        .animation(AppAnimations.microInteraction, value: effectiveEnabled)
        .animation(AppAnimations.microInteraction, value: isStreaming)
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
