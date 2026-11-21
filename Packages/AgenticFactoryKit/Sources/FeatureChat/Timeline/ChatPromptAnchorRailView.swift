// ABOUTME: FeatureChat/Timeline/ChatPromptAnchorRailView.swift
// ROLE: Левая динамическая навигационная полоса на бордере карточки чата со скользящим окном точек и группами по 10.
// BOUNDARIES: Монтируется в leadingGutter TabbedCardContainer; не хранит бизнес-логику схлопывания (ChatAnchorRailFoldEngine).
// CONTEXT: Модуль FeatureChat (Timeline) пакета AgenticFactoryKit.

package import SwiftUI
import DesignSystem
import Domain
import PresentationState

/// Компактная полоса якорной навигации в левом гаттере `TabbedCardContainer`.
package struct ChatPromptAnchorRailView: View {
    @Environment(ChatSessionStore.self) private var chatSession
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    package init() {}

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var segments: [ChatAnchorRailSegment] {
        let prompts = chatSession.messages
            .filter { $0.role == .user }
            .map { ChatAnchorRailInput(id: $0.id, preview: $0.firstLinePreview) }
        return ChatAnchorRailFoldEngine.buildSegments(
            prompts: prompts,
            activeMessageID: chatSession.activeVisibleUserMessageID
        )
    }

    package var body: some View {
        if !segments.isEmpty {
            VStack(spacing: DSChatMetrics.anchorRailSpacing) {
                ForEach(segments) { segment in
                    segmentView(segment)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
    }

    @ViewBuilder
    private func segmentView(_ segment: ChatAnchorRailSegment) -> some View {
        switch segment {
        case let .dot(messageID, preview, isActive):
            Button {
                chatSession.requestScrollToUserMessage(messageID)
            } label: {
                Circle()
                    .fill(isActive ? theme.accentPrimary : theme.borderStrong)
                    .frame(
                        width: isActive ? DSChatMetrics.anchorActiveDotDiameter : DSChatMetrics.anchorDotDiameter,
                        height: isActive ? DSChatMetrics.anchorActiveDotDiameter : DSChatMetrics.anchorDotDiameter
                    )
                    .padding(DSSpacing.xxs)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .pointingHandCursor()
            .optionalHelp(preview)
            .accessibilityIdentifier(AppAccessibilityIDs.Chat.anchorRailItem(messageID))

        case let .foldedGroup(groupID, firstMessageID, _, rangeLabel):
            Button {
                chatSession.requestScrollToUserMessage(firstMessageID)
            } label: {
                Capsule()
                    .fill(theme.textMuted)
                    .frame(
                        width: DSChatMetrics.anchorGroupBarWidth,
                        height: DSChatMetrics.anchorGroupBarHeight
                    )
                    .padding(.horizontal, DSSpacing.xxs)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .pointingHandCursor()
            .optionalHelp(AppStrings.Chat.anchorGroupTooltip(rangeLabel: rangeLabel, manager: languageManager))
            .accessibilityIdentifier(AppAccessibilityIDs.Chat.anchorRailGroup(groupID))
        }
    }
}
