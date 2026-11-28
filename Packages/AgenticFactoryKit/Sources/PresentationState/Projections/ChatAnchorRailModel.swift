// ABOUTME: PresentationState/Projections/ChatAnchorRailModel.swift
// ROLE: Чистый доменный движок динамического схлопывания якорной навигации по промптам пользователя (группы по 16 бусин).
// BOUNDARIES: Запрещены зависимости от SwiftUI, AppKit и геометрии скролла.
// CONTEXT: Вычисляет скользящее окно бусин и крупные группы по 16 дальних сообщений для левого бордера ленты чата.

package import Foundation

/// Входной элемент пользовательского промпта для построения якорной навигации.
package struct ChatAnchorRailInput: Sendable, Equatable, Hashable {
    package let id: UUID
    package let preview: String
    package let timestamp: Date

    package init(id: UUID, preview: String, timestamp: Date = Date()) {
        self.id = id
        self.preview = preview
        self.timestamp = timestamp
    }
}

/// Конфигурация скользящего окна и размера бакета схлопывания для якорной шкалы.
package struct ChatAnchorRailConfiguration: Sendable, Equatable, Hashable {
    package static let defaultVisibleWindowSize: Int = 16
    package static let defaultGroupBucketSize: Int = 16

    package let visibleWindowSize: Int
    package let groupBucketSize: Int

    package static let standard = Self(
        visibleWindowSize: defaultVisibleWindowSize,
        groupBucketSize: defaultGroupBucketSize
    )

    package init(visibleWindowSize: Int, groupBucketSize: Int) {
        self.visibleWindowSize = max(1, visibleWindowSize)
        self.groupBucketSize = max(1, groupBucketSize)
    }
}

/// Метаданные отдельной бусины промпта в якорной шкале.
package struct ChatAnchorRailDotItem: Sendable, Equatable, Hashable {
    package let messageID: UUID
    package let preview: String
    package let index: Int
    package let totalCount: Int
    package let timestamp: Date
    package let isActive: Bool
}

/// Метаданные капсулы-группы (до 16 схлопнутых промптов) в якорной шкале.
package struct ChatAnchorRailGroupItem: Sendable, Equatable, Hashable {
    package let id: String
    package let firstMessageID: UUID
    package let rangeLabel: String
    package let totalCount: Int
    package let startTimestamp: Date
    package let endTimestamp: Date
    package let entries: [ChatAnchorRailDotItem]
}

/// Сегмент левой навигационной шкалы: отдельная бусина промпта или крупная схлопнутая группа.
package enum ChatAnchorRailSegment: Identifiable, Sendable, Equatable, Hashable {
    private enum Tokens {
        static let dotIDPrefix = "dot-"
    }

    case dot(ChatAnchorRailDotItem)
    case foldedGroup(ChatAnchorRailGroupItem)

    package var id: String {
        switch self {
        case let .dot(item):
            Tokens.dotIDPrefix + item.messageID.uuidString
        case let .foldedGroup(group):
            group.id
        }
    }
}

/// Детерминированный движок построения сегментов якорной навигации со скользящим окном и бакетами по 16.
package enum ChatAnchorRailFoldEngine {
    private enum Tokens {
        static let topPrefix = "top"
        static let bottomPrefix = "bottom"
        static let rangeDash = "–"
        static let idSeparator = "-"
    }

    /// Строит упорядоченный список сегментов с видимым окном вокруг активного промпта.
    package static func buildSegments(
        prompts: [ChatAnchorRailInput],
        activeMessageID: UUID?,
        configuration: ChatAnchorRailConfiguration = .standard
    ) -> [ChatAnchorRailSegment] {
        guard !prompts.isEmpty else { return [] }

        let totalCount = prompts.count
        let activeIndex = activeMessageID.flatMap { targetID in
            prompts.firstIndex { $0.id == targetID }
        } ?? (totalCount - 1)

        let windowSize = configuration.visibleWindowSize
        if totalCount <= windowSize {
            return prompts.enumerated().map { index, item in
                .dot(makeDotItem(item, index: index, totalCount: totalCount, isActive: index == activeIndex))
            }
        }

        let halfWindow = windowSize / 2
        var windowStart = max(0, activeIndex - halfWindow)
        let windowEnd = min(totalCount, windowStart + windowSize)
        if windowEnd == totalCount {
            windowStart = max(0, windowEnd - windowSize)
        }

        var segments: [ChatAnchorRailSegment] = []
        segments.append(
            contentsOf: makeFoldedGroups(
                prompts: prompts,
                range: 0 ..< windowStart,
                bucketSize: configuration.groupBucketSize,
                prefix: Tokens.topPrefix
            )
        )

        for index in windowStart ..< windowEnd {
            segments.append(
                .dot(makeDotItem(prompts[index], index: index, totalCount: totalCount, isActive: index == activeIndex))
            )
        }

        segments.append(
            contentsOf: makeFoldedGroups(
                prompts: prompts,
                range: windowEnd ..< totalCount,
                bucketSize: configuration.groupBucketSize,
                prefix: Tokens.bottomPrefix
            )
        )
        return segments
    }

    private static func makeDotItem(
        _ input: ChatAnchorRailInput,
        index: Int,
        totalCount: Int,
        isActive: Bool
    ) -> ChatAnchorRailDotItem {
        ChatAnchorRailDotItem(
            messageID: input.id,
            preview: input.preview,
            index: index + 1,
            totalCount: totalCount,
            timestamp: input.timestamp,
            isActive: isActive
        )
    }

    private static func makeFoldedGroups(
        prompts: [ChatAnchorRailInput],
        range: Range<Int>,
        bucketSize: Int,
        prefix: String
    ) -> [ChatAnchorRailSegment] {
        guard !range.isEmpty else { return [] }
        let totalCount = prompts.count
        var groups: [ChatAnchorRailSegment] = []
        var cursor = range.lowerBound
        while cursor < range.upperBound {
            let bucketEnd = min(cursor + bucketSize, range.upperBound)
            let rangeLabel = "\(cursor + 1)\(Tokens.rangeDash)\(bucketEnd)"
            let firstPrompt = prompts[cursor]
            let lastPrompt = prompts[bucketEnd - 1]
            let entries = (cursor ..< bucketEnd).map { idx in
                makeDotItem(prompts[idx], index: idx, totalCount: totalCount, isActive: false)
            }
            groups.append(
                .foldedGroup(
                    ChatAnchorRailGroupItem(
                        id: "\(prefix)\(Tokens.idSeparator)\(cursor)\(Tokens.idSeparator)\(bucketEnd)",
                        firstMessageID: firstPrompt.id,
                        rangeLabel: rangeLabel,
                        totalCount: totalCount,
                        startTimestamp: firstPrompt.timestamp,
                        endTimestamp: lastPrompt.timestamp,
                        entries: entries
                    )
                )
            )
            cursor = bucketEnd
        }
        return groups
    }
}
