// ABOUTME: FeaturesTests/ChatTimelineViewTests.swift
// ROLE: Дымовые и структурные тесты новых вьюх групповой интерактивной ленты чата FeatureChat.
// BOUNDARIES: Проверяет инициализацию, Equatable-сравнение и совместимость с DesignSystem и PresentationState.
// CONTEXT: Модульные тесты UI-слоя FeatureChat без запуска host-приложения.

import DesignSystem
import Domain
@testable import FeatureChat
import Foundation
import PresentationState
import SwiftUI
import Testing

@MainActor
@Suite("FeatureChat Group Timeline Views")
struct ChatTimelineViewTests {
    @Test
    func `ChatUserTurnBubbleView, ChatAgentTurnBubbleView, and ChatOperationsStripView Equatable stability`() {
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

        let stripA = makeOperationsStrip(messageID: agentMsg.id, step: step)
        let stripB = makeOperationsStrip(messageID: agentMsg.id, step: step)
        #expect(stripA == stripB)
    }

    private func makeOperationsStrip(
        messageID: UUID,
        step: ConversationAgentStepItem
    ) -> ChatOperationsStripView {
        ChatOperationsStripView(
            messageID: messageID,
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
    }

    @Test
    func `ChatTimelineWidget and ChatPromptAnchorRailView instantiate with previewMock`() {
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

@MainActor
@Suite("FeatureChat PromptComposerControlBar")
struct PromptComposerControlBarPermissionTests {
    @Test
    func `Selecting turbo without ready Micro-VM image opens general settings without changing mode`() {
        let composerStore = PromptComposerStore()
        composerStore.localPermissionMode = .defaultMode
        let modalRouter = ModalRouter()
        var isPopoverPresented = true
        var selectedModes: [AgentLocalPermissionMode] = []

        let applied = composerStore.applyPermissionModeSelection(
            .turbo,
            isMicroVMImageReady: false,
            isPopoverPresented: &isPopoverPresented,
            modalRouter: modalRouter
        ) { mode in
            selectedModes.append(mode)
        }

        #expect(!applied)
        #expect(composerStore.localPermissionMode == .defaultMode)
        #expect(selectedModes.isEmpty)
        #expect(!isPopoverPresented)
        #expect(modalRouter.activeSheet == .settings(.general))
    }

    @Test
    func `Selecting turbo with ready Micro-VM image applies mode without opening settings`() {
        let composerStore = PromptComposerStore()
        composerStore.localPermissionMode = .defaultMode
        let modalRouter = ModalRouter()
        var isPopoverPresented = true
        var selectedModes: [AgentLocalPermissionMode] = []

        let applied = composerStore.applyPermissionModeSelection(
            .turbo,
            isMicroVMImageReady: true,
            isPopoverPresented: &isPopoverPresented,
            modalRouter: modalRouter
        ) { mode in
            selectedModes.append(mode)
        }

        #expect(applied)
        #expect(composerStore.localPermissionMode == .turbo)
        #expect(selectedModes == [.turbo])
        #expect(!isPopoverPresented)
        #expect(modalRouter.activeSheet == nil)
    }
}
