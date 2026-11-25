// ABOUTME: PresentationState/Projections/ChatAnchorRailModel.swift
// ROLE: Чистый доменный движок динамического схлопывания якорной навигации по промптам пользователя.
// BOUNDARIES: Запрещены зависимости от SwiftUI, AppKit и геометрии скролла.
// CONTEXT: Вычисляет скользящее окно точек и группы по 10 дальних сообщений для левого бордера ленты чата.

package import Foundation

/// Входной элемент пользовательского промпта для построения якорной навигации.
package struct ChatAnchorRailInput: Sendable, Equatable, Hashable {
    package let id: UUID
    package let preview: String

    package init(id: UUID, preview: String) {
        self.id = id
        self.preview = preview
    }
}

/// Конфигурация скользящего окна и размера бакета схлопывания для якорной шкалы.
package struct ChatAnchorRailConfiguration: Sendable, Equatable, Hashable {
    package static let defaultVisibleWindowSize: Int = 9
    package static let defaultGroupBucketSize: Int = 10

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

/// Сегмент левой навигационной шкалы: отдельная точка промпта или схлопнутая группа.
package enum ChatAnchorRailSegment: Identifiable, Sendable, Equatable, Hashable {
    private enum Tokens {
        static let dotIDPrefix = "dot-"
    }

    case dot(messageID: UUID, preview: String, isActive: Bool)
    case foldedGroup(id: String, firstMessageID: UUID, count: Int, rangeLabel: String)

    package var id: String {
        switch self {
        case let .dot(messageID, _, _):
            Tokens.dotIDPrefix + messageID.uuidString
        case let .foldedGroup(id, _, _, _):
            id
        }
    }
}

/// Детерминированный движок построения сегментов якорной навигации со скользящим окном.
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

        let activeIndex = activeMessageID.flatMap { targetID in
            prompts.firstIndex { $0.id == targetID }
        } ?? (prompts.count - 1)

        let windowSize = configuration.visibleWindowSize
        if prompts.count <= windowSize {
            return prompts.enumerated().map { index, item in
                .dot(messageID: item.id, preview: item.preview, isActive: index == activeIndex)
            }
        }

        let halfWindow = windowSize / 2
        var windowStart = max(0, activeIndex - halfWindow)
        let windowEnd = min(prompts.count, windowStart + windowSize)
        if windowEnd == prompts.count {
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
            let item = prompts[index]
            segments.append(
                .dot(messageID: item.id, preview: item.preview, isActive: index == activeIndex)
            )
        }

        segments.append(
            contentsOf: makeFoldedGroups(
                prompts: prompts,
                range: windowEnd ..< prompts.count,
                bucketSize: configuration.groupBucketSize,
                prefix: Tokens.bottomPrefix
            )
        )
        return segments
    }

    private static func makeFoldedGroups(
        prompts: [ChatAnchorRailInput],
        range: Range<Int>,
        bucketSize: Int,
        prefix: String
    ) -> [ChatAnchorRailSegment] {
        guard !range.isEmpty else { return [] }
        var groups: [ChatAnchorRailSegment] = []
        var cursor = range.lowerBound
        while cursor < range.upperBound {
            let bucketEnd = min(cursor + bucketSize, range.upperBound)
            let rangeLabel = "\(cursor + 1)\(Tokens.rangeDash)\(bucketEnd)"
            groups.append(
                .foldedGroup(
                    id: "\(prefix)\(Tokens.idSeparator)\(cursor)\(Tokens.idSeparator)\(bucketEnd)",
                    firstMessageID: prompts[cursor].id,
                    count: bucketEnd - cursor,
                    rangeLabel: rangeLabel
                )
            )
            cursor = bucketEnd
        }
        return groups
    }
}
