// ABOUTME: FeatureChat/Composer/PromptComposerWidget.swift
// ROLE: Виджет области ввода промпта с чипами, нативным NSTextView и неактивируемым NSPanel-меню автодополнения.
// BOUNDARIES: Потребляет PromptComposerStore и ChatSessionStore; инжектирует LeadingControlAccessory без связи с FeatureSourceControl.
// CONTEXT: Центральный композер промпта рабочей области, связывающий ввод текста, автодополнение команд и вложения файлов.

package import SwiftUI
internal import UniformTypeIdentifiers
import DesignSystem
import Domain
import PresentationState

package struct PromptComposerWidget<LeadingControlAccessory: View>: View {
    private let showsControlBar: Bool
    private let leadingControlAccessory: LeadingControlAccessory

    @Environment(PromptComposerStore.self) private var composerStore
    @Environment(ChatSessionStore.self) private var chatSession
    @Environment(AppWorkspaceContext.self) private var workspaceContext: AppWorkspaceContext?
    @Environment(WorkbenchEventDispatcher.self) private var dispatcher: WorkbenchEventDispatcher?
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme
    @State private var isDropTargeted = false

    package init(
        showsControlBar: Bool = true,
        @ViewBuilder leadingControlAccessory: () -> LeadingControlAccessory
    ) {
        self.showsControlBar = showsControlBar
        self.leadingControlAccessory = leadingControlAccessory()
    }

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            if let maxImages = composerStore.attachmentLimitExceededCount {
                attachmentLimitNotice(maxImages: maxImages)
            }

            if let sessionID = workspaceContext?.selectedSessionID {
                let steeringScope = workspaceContext?.steeringScope(for: sessionID) ?? .empty
                if !steeringScope.isEmpty {
                    PromptComposerSteeringBarView(
                        steeringScope: steeringScope,
                        languageManager: languageManager,
                        onClear: {
                            dispatcher?.dispatch(.clearContextSteeringScope(sessionID: sessionID))
                        }
                    )
                }
            }

            PromptComposerEditorHostView(
                languageManager: languageManager,
                onDropTargetedChange: { targeted in
                    isDropTargeted = targeted
                },
                onAttachPayloads: { payloads in
                    handleAttachPayloads(payloads)
                }
            )

            if showsControlBar {
                DSDivider()

                PromptComposerControlBarView(
                    onSubmit: {
                        dispatcher?.dispatch(.submitCurrentPrompt(sessionID: chatSession.activeSessionID))
                    }
                ) {
                    leadingControlAccessory
                }
            }
        }
        .padding(showsControlBar ? DSSpacing.md : .zero)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .overlay {
            RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                .strokeBorder(theme.accentPrimary, lineWidth: DSControlMetrics.composerDropBorderWidth)
                .opacity(isDropTargeted ? 1 : 0)
                .allowsHitTesting(false)
                .animation(DSAnimation.hover, value: isDropTargeted)
        }
        .onDrop(of: [UTType.fileURL, UTType.image], isTargeted: $isDropTargeted) { providers in
            handleDropProviders(providers)
        }
        .background {
            PromptAutocompletePanelHostView(languageManager: languageManager)
        }
        .onAppear {
            if let snapshotMode = chatSession.activeManifest?.workspaceSnapshot?.localPermissionMode {
                composerStore.syncLocalPermissionMode(chatSession.effectivePermissionMode(snapshotMode))
            }
        }
        .onChange(of: chatSession.activeManifest?.workspaceSnapshot?.localPermissionMode) { _, newValue in
            if let newValue {
                composerStore.syncLocalPermissionMode(chatSession.effectivePermissionMode(newValue))
            }
        }
    }

    private func attachmentLimitNotice(maxImages: Int) -> some View {
        HStack(spacing: DSSpacing.xs) {
            Image(systemName: AppSymbols.statusWarning)
                .font(.system(size: DSControlMetrics.buttonSizeS, weight: .semibold))
                .foregroundStyle(theme.statusWarning)

            Text(AppStrings.PromptComposer.attachmentImageLimitExceeded(maxImages, manager: languageManager))
                .font(DSTypography.caption)
                .foregroundStyle(theme.textPrimary)

            Spacer(minLength: DSSpacing.xs)

            Button {
                composerStore.dismissAttachmentLimitNotice()
            } label: {
                Image(systemName: AppSymbols.clearText)
                    .font(.system(size: DSControlMetrics.composerAttachmentRemoveSize))
                    .foregroundStyle(theme.textMuted)
            }
            .buttonStyle(.plain)
            .help(AppStrings.PromptComposer.attachmentRemoveTooltip(manager: languageManager))
        }
        .padding(.horizontal, DSSpacing.sm)
        .padding(.vertical, DSSpacing.xs)
        .background(
            RoundedRectangle(cornerRadius: DSRadius.xs, style: .continuous)
                .fill(theme.subtleFillColor(for: .warning))
        )
        .overlay(
            RoundedRectangle(cornerRadius: DSRadius.xs, style: .continuous)
                .strokeBorder(theme.subtleBorderColor(for: .warning), lineWidth: DSStroke.subtle)
        )
        .accessibilityIdentifier(AppAccessibilityIDs.PromptComposer.attachmentLimitNotice)
    }

    private func handleDropProviders(_ providers: [NSItemProvider]) -> Bool {
        guard PromptComposerDropHelper.canAcceptDrop(providers: providers) else {
            return false
        }
        Task {
            let drafts = await PromptComposerDropHelper.extractDrafts(from: providers)
            composerStore.addAttachmentDrafts(drafts)
        }
        return true
    }

    private func handleAttachPayloads(_ payloads: [ComposerDropPayload]) {
        guard !payloads.isEmpty else { return }
        Task {
            let drafts = await PromptComposerDropHelper.materializeDrafts(from: payloads)
            composerStore.addAttachmentDrafts(drafts)
        }
    }
}

/// Изолированная область текстового редактора промпта, принимающая посимвольные обновления без инвалидации
/// `PromptComposerWidget`, `PromptComposerControlBarView` и панели автодополнения.
private struct PromptComposerEditorHostView: View {
    @Environment(PromptComposerStore.self) private var composerStore
    @Environment(ChatSessionStore.self) private var chatSession
    @Environment(WorkbenchEventDispatcher.self) private var dispatcher: WorkbenchEventDispatcher?
    @Environment(\.theme) private var theme

    let languageManager: LanguageManager
    let onDropTargetedChange: (Bool) -> Void
    let onAttachPayloads: ([ComposerDropPayload]) -> Void

    var body: some View {
        ZStack(alignment: .topLeading) {
            if composerStore.isDraftEmpty {
                Text(AppStrings.PromptComposer.placeholder(manager: languageManager))
                    .font(DSTypography.body)
                    .foregroundStyle(theme.textMuted)
                    .padding(.top, DSSpacing.xs)
                    .padding(.leading, DSSpacing.xs)
                    .allowsHitTesting(false)
            }

            PromptNativeTextEditor(
                text: composerStore.draftText,
                cursorUTF16Offset: composerStore.cursorUTF16Offset,
                isAutocompleteVisible: composerStore.isAutocompletePaletteVisible,
                accessibilityID: AppAccessibilityIDs.PromptComposer.textEditor,
                onTextAndCursorChange: { newText, caretOffset in
                    composerStore.updateDraftText(newText, cursorUTF16Offset: caretOffset)
                },
                onCursorChange: { caretOffset in
                    composerStore.updateCursorUTF16Offset(caretOffset)
                },
                onMoveUp: {
                    composerStore.moveAutocompleteSelectionUp()
                },
                onMoveDown: {
                    composerStore.moveAutocompleteSelectionDown()
                },
                onOpenSubmenu: {
                    composerStore.openAutocompleteSubmenu()
                },
                onCloseSubmenu: {
                    composerStore.closeAutocompleteSubmenu()
                },
                onConfirmAutocomplete: {
                    composerStore.confirmAutocompleteSelection()
                },
                onDismissAutocomplete: {
                    composerStore.dismissAutocompletePalette()
                },
                onSubmit: {
                    guard composerStore.canSubmit else { return }
                    dispatcher?.dispatch(.submitCurrentPrompt(sessionID: chatSession.activeSessionID))
                },
                onDropTargetedChange: onDropTargetedChange,
                onAttachPayloads: onAttachPayloads
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Изолированный хост неактивируемого NSPanel автодополнения: не читает `draftText` и `cursorUTF16Offset`.
private struct PromptAutocompletePanelHostView: View {
    @Environment(PromptComposerStore.self) private var composerStore

    let languageManager: LanguageManager

    private var primaryMenuWidth: CGFloat {
        if composerStore.activeAtMentionMatch != nil, composerStore.isAtMentionQueryEmpty {
            return PromptAutocompleteMenuMetrics.primaryWidth
        }
        return PromptAutocompleteMenuMetrics.fuzzyPrimaryWidth
    }

    private var hasActiveSubmenu: Bool {
        composerStore.activeAtMentionMatch != nil
            && composerStore.isAtMentionQueryEmpty
            && composerStore.openSubmenuCategory != nil
    }

    private var panelLayoutSignature: Int {
        var hasher = Hasher()
        hasher.combine(composerStore.activeSlashMatch != nil)
        hasher.combine(composerStore.activeAtMentionMatch != nil)
        hasher.combine(composerStore.isAtMentionQueryEmpty)
        hasher.combine(composerStore.primaryAutocompleteItemCount)
        hasher.combine(composerStore.openSubmenuCategory)
        hasher.combine(composerStore.submenuAtMentionCandidates.count)
        return hasher.finalize()
    }

    var body: some View {
        Color.clear
            .dsFloatingMenuPanel(
                isPresented: composerStore.isAutocompletePaletteVisible,
                hasSubmenu: hasActiveSubmenu,
                primaryWidth: primaryMenuWidth,
                submenuWidth: PromptAutocompleteMenuMetrics.submenuWidth,
                anchorOffsetY: PromptAutocompleteMenuMetrics.anchorOffsetY,
                layoutSignature: panelLayoutSignature,
                onWindowDismiss: {
                    composerStore.dismissAutocompletePalette()
                },
                primaryContent: {
                    PromptPrimaryAutocompleteMenuView(languageManager: languageManager)
                        .environment(composerStore)
                },
                submenuContent: {
                    PromptAtMentionSubmenuView(languageManager: languageManager)
                        .environment(composerStore)
                }
            )
    }
}

package extension PromptComposerWidget where LeadingControlAccessory == EmptyView {
    init(showsControlBar: Bool = true) {
        self.init(showsControlBar: showsControlBar) {
            EmptyView()
        }
    }
}

#Preview("PromptComposerWidget") {
    PromptComposerWidget()
        .environment(PromptComposerStore.previewMock())
        .environment(ChatSessionStore.previewMock())
        .environment(LanguageManager.shared)
        .frame(width: 680, height: 220)
        .appAppearanceEnvironment(palette: .light, locale: .current)
}
