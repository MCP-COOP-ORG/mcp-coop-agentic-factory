//
//  PromptComposerView.swift
//  MCP Coop: Agentic Factory
//  Features/PromptComposer/Views
//  Независимый модуль композера ввода текста агента: вертикальный контейнер VStack, нативное поле ввода <textarea> с авто-ростом, маской скролла и нижней панелью управления (SOLID / KISS / DRY)
//

import SwiftUI

/// Главный контейнер независимого модуля композера ввода промпта ИИ-агента (`Features.PromptComposer`).
/// Архитектура компонента (по эталону ChatGPT / Claude / Cursor на macOS):
/// 1. Честный вертикальный стек (`VStack(alignment: .leading, spacing: ...)`):
///    - Сверху: область ввода текста (`PromptNativeTextEditor`) с нативным плейсхолдером от верхнего левого края (`topLeading`),
///      растущая нативно через `sizeThatFits` / `intrinsicContentSize` на каждую букву и перенос строки (`Shift + Return`)
///      и использующая единую градиентную маску скролла `.appScrollEdgeFade(...)` из `Core/Components`, когда текст превышает лимит высоты.
///    - Снизу: логически отделённая панель управления (`PromptAccessoryBarView`) с кнопками микрофона и отправки в правом нижнем углу.
/// 2. Фокус и снятие фокуса (`unfocus`) по клику внутри/вне карточки обрабатываются целиком нативно в AppKit (`PromptAutoGrowingScrollView`) без конфликтующих SwiftUI `.onTapGesture`.
/// 3. Нажатие `Return` (`Enter`) отправляет промпт, `Shift + Return` добавляет новую строку, `Esc` или клик вне карточки снимает фокус.
/// 4. Карточка прибита к низу рабочей области и расширяется снизу вверх от `100pt` до `220pt` (`workspacePromptMaxHeight`), после чего внутри поля ввода включается скролл с мягким градиентным растворением краёв.
public struct PromptComposerView<LeadingAccessory: View, TrailingAccessory: View>: View {
    @Bindable public var viewModel: PromptComposerViewModel
    private let leadingAccessory: LeadingAccessory
    private let trailingAccessory: TrailingAccessory
    private let onCardHeightChange: ((CGFloat) -> Void)?

    @Environment(\.theme) private var theme

    public init(
        viewModel: PromptComposerViewModel,
        onCardHeightChange: ((CGFloat) -> Void)? = nil,
        @ViewBuilder leadingAccessory: () -> LeadingAccessory = { EmptyView() },
        @ViewBuilder trailingAccessory: () -> TrailingAccessory = { EmptyView() }
    ) {
        self.viewModel = viewModel
        self.onCardHeightChange = onCardHeightChange
        self.leadingAccessory = leadingAccessory()
        self.trailingAccessory = trailingAccessory()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: theme.dimensions.workspacePromptControlsSpacing) {
            // 0. Верхняя лента прикреплённых меншенов и файлов контекста (+ Add Context Chips Bar)
            if !viewModel.pendingMentions.isEmpty || !viewModel.pendingAttachments.isEmpty {
                PromptAttachmentChipsBarView(
                    mentions: viewModel.pendingMentions,
                    items: viewModel.pendingAttachments,
                    onRemoveMention: { mention in
                        viewModel.removePendingMention(id: mention.id)
                    },
                    onRemoveItem: { item in
                        viewModel.removePendingAttachment(id: item.id)
                    }
                )
            }

            // 1. Верхний блок: нативное текстовое поле (<textarea>) с плейсхолдером от верхнего левого края (topLeading) и единой градиентной маской скролла
            PromptNativeTextEditor(
                text: $viewModel.promptText,
                isFocused: $viewModel.isFocused,
                caretUTF16Offset: viewModel.caretUTF16Offset,
                placeholder: AppStrings.workspacePromptPlaceholder,
                metrics: PromptEditorMetrics(dimensions: theme.dimensions),
                textColor: theme.textPrimary,
                placeholderColor: theme.textMuted,
                accessibilityID: AppAccessibilityIDs.workspacePromptInput,
                isSlashPaletteVisible: viewModel.isSlashPalettePresented,
                isAutocompletePaletteVisible: viewModel.isAnyAutocompletePalettePresented,
                onCaretLocationChange: { location, forUpcomingTextChange in
                    viewModel.updateCaretUTF16Offset(location, forUpcomingTextChange: forUpcomingTextChange)
                },
                onSlashMoveUp: {
                    viewModel.moveSlashSelectionUp()
                },
                onSlashMoveDown: {
                    viewModel.moveSlashSelectionDown()
                },
                onSlashConfirmSelection: {
                    viewModel.confirmSelectedSlashCommand()
                },
                onSlashDismiss: {
                    viewModel.dismissSlashPalette()
                },
                onAutocompleteMoveUp: {
                    viewModel.moveAutocompleteSelectionUp()
                },
                onAutocompleteMoveDown: {
                    viewModel.moveAutocompleteSelectionDown()
                },
                onAutocompleteConfirmSelection: {
                    viewModel.confirmAutocompleteSelection()
                },
                onAutocompleteDismiss: {
                    viewModel.dismissAutocompletePalette()
                },
                onMeasuredHeightChange: { newTextHeight in
                    viewModel.updateMeasuredTextHeight(
                        newTextHeight,
                        subpixelThreshold: theme.dimensions.layoutSubpixelThreshold
                    )
                },
                onScrollFadeStateChange: { newFadeState in
                    viewModel.updateScrollFadeState(newFadeState)
                },
                onSubmit: {
                    viewModel.submitPrompt()
                }
            )
            .appScrollEdgeFade(
                state: viewModel.scrollFadeState,
                fadeHeight: theme.dimensions.workspacePromptScrollFadeHeight
            )
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .padding(.top, (viewModel.pendingAttachments.isEmpty && viewModel.pendingMentions.isEmpty) ? theme.dimensions.workspacePromptTopPadding : theme.dimensions.prompt.attachmentChipVerticalPadding)
            .padding(.horizontal, theme.dimensions.workspacePromptHorizontalPadding)

            // 2. Нижний блок: панель управления с круглыми кнопками голосового ввода и отправки/остановки в правом нижнем углу
            PromptAccessoryBarView(
                canSend: viewModel.canSendPrompt,
                isStreaming: viewModel.isGeneratingResponse,
                voiceRecordingState: viewModel.voiceRecordingState,
                onRequestAddContext: { mode in
                    viewModel.requestAddContext(mode)
                },
                onVoiceInput: {
                    viewModel.triggerVoiceInput()
                },
                onSend: {
                    viewModel.submitPrompt()
                },
                onStop: {
                    viewModel.requestStop()
                },
                leadingContent: {
                    if let activeMode = viewModel.activeStickySlashMode {
                        PromptActiveModeChipView(
                            mode: activeMode,
                            onDismiss: {
                                viewModel.dismissStickySlashMode()
                            }
                        )
                    }
                    leadingAccessory
                },
                trailingContent: {
                    PromptPermissionModeSelectorView(
                        selectedMode: viewModel.localPermissionMode,
                        onSelectMode: { mode in
                            viewModel.selectLocalPermissionMode(mode)
                        }
                    )
                    trailingAccessory
                }
            )
            .padding(.horizontal, theme.dimensions.workspacePromptTrailingPadding)
            .padding(.bottom, theme.dimensions.workspacePromptBottomPadding)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(
            minHeight: theme.dimensions.workspacePromptMinHeight,
            maxHeight: theme.dimensions.workspacePromptMaxHeight,
            alignment: .topLeading
        )
        .fixedSize(horizontal: false, vertical: true)
        .appBottomInputCardChrome(isFocused: viewModel.isFocused)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.height
        } action: { newHeight in
            onCardHeightChange?(newHeight)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.workspacePromptContainer)
    }
}

// MARK: - Вспомогательные компоненты плашек контекста (+ Add Context Chips)

/// Горизонтальная прокручиваемая лента плашек прикреплённых меншенов и файлов контекста (`Chips Bar`) над полем ввода промпта.
public struct PromptAttachmentChipsBarView: View {
    public let mentions: [AtMentionAttachment]
    public let items: [AgentArtifactItem]
    public let onRemoveMention: ((AtMentionAttachment) -> Void)?
    public let onRemoveItem: ((AgentArtifactItem) -> Void)?

    @Environment(\.theme) private var theme

    public init(
        mentions: [AtMentionAttachment] = [],
        items: [AgentArtifactItem] = [],
        onRemoveMention: ((AtMentionAttachment) -> Void)? = nil,
        onRemoveItem: ((AgentArtifactItem) -> Void)? = nil
    ) {
        self.mentions = mentions
        self.items = items
        self.onRemoveMention = onRemoveMention
        self.onRemoveItem = onRemoveItem
    }

    /// Инициализатор обратной совместимости для списков файлов контекста.
    public init(
        items: [AgentArtifactItem],
        onRemove: @escaping (AgentArtifactItem) -> Void
    ) {
        self.init(
            mentions: [],
            items: items,
            onRemoveMention: nil,
            onRemoveItem: onRemove
        )
    }

    public var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: theme.dimensions.prompt.attachmentChipItemSpacing) {
                ForEach(mentions) { mention in
                    AppAttachmentChipView(
                        mention: mention,
                        onRemove: onRemoveMention.map { handler in { handler(mention) } }
                    )
                }

                ForEach(items) { item in
                    PromptAttachmentChipView(
                        item: item,
                        onRemove: onRemoveItem.map { handler in { handler(item) } }
                    )
                }
            }
            .padding(.horizontal, theme.dimensions.workspacePromptHorizontalPadding)
        }
        .padding(.top, theme.dimensions.workspacePromptTopPadding)
        .accessibilityIdentifier(AppAccessibilityIDs.workspacePromptAttachmentsBar)
    }
}

/// Псевдоним единой плашки вложения из `Core/Components` для обратной совместимости (`100% DRY`).
public typealias PromptAttachmentChipView = AppAttachmentChipView

#Preview {
    let theme = WarmGraphiteTheme()
    let emptyVM = PromptComposerViewModel()
    let filledVM = PromptComposerViewModel(
        initialPromptText: "Analyze workspace architecture\nVerify native NSTextView behavior\nCheck upward expansion"
    )
    let attachedVM = PromptComposerViewModel(
        initialPromptText: "Refactor based on attached plan and diagram"
    )
    attachedVM.appendPendingAttachments([
        AgentArtifactItem(fileName: "architecture_plan.md", kind: .plan),
        AgentArtifactItem(fileName: "diagram.png", kind: .image)
    ])

    return VStack(spacing: theme.dimensions.workspaceHeaderBottomSpacing) {
        PromptComposerView(viewModel: emptyVM)
        PromptComposerView(viewModel: filledVM)
        PromptComposerView(viewModel: attachedVM)
    }
    .padding(theme.dimensions.workspacePadding)
    .frame(width: theme.dimensions.previewParentWindowSize.width)
    .background(theme.surfaceContent)
    .appTheme(theme)
}
