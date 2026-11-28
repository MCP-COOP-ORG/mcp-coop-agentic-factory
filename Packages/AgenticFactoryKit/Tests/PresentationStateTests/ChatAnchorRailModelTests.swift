// ABOUTME: PresentationStateTests/ChatAnchorRailModelTests.swift
// ROLE: Модульные тесты сворачивания по 16 бусин и скользящего окна ChatAnchorRailFoldEngine.
// BOUNDARIES: Чистые unit-тесты PresentationState без SwiftUI/AppKit и файлового I/O.
// CONTEXT: Тестовый сьют PresentationStateTests пакета AgenticFactoryKit.

import Domain
import Foundation
@testable import PresentationState
import Testing

@Suite("ChatAnchorRailFoldEngine")
struct ChatAnchorRailModelTests {
    @Test(arguments: [0, 1, 10, 16, 25, 55])
    func `ChatAnchorRailFoldEngine handles empty, small, and folded prompt lists`(promptCount: Int) {
        let baseDate = Date(timeIntervalSince1970: 1_700_000_000)
        let prompts = (0 ..< promptCount).map { index in
            ChatAnchorRailInput(
                id: UUID(),
                preview: "Prompt \(index + 1)",
                timestamp: baseDate.addingTimeInterval(Double(index * 60))
            )
        }

        let segments = ChatAnchorRailFoldEngine.buildSegments(
            prompts: prompts,
            activeMessageID: prompts.first?.id,
            configuration: .standard
        )

        if promptCount == 0 {
            #expect(segments.isEmpty)
        } else if promptCount <= ChatAnchorRailConfiguration.defaultVisibleWindowSize {
            #expect(segments.count == promptCount)
            #expect(segments.allSatisfy {
                if case .dot = $0 {
                    return true
                }
                return false
            })
        } else {
            let dotCount = segments.filter {
                if case .dot = $0 {
                    return true
                }
                return false
            }.count
            #expect(dotCount == ChatAnchorRailConfiguration.defaultVisibleWindowSize)

            let totalRepresented = segments.reduce(0) { sum, segment in
                switch segment {
                case .dot:
                    sum + 1
                case let .foldedGroup(group):
                    sum + group.entries.count
                }
            }
            #expect(totalRepresented == promptCount)
        }
    }

    @Test
    func `ChatAnchorRailFoldEngine folds outer prompts in buckets of 16 and preserves metadata`() {
        let baseDate = Date(timeIntervalSince1970: 1_700_000_000)
        let prompts = (0 ..< 50).map { index in
            ChatAnchorRailInput(
                id: UUID(),
                preview: "Prompt \(index + 1)",
                timestamp: baseDate.addingTimeInterval(Double(index * 60))
            )
        }
        let middleIndex = 24
        let segments = ChatAnchorRailFoldEngine.buildSegments(
            prompts: prompts,
            activeMessageID: prompts[middleIndex].id
        )

        let activeDots = segments.compactMap { segment -> ChatAnchorRailDotItem? in
            if case let .dot(item) = segment, item.isActive {
                return item
            }
            return nil
        }
        #expect(activeDots.count == 1)
        #expect(activeDots.first?.messageID == prompts[middleIndex].id)
        #expect(activeDots.first?.index == middleIndex + 1)
        #expect(activeDots.first?.totalCount == 50)

        let foldedGroups = segments.compactMap { segment -> ChatAnchorRailGroupItem? in
            if case let .foldedGroup(group) = segment {
                return group
            }
            return nil
        }
        #expect(!foldedGroups.isEmpty)
        #expect(ChatAnchorRailConfiguration.defaultGroupBucketSize == 16)
        #expect(foldedGroups.allSatisfy { !$0.entries.isEmpty && $0.entries.count <= 16 && $0.totalCount == 50 })
    }
}
