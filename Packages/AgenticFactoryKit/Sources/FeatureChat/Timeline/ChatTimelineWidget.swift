// ABOUTME: FeatureChat/Timeline/ChatTimelineWidget.swift
// ROLE: Корневой хост групповой ленты чата с затуханием краёв скролла, трекингом видимых якорей, буфером обмена и оверлеем.
// BOUNDARIES: Читает только @Environment(ChatSessionStore.self) и DesignSystem; якорная полоса монтируется снаружи в leadingGutter.
// CONTEXT: Модуль FeatureChat (Timeline) пакета AgenticFactoryKit.

internal import AppKit
import DesignSystem
import Domain
import PresentationState
package import SwiftUI

/// Единый внутренний хелпер копирования текста в системный буфер обмена для ленты чата (`DRY`).
enum ChatPasteboard {
    static func copy(_ value: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
    }
}

/// Единое контекстное меню файла («Показать в Finder» / «Скопировать путь») для чипов и строк операций (`DRY`).
extension View {
    func chatFileContextMenu(
        filePath: String?,
        languageManager: LanguageManager,
        onRevealInFinder: @escaping (String) -> Void
    ) -> some View {
        contextMenu {
            if let resolvedPath = filePath?.trimmedNonEmpty {
                Button {
                    onRevealInFinder(resolvedPath)
                } label: {
                    Label(AppStrings.Chat.revealInFinder(manager: languageManager), systemImage: AppSymbols.revealInFinder)
                }

                Button {
                    ChatPasteboard.copy(resolvedPath)
                } label: {
                    Label(AppStrings.Chat.copyPath(manager: languageManager), systemImage: AppSymbols.copy)
                }
            }
        }
    }
}

/// Корневой виджет групповой интерактивной ленты чата агентов.
package struct ChatTimelineWidget: View {
    nonisolated private enum Tokens {
        static let scrollCoordinateSpace = "chat-timeline-scroll"
        static let streamingTurnID = "streaming-turn"
    }

    @Environment(ChatSessionStore.self) private var chatSession
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    @State private var scrollViewportSize: CGSize = .zero
    @State private var visibleUserMessageIDs: Set<UUID> = []

    package init() {}

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    package var body: some View {
        VStack(spacing: .zero) {
            bannersSection

            ZStack(alignment: .bottom) {
                timelineScrollHost

                if let overlayKind = chatSession.activeInteractiveOverlay {
                    ChatInteractiveOverlayView(
                        kind: overlayKind,
                        languageManager: languageManager
                    )
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
        .accessibilityIdentifier(AppAccessibilityIDs.Chat.timeline)
    }

    @ViewBuilder
    private var bannersSection: some View {
        let hasError = chatSession.lastErrorMessage != nil
        let hasSticky = chatSession.activeStickyMode != nil

        if hasError || hasSticky {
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
            }
            .padding(.horizontal, DSSpacing.md)
            .padding(.top, DSSpacing.sm)
        }
    }

    @ViewBuilder
    private var timelineScrollHost: some View {
        if chatSession.messages.isEmpty && !chatSession.isTurnInFlight {
            DSEmptyState(
                systemImage: AppSymbols.chatBubble,
                title: AppStrings.Chat.emptyPlaceholder(manager: languageManager),
                accessibilityID: AppAccessibilityIDs.Chat.emptyState
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { proxy in
                ScrollView(.vertical) {
                    LazyVStack(alignment: .leading, spacing: DSSpacing.md) {
                        ForEach(Array(chatSession.messages.enumerated()), id: \.element.id) { index, message in
                            messageBlockView(message, at: index)
                                .id(message.id)
                        }

                        if chatSession.isTurnInFlight {
                            streamingTurnView
                                .id(Tokens.streamingTurnID)
                        }
                    }
                    .padding(.leading, DSSpacing.lg)
                    .padding(.trailing, DSSpacing.lg + DSChatMetrics.macScrollbarTrailingClearance)
                    .padding(.vertical, DSSpacing.lg)
                }
                .coordinateSpace(name: Tokens.scrollCoordinateSpace)
                .dsScrollEdgeFade()
                .onGeometryChange(for: CGSize.self) { geo in
                    geo.size
                } action: { newSize in
                    scrollViewportSize = newSize
                }
                .onChange(of: chatSession.messages.count) { _, _ in
                    if let lastID = chatSession.messages.last?.id {
                        withAnimation(DSAnimation.micro) {
                            proxy.scrollTo(lastID, anchor: .bottom)
                        }
                    }
                }
                .onChange(of: chatSession.scrollRequestNonce) { _, _ in
                    if let targetID = chatSession.scrollRequestTargetID {
                        withAnimation(DSAnimation.micro) {
                            proxy.scrollTo(targetID, anchor: .top)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func messageBlockView(_ message: ConversationMessage, at index: Int) -> some View {
        switch message.role {
        case .user:
            let hasFileChangesOnward = chatSession.messages[index...].contains { $0.hasFileChangesInTurn }
            ChatUserTurnBubbleView(
                message: message,
                hasFileChangesFromTurnOnward: hasFileChangesOnward,
                containerWidth: scrollViewportSize.width,
                languageManager: languageManager,
                onRevealInFinder: { path in
                    chatSession.revealFileInFinder(path)
                },
                onConfirmUndo: { id, revertFiles in
                    Task {
                        _ = await chatSession.confirmUndo(for: id, revertFileChanges: revertFiles)
                    }
                }
            )
            .equatable()
            .onGeometryChange(for: Bool.self) { [viewportHeight = scrollViewportSize.height] geo in
                let frame = geo.frame(in: .named(Tokens.scrollCoordinateSpace))
                return frame.maxY > 0 && frame.minY < max(1, viewportHeight)
            } action: { isVisible in
                if isVisible {
                    visibleUserMessageIDs.insert(message.id)
                } else {
                    visibleUserMessageIDs.remove(message.id)
                }
                let latestVisible = chatSession.messages.last {
                    $0.role == .user && visibleUserMessageIDs.contains($0.id)
                }?.id
                chatSession.updateActiveVisibleUserMessage(latestVisible)
            }

        case .agent:
            let allSteps = message.externalHookSteps + message.executionSteps
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                if !allSteps.isEmpty {
                    ChatOperationsStripView(
                        messageID: message.id,
                        steps: allSteps,
                        totalDurationMilliseconds: message.resolvedWorkedDurationMilliseconds,
                        isStreaming: false,
                        isGroupExpanded: chatSession.expandedStepGroupMessageIDs.contains(message.id),
                        expandedStepIDs: chatSession.expandedStepIDs,
                        languageManager: languageManager,
                        onToggleGroup: { chatSession.toggleStepGroupExpansion(for: message.id) },
                        onToggleStep: { stepID in chatSession.toggleStepDetailExpansion(for: stepID) },
                        onRevealInFinder: { path in chatSession.revealFileInFinder(path) },
                        onOpenLiveBrowser: { chatSession.openLiveBrowser() }
                    )
                    .equatable()
                }

                ChatAgentTurnBubbleView(
                    message: message,
                    languageManager: languageManager,
                    onRateTurn: { id, rating in
                        Task {
                            await chatSession.rateAgentTurn(messageID: id, rating: rating)
                        }
                    }
                )
                .equatable()
            }
        }
    }

    private var streamingTurnView: some View {
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            if !chatSession.liveStreamingSteps.isEmpty {
                ChatOperationsStripView(
                    messageID: chatSession.activeManifest?.sessionID ?? UUID(),
                    steps: chatSession.liveStreamingSteps,
                    totalDurationMilliseconds: 0,
                    isStreaming: true,
                    isGroupExpanded: true,
                    expandedStepIDs: chatSession.expandedStepIDs,
                    languageManager: languageManager,
                    onToggleGroup: {},
                    onToggleStep: { stepID in chatSession.toggleStepDetailExpansion(for: stepID) },
                    onRevealInFinder: { path in chatSession.revealFileInFinder(path) },
                    onOpenLiveBrowser: { chatSession.openLiveBrowser() }
                )
                .equatable()
            }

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
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }

            if !chatSession.streamingAssistantText.isEmpty {
                Text(chatSession.streamingAssistantText)
                    .font(DSTypography.body)
                    .foregroundStyle(theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
        }
        .padding(.vertical, DSSpacing.xs)
    }
}

#Preview("ChatTimelineWidget") {
    ChatTimelineWidget()
        .environment(ChatSessionStore.previewMock())
        .environment(LanguageManager.shared)
        .frame(width: 680, height: 480)
        .appAppearanceEnvironment(palette: .light, locale: .current)
}
