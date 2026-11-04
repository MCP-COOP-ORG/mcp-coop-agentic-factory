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
/// 4. Карточка прибита к низу рабочей области и расширяется снизу вверх от `100pt` до `180pt` (`workspacePromptMaxHeight`), после чего внутри поля ввода включается скролл с мягким градиентным растворением краёв.
public struct PromptComposerView<LeadingAccessory: View, TrailingAccessory: View>: View {
    @Bindable public var viewModel: PromptComposerViewModel
    private let leadingAccessory: LeadingAccessory
    private let trailingAccessory: TrailingAccessory

    @Environment(\.theme) private var theme

    public init(
        viewModel: PromptComposerViewModel,
        @ViewBuilder leadingAccessory: () -> LeadingAccessory = { EmptyView() },
        @ViewBuilder trailingAccessory: () -> TrailingAccessory = { EmptyView() }
    ) {
        self.viewModel = viewModel
        self.leadingAccessory = leadingAccessory()
        self.trailingAccessory = trailingAccessory()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: theme.dimensions.workspacePromptControlsSpacing) {
            // 0. Верхняя лента прикреплённых файлов контекста (+ Add Context Chips Bar)
            if !viewModel.pendingAttachments.isEmpty {
                PromptAttachmentChipsBarView(
                    items: viewModel.pendingAttachments,
                    onRemove: { item in
                        viewModel.removePendingAttachment(id: item.id)
                    }
                )
            }

            // 1. Верхний блок: нативное текстовое поле (<textarea>) с плейсхолдером от верхнего левого края (topLeading) и единой градиентной маской скролла
            PromptNativeTextEditor(
                text: $viewModel.promptText,
                isFocused: $viewModel.isFocused,
                placeholder: AppStrings.workspacePromptPlaceholder,
                metrics: PromptEditorMetrics(dimensions: theme.dimensions),
                textColor: theme.textPrimary,
                placeholderColor: theme.textMuted,
                accessibilityID: AppAccessibilityIDs.workspacePromptInput,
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
            .padding(.top, viewModel.pendingAttachments.isEmpty ? theme.dimensions.workspacePromptTopPadding : theme.dimensions.prompt.attachmentChipVerticalPadding)
            .padding(.horizontal, theme.dimensions.workspacePromptHorizontalPadding)

            // 2. Нижний блок: панель управления с круглыми кнопками голосового ввода и отправки в правом нижнем углу
            PromptAccessoryBarView(
                canSend: viewModel.canSendPrompt,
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
                leadingContent: {
                    leadingAccessory
                },
                trailingContent: {
                    trailingAccessory
                }
            )
            .padding(.leading, theme.dimensions.workspacePromptHorizontalPadding)
            .padding(.trailing, theme.dimensions.workspacePromptTrailingPadding)
            .padding(.bottom, theme.dimensions.workspacePromptBottomPadding)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(
            minHeight: theme.dimensions.workspacePromptMinHeight,
            maxHeight: theme.dimensions.workspacePromptMaxHeight,
            alignment: .topLeading
        )
        .fixedSize(horizontal: false, vertical: true)
        .background(
            RoundedRectangle(cornerRadius: theme.dimensions.workspacePromptCornerRadius, style: .continuous)
                .fill(theme.surfaceSidebar)
        )
        .overlay(
            RoundedRectangle(cornerRadius: theme.dimensions.workspacePromptCornerRadius, style: .continuous)
                .strokeBorder(
                    viewModel.isFocused ? theme.textMuted : theme.borderSubtle,
                    lineWidth: theme.dimensions.dividerThickness
                )
                .allowsHitTesting(false)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.workspacePromptContainer)
    }
}

// MARK: - Вспомогательные компоненты плашек контекста (+ Add Context Chips)

/// Горизонтальная прокручиваемая лента плашек прикреплённых файлов контекста (`Chips Bar`) над полем ввода промпта.
public struct PromptAttachmentChipsBarView: View {
    public let items: [AgentArtifactItem]
    public let onRemove: (AgentArtifactItem) -> Void

    @Environment(\.theme) private var theme

    public init(
        items: [AgentArtifactItem],
        onRemove: @escaping (AgentArtifactItem) -> Void
    ) {
        self.items = items
        self.onRemove = onRemove
    }

    public var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: theme.dimensions.prompt.attachmentChipItemSpacing) {
                ForEach(items) { item in
                    PromptAttachmentChipView(
                        item: item,
                        onRemove: {
                            onRemove(item)
                        }
                    )
                }
            }
            .padding(.horizontal, theme.dimensions.workspacePromptHorizontalPadding)
        }
        .padding(.top, theme.dimensions.workspacePromptTopPadding)
        .accessibilityIdentifier(AppAccessibilityIDs.workspacePromptAttachmentsBar)
    }
}

/// Индивидуальная компактная плашка вложения с иконкой категории, именем файла и кнопкой удаления `×`.
public struct PromptAttachmentChipView: View {
    public let item: AgentArtifactItem
    public let onRemove: () -> Void

    @Environment(\.theme) private var theme
    @State private var isHovered: Bool = false

    public init(
        item: AgentArtifactItem,
        onRemove: @escaping () -> Void
    ) {
        self.item = item
        self.onRemove = onRemove
    }

    public var body: some View {
        HStack(alignment: .center, spacing: theme.dimensions.prompt.attachmentChipItemSpacing) {
            Image(systemName: item.kind.systemImage)
                .font(theme.typography.attachmentChipCategoryIcon)
                .foregroundStyle(theme.accentTeal)
                .accessibilityHidden(true)

            Text(item.fileName)
                .font(theme.typography.tileTag)
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: theme.dimensions.prompt.attachmentChipMaxWidth, alignment: .leading)

            Button(action: onRemove) {
                Image(systemName: AppSymbols.promptAttachmentRemove)
                    .font(theme.typography.attachmentChipRemoveIcon)
                    .foregroundStyle(isHovered ? theme.textPrimary : theme.textSecondary)
                    .frame(
                        width: theme.dimensions.prompt.attachmentChipRemoveIconSize,
                        height: theme.dimensions.prompt.attachmentChipRemoveIconSize
                    )
            }
            .buttonStyle(.plain)
            .help(AppStrings.workspacePromptRemoveAttachmentTooltip)
            .accessibilityIdentifier(AppAccessibilityIDs.workspacePromptAttachmentRemoveButton(id: item.fileName))
        }
        .padding(.horizontal, theme.dimensions.prompt.attachmentChipHorizontalPadding)
        .frame(height: theme.dimensions.prompt.attachmentChipHeight)
        .background(
            RoundedRectangle(
                cornerRadius: theme.dimensions.prompt.attachmentChipCornerRadius,
                style: .continuous
            )
            .fill(theme.surfaceHover)
        )
        .overlay(
            RoundedRectangle(
                cornerRadius: theme.dimensions.prompt.attachmentChipCornerRadius,
                style: .continuous
            )
            .strokeBorder(theme.borderSubtle, lineWidth: theme.dimensions.dividerThickness)
        )
        .accessibilityIdentifier(AppAccessibilityIDs.workspacePromptAttachmentChip(id: item.fileName))
        .onHover { hovering in
            withAnimation(AppAnimations.microInteraction) {
                isHovered = hovering
            }
        }
    }
}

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
