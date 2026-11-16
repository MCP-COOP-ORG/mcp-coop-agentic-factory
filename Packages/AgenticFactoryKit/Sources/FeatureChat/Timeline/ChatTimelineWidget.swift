// ABOUTME: FeatureChat/Timeline/ChatTimelineWidget.swift
// ROLE: Корневой виджет единого общего чата с оркестратором, стримингом, баннерами и рельсой якорей.
// BOUNDARIES: Читает только @Environment(ChatSessionStore.self) и DesignSystem без бизнес-логики и табов субагентов.
// CONTEXT: Модуль FeatureChat (Timeline) пакета AgenticFactoryKit.

import DesignSystem
import Domain
import PresentationState
package import SwiftUI

package struct ChatTimelineWidget: View {
    @Environment(ChatSessionStore.self) private var chatSession
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    package init() {}

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var userMessages: [ConversationMessage] {
        chatSession.messages.filter { $0.role == .user }
    }

    private var lastAgentMessageID: UUID? {
        chatSession.messages.last(where: { $0.role == .agent })?.id
    }

    package var body: some View {
        VStack(spacing: 0) {
            bannersSection

            ScrollViewReader { proxy in
                HStack(spacing: 0) {
                    timelineScrollArea(proxy: proxy)
                    if !userMessages.isEmpty {
                        promptAnchorRail(proxy: proxy)
                    }
                }
                .onChange(of: chatSession.messages.count) { _, _ in
                    if let lastID = chatSession.messages.last?.id {
                        withAnimation(DSAnimation.micro) {
                            proxy.scrollTo(lastID, anchor: .bottom)
                        }
                    }
                }
            }
        }
        .accessibilityIdentifier(AppAccessibilityIDs.Chat.timeline)
    }

    @ViewBuilder
    private var bannersSection: some View {
        let hasError = chatSession.lastErrorMessage != nil
        let hasSticky = chatSession.activeStickyMode != nil
        let hasUndo = chatSession.pendingUndoConfirmation != nil

        if hasError || hasSticky || hasUndo {
            VStack(spacing: DSSpacing.xs) {
                if let errorMessage = chatSession.lastErrorMessage {
                    DSBanner(
                        tone: .danger,
                        leadingSymbol: AppSymbols.statusError,
                        title: errorMessage,
                        message: "",
                        accessibilityID: AppAccessibilityIDs.Chat.errorBanner,
                        onDismiss: {
                            chatSession.dismissError()
                        }
                    )
                }

                if let stickyMode = chatSession.activeStickyMode {
                    DSBanner(
                        tone: .violet,
                        leadingSymbol: AppSymbols.securityShield,
                        title: AppStrings.Chat.stickyModeChipTitle(slug: stickyMode.slug, manager: languageManager),
                        message: AppStrings.slashLifecycleModeTitle(.stickyReadOnly, manager: languageManager),
                        accessibilityID: AppAccessibilityIDs.Chat.stickyModeBanner
                    )
                }

                if let undoState = chatSession.pendingUndoConfirmation {
                    undoConfirmationBanner(undoState)
                }
            }
            .padding(.horizontal, DSSpacing.md)
            .padding(.top, DSSpacing.sm)
        }
    }

    private func undoConfirmationBanner(_ undoState: ConversationUndoConfirmationState) -> some View {
        DSBanner(
            tone: .warning,
            leadingSymbol: AppSymbols.undo,
            title: AppStrings.Chat.undoTitle(manager: languageManager),
            message: AppStrings.Chat.undoMessage(
                hasFileChanges: undoState.hasFileChangesFromTurnOnward,
                manager: languageManager
            ),
            accessibilityID: AppAccessibilityIDs.Chat.undoConfirmationBanner
        ) {
            HStack(spacing: DSSpacing.xs) {
                DSButton(
                    title: AppStrings.Chat.undoCancel(manager: languageManager),
                    variant: .ghost,
                    size: .compact,
                    accessibilityID: AppAccessibilityIDs.Chat.undoCancelButton
                ) {
                    chatSession.cancelUndoConfirmation()
                }
                DSButton(
                    title: AppStrings.Chat.undoConfirm(manager: languageManager),
                    variant: .destructive,
                    size: .compact,
                    accessibilityID: AppAccessibilityIDs.Chat.undoConfirmButton
                ) {
                    Task {
                        _ = await chatSession.confirmPendingUndo()
                    }
                }
            }
        } detail: {
            if undoState.hasFileChangesFromTurnOnward {
                DSToggle(
                    title: AppStrings.Chat.undoRevertFiles(manager: languageManager),
                    isOn: Binding(
                        get: { chatSession.pendingUndoConfirmation?.revertFileChanges ?? false },
                        set: { newValue in
                            chatSession.pendingUndoConfirmation?.revertFileChanges = newValue
                        }
                    ),
                    accessibilityID: AppAccessibilityIDs.Chat.undoRevertFilesToggle
                )
            }
        }
    }

    @ViewBuilder
    private func timelineScrollArea(proxy: ScrollViewProxy) -> some View {
        if chatSession.messages.isEmpty && !chatSession.isTurnInFlight {
            DSEmptyState(
                systemImage: AppSymbols.chatBubble,
                title: AppStrings.Chat.emptyPlaceholder(manager: languageManager),
                accessibilityID: AppAccessibilityIDs.Chat.emptyState
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: DSSpacing.md) {
                    ForEach(chatSession.messages) { message in
                        ChatTurnRowView(
                            message: message,
                            isLastAgentMessage: message.id == lastAgentMessageID,
                            isStickyReadOnlyActive: chatSession.activeStickyMode != nil,
                            languageManager: languageManager,
                            onPrepareUndo: { id in
                                chatSession.prepareUndoConfirmation(for: id)
                            },
                            onProceedPlan: {
                                let prompt = AppStrings.Chat.planProceedPrompt(manager: languageManager)
                                Task {
                                    await chatSession.submitTurn(PromptTurnSubmission(prompt: prompt))
                                }
                            }
                        )
                        .equatable()
                        .id(message.id)
                    }

                    if chatSession.isTurnInFlight {
                        streamingTurnView
                            .id("streaming-turn")
                    }

                    if let grillPayload = chatSession.pendingGrillPayload {
                        ChatGrillQuestionCardView(
                            payload: grillPayload,
                            languageManager: languageManager
                        ) { optionID, customAnswer in
                            Task {
                                await chatSession.submitGrillAnswers(
                                    selectedOptionID: optionID,
                                    customAnswer: customAnswer
                                )
                            }
                        }
                    }

                    if let learnProposal = chatSession.pendingLearnProposal {
                        ChatLearnProposalCardView(
                            proposal: learnProposal,
                            languageManager: languageManager,
                            onDismiss: {
                                chatSession.pendingLearnProposal = nil
                            },
                            onAccept: { proposal in
                                Task {
                                    _ = await chatSession.acceptLearnProposal(proposal)
                                }
                            }
                        )
                    }
                }
                .padding(DSSpacing.lg)
            }
        }
    }

    private var streamingTurnView: some View {
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            HStack(spacing: DSSpacing.xs) {
                ProgressView()
                    .controlSize(.small)
                if let slot = chatSession.activeModuleSlot {
                    DSBadge(
                        text: AppStrings.cognitiveNodeBadge(slot),
                        tone: .accent,
                        isMonospaced: true
                    )
                    Text(AppStrings.cognitiveNodeTitle(slot, manager: languageManager))
                        .font(DSTypography.captionMedium)
                        .foregroundStyle(theme.textSecondary)
                } else {
                    Text(AppStrings.Chat.workingStatus(manager: languageManager))
                        .font(DSTypography.captionMedium)
                        .foregroundStyle(theme.textSecondary)
                }
            }

            if !chatSession.streamingReasoningText.isEmpty {
                Text(chatSession.streamingReasoningText)
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textMuted)
                    .textSelection(.enabled)
            }

            if !chatSession.streamingAssistantText.isEmpty {
                Text(chatSession.streamingAssistantText)
                    .font(DSTypography.body)
                    .foregroundStyle(theme.textPrimary)
                    .textSelection(.enabled)
            }
        }
        .padding(.vertical, DSSpacing.xs)
    }

    private func promptAnchorRail(proxy: ScrollViewProxy) -> some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: DSSpacing.xs) {
                ForEach(userMessages) { message in
                    Button {
                        withAnimation(DSAnimation.micro) {
                            proxy.scrollTo(message.id, anchor: .top)
                        }
                    } label: {
                        Capsule()
                            .fill(theme.borderStrong)
                            .frame(width: 6, height: 14)
                            .padding(.horizontal, DSSpacing.xs)
                            .padding(.vertical, DSSpacing.xxs)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .pointingHandCursor()
                    .optionalHelp(message.firstLinePreview)
                    .accessibilityIdentifier(AppAccessibilityIDs.Chat.anchorRailItem(message.id))
                }
            }
            .padding(.vertical, DSSpacing.lg)
        }
        .frame(width: 20)
    }
}

#Preview("ChatTimelineWidget") {
    ChatTimelineWidget()
        .environment(ChatSessionStore.previewMock())
        .environment(LanguageManager.shared)
        .frame(width: 680, height: 480)
        .appAppearanceEnvironment(palette: .light, locale: .current)
}
