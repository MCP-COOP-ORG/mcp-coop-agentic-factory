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

    @Test
    func `Conveyor pills, queued bubble, Telegram grouping, and composer control bar instantiate cleanly`() {
        let thinking = ChatActorThinkingState(
            actorTag: .subAgent(index: 1),
            moduleSlot: .thinking,
            reasoningText: "Inspecting DAG boundaries"
        )
        let thinkingA = ChatThinkingCenterPillView(thinking: thinking, languageManager: .shared)
        let thinkingB = ChatThinkingCenterPillView(thinking: thinking, languageManager: .shared)
        #expect(thinkingA == thinkingB)

        let errorID = UUID()
        let errorInfo = ConversationTurnErrorInfo(
            title: "Timeout",
            detail: "HTTP 504",
            isCancellation: false,
            sourceUserMessageID: UUID(),
            actorTag: .mainAgent
        )
        let errorA = ChatErrorCenterCardView(
            messageID: errorID,
            errorInfo: errorInfo,
            showsQueueControls: true,
            languageManager: .shared
        )
        let errorB = ChatErrorCenterCardView(
            messageID: errorID,
            errorInfo: errorInfo,
            showsQueueControls: true,
            languageManager: .shared
        )
        #expect(errorA == errorB)

        let pausedA = ChatQueuePausedCenterPillView(
            queuedCount: 2,
            languageManager: .shared,
            onResumeQueue: {},
            onClearQueue: {}
        )
        let pausedB = ChatQueuePausedCenterPillView(
            queuedCount: 2,
            languageManager: .shared,
            onResumeQueue: {},
            onClearQueue: {}
        )
        #expect(pausedA == pausedB)
    }

    @Test
    func `Queued prompt bubble, grouped agent bubble, and composer control bar instantiate cleanly`() {
        let queuedItem = QueuedPromptItem(prompt: "Next queued task")
        let queuedA = ChatQueuedPromptBubbleView(
            item: queuedItem,
            containerWidth: 640,
            languageManager: .shared,
            actions: ChatQueuedPromptActions(onEdit: {}, onRemove: {}, onRunNow: {})
        )
        let queuedB = ChatQueuedPromptBubbleView(
            item: queuedItem,
            containerWidth: 640,
            languageManager: .shared,
            actions: ChatQueuedPromptActions(onEdit: {}, onRemove: {}, onRunNow: {})
        )
        #expect(queuedA == queuedB)

        let groupedMessage = ConversationMessage(role: .agent, text: "Grouped reply")
        let groupedLayout = ChatAgentBubbleLayoutContext(
            containerWidth: 680,
            groupPosition: .middle,
            isActorActive: true
        )
        let groupedAgentA = ChatAgentTurnBubbleView(
            message: groupedMessage,
            languageManager: .shared,
            layout: groupedLayout
        )
        let groupedAgentB = ChatAgentTurnBubbleView(
            message: groupedMessage,
            languageManager: .shared,
            layout: groupedLayout
        )
        #expect(groupedAgentA == groupedAgentB)

        let chatStore = ChatSessionStore.previewMock()
        chatStore.isTurnInFlight = true
        let composerStore = PromptComposerStore(initialDraftText: "Queued draft")
        let controlBar = PromptComposerControlBarView()
            .environment(composerStore)
            .environment(chatStore)
            .environment(LanguageManager.shared)
        _ = controlBar
    }

    @Test
    func `ChatTimelineScrollSpy keeps active prompt across long agent response and follows scroll`() {
        let p1 = ConversationMessage(role: .user, text: "First prompt")
        let a1 = ConversationMessage(role: .agent, text: "Very long response")
        let p2 = ConversationMessage(role: .user, text: "Second prompt")
        let a2 = ConversationMessage(role: .agent, text: "Second response")
        let messages = [p1, a1, p2, a2]

        // Prompt 1 scrolled above viewport, only Agent 1 visible across spyLineY (140pt)
        let activeWhileReadingA1 = ChatTimelineScrollSpy.activePromptID(
            messages: messages,
            visibleSpansByMessageID: [
                a1.id: ChatTimelineScrollSpy.VisibleSpan(minY: -400, maxY: 320),
                p2.id: ChatTimelineScrollSpy.VisibleSpan(minY: 340, maxY: 400)
            ],
            viewportHeight: 500,
            isPinnedToBottom: false
        )
        #expect(activeWhileReadingA1 == p1.id)

        // Scrolled further so Prompt 2 crosses spyLineY (140pt)
        let activeAtP2 = ChatTimelineScrollSpy.activePromptID(
            messages: messages,
            visibleSpansByMessageID: [
                a1.id: ChatTimelineScrollSpy.VisibleSpan(minY: -700, maxY: 80),
                p2.id: ChatTimelineScrollSpy.VisibleSpan(minY: 100, maxY: 170),
                a2.id: ChatTimelineScrollSpy.VisibleSpan(minY: 185, maxY: 420)
            ],
            viewportHeight: 500,
            isPinnedToBottom: false
        )
        #expect(activeAtP2 == p2.id)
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
