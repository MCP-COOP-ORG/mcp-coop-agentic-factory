// ABOUTME: FeaturesTests/ChatTimelineViewTests.swift
// ROLE: Дымовые и структурные тесты новых вьюх групповой интерактивной ленты чата FeatureChat.
// BOUNDARIES: Проверяет инициализацию, Equatable-сравнение и совместимость с DesignSystem и PresentationState.
// CONTEXT: Модульные тесты UI-слоя FeatureChat без запуска host-приложения.

import DesignSystem
import Domain
import Foundation
import PresentationState
import SwiftUI
import Testing
@testable import FeatureChat

@MainActor
@Suite("FeatureChat Group Timeline Views")
struct ChatTimelineViewTests {
    @Test("ChatUserTurnBubbleView, ChatAgentTurnBubbleView, and ChatOperationsStripView Equatable stability")
    func bubbleAndStripEquatable() {
        let userMsg = ConversationMessage(role: .user, text: "Check @Main.swift")
        let agentMsg = ConversationMessage(
            role: .agent,
            text: "Done.\n```swift\nlet x = 1\n```",
            actorTag: .subAgent(index: 1),
            actorRoleTitle: "Reviewer",
            interactiveOutcome: .planConfirmed
        )
        let step = ConversationAgentStepItem(
            kind: .tool(.editFile),
            title: "Edit File",
            targetLabel: "Main.swift",
            diffStat: AgentDiffLineStat(addedLines: 3, deletedLines: 1),
            durationMilliseconds: 180,
            status: .succeeded,
            actorTag: .subAgent(index: 1)
        )

        let userA = ChatUserTurnBubbleView(
            message: userMsg,
            hasFileChangesFromTurnOnward: false,
            containerWidth: 600,
            languageManager: .shared,
            onRevealInFinder: { _ in },
            onConfirmUndo: { _, _ in }
        )
        let userB = ChatUserTurnBubbleView(
            message: userMsg,
            hasFileChangesFromTurnOnward: false,
            containerWidth: 600,
            languageManager: .shared,
            onRevealInFinder: { _ in },
            onConfirmUndo: { _, _ in }
        )
        #expect(userA == userB)

        let agentA = ChatAgentTurnBubbleView(message: agentMsg, languageManager: .shared)
        let agentB = ChatAgentTurnBubbleView(message: agentMsg, languageManager: .shared)
        #expect(agentA == agentB)

        let stripA = ChatOperationsStripView(
            messageID: agentMsg.id,
            steps: [step],
            totalDurationMilliseconds: 180,
            isStreaming: false,
            isGroupExpanded: false,
            expandedStepIDs: [],
            languageManager: .shared,
            onToggleGroup: {},
            onToggleStep: { _ in },
            onRevealInFinder: { _ in },
            onOpenLiveBrowser: {}
        )
        let stripB = ChatOperationsStripView(
            messageID: agentMsg.id,
            steps: [step],
            totalDurationMilliseconds: 180,
            isStreaming: false,
            isGroupExpanded: false,
            expandedStepIDs: [],
            languageManager: .shared,
            onToggleGroup: {},
            onToggleStep: { _ in },
            onRevealInFinder: { _ in },
            onOpenLiveBrowser: {}
        )
        #expect(stripA == stripB)
    }

    @Test("ChatTimelineWidget and ChatPromptAnchorRailView instantiate with previewMock")
    func timelineAndAnchorRailInstantiation() {
        let store = ChatSessionStore.previewMock()
        let widget = ChatTimelineWidget()
            .environment(store)
            .environment(LanguageManager.shared)
        let rail = ChatPromptAnchorRailView()
            .environment(store)
            .environment(LanguageManager.shared)
        _ = (widget, rail)
    }
}
