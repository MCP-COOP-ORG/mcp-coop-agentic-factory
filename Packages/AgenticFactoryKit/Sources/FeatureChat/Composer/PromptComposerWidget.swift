// ABOUTME: FeatureChat/Composer/PromptComposerWidget.swift
// ROLE: Корневой виджет композера промпта фиксированной высоты со скроллящимся инпутом, чипами и оверлей-палитрами.
// BOUNDARIES: Потребляет PromptComposerStore и ChatSessionStore; инжектирует LeadingControlAccessory без связи с FeatureSourceControl.
// CONTEXT: spec/swift6-modular-architecture-sdd.md (Раздел 6, FeatureChat)

import DesignSystem
package import Domain
import PresentationState
package import SwiftUI

package struct PromptComposerWidget<LeadingControlAccessory: View>: View {
    private let onPermissionModeSelected: ((AgentLocalPermissionMode) -> Void)?
    private let leadingControlAccessory: LeadingControlAccessory

    @Environment(PromptComposerStore.self) private var composerStore
    @Environment(ChatSessionStore.self) private var chatSession
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    @State private var selectedPermissionMode: AgentLocalPermissionMode = .defaultValue

    package init(
        onPermissionModeSelected: ((AgentLocalPermissionMode) -> Void)? = nil,
        @ViewBuilder leadingControlAccessory: () -> LeadingControlAccessory
    ) {
        self.onPermissionModeSelected = onPermissionModeSelected
        self.leadingControlAccessory = leadingControlAccessory()
    }

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var hasActivePalette: Bool {
        composerStore.activeSlashMatch != nil || composerStore.activeAtMentionMatch != nil
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            if !composerStore.attachments.isEmpty || !composerStore.selectedMentions.isEmpty {
                attachmentsAndMentionsStrip
            }

            inputArea

            DSDivider()

            PromptComposerControlBarView(
                languageManager: languageManager,
                selectedPermissionMode: $selectedPermissionMode,
                onPermissionModeSelected: onPermissionModeSelected,
                onSubmit: submitCurrentDraft,
                leadingControlAccessory: leadingControlAccessory
            )
        }
        .padding(DSSpacing.md)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .overlay(alignment: .topLeading) {
            if hasActivePalette {
                PromptAutocompletePaletteView(languageManager: languageManager)
                    .alignmentGuide(.top) { dimensions in
                        dimensions[.bottom] + DSSpacing.xs
                    }
            }
        }
        .onAppear {
            if let snapshotMode = chatSession.activeManifest?.workspaceSnapshot?.localPermissionMode {
                selectedPermissionMode = snapshotMode
            }
        }
        .onChange(of: chatSession.activeManifest?.workspaceSnapshot?.localPermissionMode) { _, newValue in
            if let newValue {
                selectedPermissionMode = newValue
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

            TextEditor(
                text: Binding(
                    get: { composerStore.draftText },
                    set: { newValue in
                        composerStore.updateDraftText(newValue)
                    }
                )
            )
            .font(DSTypography.body)
            .foregroundStyle(theme.textPrimary)
            .scrollContentBackground(.hidden)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityIdentifier(AppAccessibilityIDs.PromptComposer.textEditor)
            .onKeyPress(.return, phases: .down) { keyPress in
                if keyPress.modifiers.contains(.shift) {
                    return .ignored
                }
                guard !hasActivePalette, composerStore.canSubmit, !chatSession.isTurnInFlight else {
                    return .ignored
                }
                submitCurrentDraft()
                return .handled
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func submitCurrentDraft() {
        guard !chatSession.isTurnInFlight,
              let submission = composerStore.consumeSubmission(actorTag: chatSession.selectedActorTag) else {
            return
        }
        Task {
            await chatSession.submitTurn(submission)
        }
    }
}

package extension PromptComposerWidget where LeadingControlAccessory == EmptyView {
    init(onPermissionModeSelected: ((AgentLocalPermissionMode) -> Void)? = nil) {
        self.init(onPermissionModeSelected: onPermissionModeSelected) {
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
