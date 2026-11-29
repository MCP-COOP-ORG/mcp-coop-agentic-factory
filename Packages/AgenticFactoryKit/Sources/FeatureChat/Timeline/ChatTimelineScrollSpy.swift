// ABOUTME: FeatureChat/Timeline/ChatTimelineScrollSpy.swift
// ROLE: Чистый расчёт активного пользовательского промпта (ScrollSpy) по видимым секциям ленты чата с квантованием и кэшем.
// BOUNDARIES: Чистая nonisolated математика видимых диапазонов без SwiftUI View и мутабельного состояния.
// CONTEXT: Выделено из ChatPromptAnchorRailView для соблюдения SRP в модуле FeatureChat (Timeline).

import DesignSystem
import Domain
import Foundation

/// Чистый расчёт активного пользовательского промпта (ScrollSpy) по видимым секциям ленты чата.
nonisolated enum ChatTimelineScrollSpy {
    private enum QuantizationTokens {
        static let bucketPoints: CGFloat = 20
    }

    /// Вертикальный диапазон элемента в системе координат прокручиваемой области.
    struct VisibleSpan: Equatable, Sendable {
        let minY: CGFloat
        let maxY: CGFloat

        var height: CGFloat {
            max(0, maxY - minY)
        }

        /// Квантует координату до сетки `20pt` для подавления 120Hz субпиксельных перезапусков `.onGeometryChange`.
        static func quantized(_ value: CGFloat) -> CGFloat {
            (value / QuantizationTokens.bucketPoints).rounded() * QuantizationTokens.bucketPoints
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
        activePromptID(
            messages: messages,
            ownerByMessage: ownerPromptByMessageID(in: messages),
            visibleSpansByMessageID: visibleSpansByMessageID,
            viewportHeight: viewportHeight,
            isPinnedToBottom: isPinnedToBottom
        )
    }

    /// Определяет активный ID пользовательского промпта с использованием предкэшированной карты владельцев.
    static func activePromptID(
        messages: [ConversationMessage],
        ownerByMessage: [UUID: UUID],
        visibleSpansByMessageID: [UUID: VisibleSpan],
        viewportHeight: CGFloat,
        isPinnedToBottom: Bool
    ) -> UUID? {
        let promptIDs = messages.compactMap { $0.role == .user ? $0.id : nil }
        guard !promptIDs.isEmpty else { return nil }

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
