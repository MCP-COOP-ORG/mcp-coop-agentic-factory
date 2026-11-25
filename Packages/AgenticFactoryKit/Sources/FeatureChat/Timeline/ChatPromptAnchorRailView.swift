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
            .animation(DSAnimation.micro, value: chatSession.activeVisibleUserMessageID)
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

/// Чистый расчёт активного пользовательского промпта (ScrollSpy) по видимым секциям ленты чата.
nonisolated enum ChatTimelineScrollSpy {
    /// Вертикальный диапазон элемента в системе координат прокручиваемой области.
    struct VisibleSpan: Equatable, Sendable {
        let minY: CGFloat
        let maxY: CGFloat

        var height: CGFloat {
            max(0, maxY - minY)
        }
    }

    /// Связывает каждое сообщение ленты (`user`, `agent`, `systemStatus`) с породившим его пользовательским промптом.
    static func ownerPromptByMessageID(in messages: [ConversationMessage]) -> [UUID: UUID] {
        var result: [UUID: UUID] = [:]
        result.reserveCapacity(messages.count)
        var currentPromptID: UUID?
        for message in messages {
            if message.role == .user {
                currentPromptID = message.id
            }
            if let currentPromptID {
                result[message.id] = currentPromptID
            }
        }
        return result
    }

    /// Определяет активный ID пользовательского промпта по текущим видимым границам сообщений вьюпорта.
    static func activePromptID(
        messages: [ConversationMessage],
        visibleSpansByMessageID: [UUID: VisibleSpan],
        viewportHeight: CGFloat,
        isPinnedToBottom: Bool
    ) -> UUID? {
        let promptIDs = messages.compactMap { $0.role == .user ? $0.id : nil }
        guard !promptIDs.isEmpty else { return nil }

        let ownerByMessage = ownerPromptByMessageID(in: messages)
        var sectionSpans: [UUID: VisibleSpan] = [:]
        for (messageID, span) in visibleSpansByMessageID {
            guard let promptID = ownerByMessage[messageID] else { continue }
            if let existing = sectionSpans[promptID] {
                sectionSpans[promptID] = VisibleSpan(
                    minY: min(existing.minY, span.minY),
                    maxY: max(existing.maxY, span.maxY)
                )
            } else {
                sectionSpans[promptID] = span
            }
        }

        guard !sectionSpans.isEmpty else {
            return isPinnedToBottom ? promptIDs.last : nil
        }

        if isPinnedToBottom, let lastPromptID = promptIDs.last, sectionSpans[lastPromptID] != nil {
            return lastPromptID
        }

        let spyLineY = min(
            DSChatMetrics.scrollSpyMaxOffsetY,
            max(1, viewportHeight) * DSChatMetrics.scrollSpyLineRatio
        )

        if let straddling = promptIDs.last(where: { promptID in
            guard let span = sectionSpans[promptID] else { return false }
            return span.minY <= spyLineY && span.maxY >= spyLineY
        }) {
            return straddling
        }

        if let aboveSpyLine = promptIDs.last(where: { promptID in
            guard let span = sectionSpans[promptID] else { return false }
            return span.minY <= spyLineY
        }) {
            return aboveSpyLine
        }

        return promptIDs.first { sectionSpans[$0] != nil }
    }
}
