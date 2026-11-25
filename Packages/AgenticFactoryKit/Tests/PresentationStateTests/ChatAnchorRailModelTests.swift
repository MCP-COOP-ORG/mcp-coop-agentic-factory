// ABOUTME: PresentationStateTests/ChatAnchorRailModelTests.swift
// ROLE: Модульные тесты сворачивания и скользящего окна ChatAnchorRailFoldEngine.
// BOUNDARIES: Чистые unit-тесты PresentationState без SwiftUI/AppKit и файлового I/O.
// CONTEXT: Тестовый сьют PresentationStateTests пакета AgenticFactoryKit.

import Domain
import Foundation
@testable import PresentationState
import Testing

@Suite("ChatAnchorRailFoldEngine")
struct ChatAnchorRailModelTests {
    @Test(arguments: [0, 1, 7, 15, 25, 55])
    func `ChatAnchorRailFoldEngine handles empty, small, and folded prompt lists`(promptCount: Int) {
        let prompts = (0 ..< promptCount).map { index in
            ChatAnchorRailInput(id: UUID(), preview: "Prompt \(index + 1)")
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
                case let .foldedGroup(_, _, count, _):
                    sum + count
                }
            }
            #expect(totalRepresented == promptCount)
        }
    }

    @Test
    func `ChatAnchorRailFoldEngine centers sliding window around active prompt in middle`() {
        let prompts = (0 ..< 35).map { index in
            ChatAnchorRailInput(id: UUID(), preview: "Prompt \(index + 1)")
        }
        let middleIndex = 17
        let segments = ChatAnchorRailFoldEngine.buildSegments(
            prompts: prompts,
            activeMessageID: prompts[middleIndex].id
        )

        let activeDots = segments.filter {
            if case let .dot(_, _, isActive) = $0 {
                return isActive
            }
            return false
        }
        #expect(activeDots.count == 1)
        if case let .dot(messageID, _, _) = activeDots.first {
            #expect(messageID == prompts[middleIndex].id)
        }

        let foldedGroups = segments.compactMap { segment -> (Int, String)? in
            if case let .foldedGroup(_, _, count, label) = segment {
                return (count, label)
            }
            return nil
        }
        #expect(!foldedGroups.isEmpty)
        #expect(foldedGroups.allSatisfy { $0.0 <= ChatAnchorRailConfiguration.defaultGroupBucketSize })
    }
}
