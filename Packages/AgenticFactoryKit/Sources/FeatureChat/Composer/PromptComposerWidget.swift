// ABOUTME: FeatureChat/Composer/PromptComposerWidget.swift
// ROLE: Виджет области ввода промпта с чипами, нативным NSTextView и неактивируемым NSPanel-меню автодополнения.
// BOUNDARIES: Потребляет PromptComposerStore и ChatSessionStore; инжектирует LeadingControlAccessory без связи с FeatureSourceControl.
// CONTEXT: Модуль FeatureChat (Composer) пакета AgenticFactoryKit.

package import Domain
package import SwiftUI
import DesignSystem
import PresentationState

package struct PromptComposerWidget<LeadingControlAccessory: View>: View {
    private let showsControlBar: Bool
    private let onPermissionModeSelected: ((AgentLocalPermissionMode) -> Void)?
    private let leadingControlAccessory: LeadingControlAccessory

    @Environment(PromptComposerStore.self) private var composerStore
    @Environment(ChatSessionStore.self) private var chatSession
    @Environment(WorkbenchEventDispatcher.self) private var dispatcher: WorkbenchEventDispatcher?
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    package init(
        showsControlBar: Bool = true,
        onPermissionModeSelected: ((AgentLocalPermissionMode) -> Void)? = nil,
        @ViewBuilder leadingControlAccessory: () -> LeadingControlAccessory
    ) {
        self.showsControlBar = showsControlBar
        self.onPermissionModeSelected = onPermissionModeSelected
        self.leadingControlAccessory = leadingControlAccessory()
    }

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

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

    /// Стабильная подпись геометрии панелей: пересчитывает размер NSPanel только при смене режима, списка или открытого
    /// подменю.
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

    package var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            if !composerStore.attachments.isEmpty || !composerStore.selectedMentions.isEmpty {
                attachmentsAndMentionsStrip
            }

            inputArea

            if showsControlBar {
                DSDivider()

                PromptComposerControlBarView(
                    onPermissionModeSelected: onPermissionModeSelected,
                    onSubmit: {
                        if let sessionID = chatSession.activeSessionID {
                            dispatcher?.dispatch(.submitCurrentPrompt(sessionID: sessionID))
                        }
                    }
                ) {
                    leadingControlAccessory
                }
            }
        }
        .padding(showsControlBar ? DSSpacing.md : .zero)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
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

    private var attachmentsAndMentionsStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DSSpacing.xs) {
                ForEach(composerStore.attachments) { attachment in
                    DSChip(
                        text: attachment.displayName,
                        systemImage: AppSymbols.document,
                        tone: .neutral,
                        accessibilityID: AppAccessibilityIDs.PromptComposer.attachmentChip(attachment.id),
                        onRemove: {
                            composerStore.removeAttachment(id: attachment.id)
                        }
                    )
                    .optionalHelp(AppStrings.PromptComposer.attachmentRemoveTooltip(manager: languageManager))
                }

                ForEach(composerStore.selectedMentions) { mention in
                    DSChip(
                        text: mention.displayTitle,
                        codePrefix: AppStrings.atMentionBadgeLabel(mention.badge, manager: languageManager),
                        tone: theme.tone(for: mention.badge),
                        accessibilityID: AppAccessibilityIDs.PromptComposer.mentionChip(mention.id),
                        onRemove: {
                            composerStore.removeMention(id: mention.id)
                        }
                    )
                    .optionalHelp(AppStrings.PromptComposer.atMentionChipRemoveTooltip(manager: languageManager))
                }
            }
        }
    }

    private var inputArea: some View {
        ZStack(alignment: .topLeading) {
            if composerStore.draftText.isEmpty {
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
                    guard composerStore.canSubmit, let sessionID = chatSession.activeSessionID else { return }
                    dispatcher?.dispatch(.submitCurrentPrompt(sessionID: sessionID))
                }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

package extension PromptComposerWidget where LeadingControlAccessory == EmptyView {
    init(
        showsControlBar: Bool = true,
        onPermissionModeSelected: ((AgentLocalPermissionMode) -> Void)? = nil
    ) {
        self.init(showsControlBar: showsControlBar, onPermissionModeSelected: onPermissionModeSelected) {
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
