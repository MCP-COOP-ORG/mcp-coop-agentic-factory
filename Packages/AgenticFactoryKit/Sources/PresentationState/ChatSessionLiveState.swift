// ABOUTME: PresentationState/ChatSessionLiveState.swift
// ROLE: Изолированный per-session буфер живого состояния хода диалога, стриминга, очереди промптов и фазы Thinking.
// BOUNDARIES: Запрещены импорты SwiftUI, AppKit и Engine*; хранит только реактивные value-поля для [UUID: ChatSessionLiveState].
// CONTEXT: Обеспечивает мгновенное переключение между чатами в ChatSessionStore без утечки спиннеров, очереди, текста и ошибок.

package import Domain
package import Foundation

/// Живое состояние выполнения хода, стриминга, очереди промптов, оверлеев и бейджей безопасности для конкретной
/// чат-сессии.
package struct ChatSessionLiveState: Equatable, Sendable {
    package var isTurnInFlight: Bool
    package var turnStartedAt: Date?
    package var streamingAssistantText: String
    package var streamingReasoningText: String
    package var activeModuleSlot: AgentModelModuleKind?
    package var liveStreamingSteps: [ConversationAgentStepItem]
    package var liveActorActivities: [ChatLiveActorActivity]
    package var pendingUndoConfirmation: ConversationUndoConfirmationState?
    package var pendingLearnProposal: HarnessLearnProposal?
    package var activeSandboxContourBadge: ActiveSandboxContourBadge
    package var blockedSecurityEventsCount: Int
    package var queuedPrompts: [QueuedPromptItem]
    package var isQueuePaused: Bool
    package var activeUserMessageID: UUID?
    package var pendingOptimisticUserMessageID: UUID?
    package var thinkingActorsByCode: [String: ChatActorThinkingState]
    package var streamingResponsesByActorCode: [String: ChatActorStreamingState]
    package var streamingActorTag: AgentActorTag?

    package init(
        isTurnInFlight: Bool = false,
        turnStartedAt: Date? = nil,
        streamingAssistantText: String = "",
        streamingReasoningText: String = "",
        activeModuleSlot: AgentModelModuleKind? = nil,
        liveStreamingSteps: [ConversationAgentStepItem] = [],
        liveActorActivities: [ChatLiveActorActivity] = [],
        pendingUndoConfirmation: ConversationUndoConfirmationState? = nil,
        pendingLearnProposal: HarnessLearnProposal? = nil,
        activeSandboxContourBadge: ActiveSandboxContourBadge = .initial,
        blockedSecurityEventsCount: Int = 0,
        queuedPrompts: [QueuedPromptItem] = [],
        isQueuePaused: Bool = false,
        activeUserMessageID: UUID? = nil,
        pendingOptimisticUserMessageID: UUID? = nil,
        thinkingActorsByCode: [String: ChatActorThinkingState] = [:],
        streamingResponsesByActorCode: [String: ChatActorStreamingState] = [:],
        streamingActorTag: AgentActorTag? = nil
    ) {
        self.isTurnInFlight = isTurnInFlight
        self.turnStartedAt = turnStartedAt
        self.streamingAssistantText = streamingAssistantText
        self.streamingReasoningText = streamingReasoningText
        self.activeModuleSlot = activeModuleSlot
        self.liveStreamingSteps = liveStreamingSteps
        self.liveActorActivities = liveActorActivities
        self.pendingUndoConfirmation = pendingUndoConfirmation
        self.pendingLearnProposal = pendingLearnProposal
        self.activeSandboxContourBadge = activeSandboxContourBadge
        self.blockedSecurityEventsCount = blockedSecurityEventsCount
        self.queuedPrompts = queuedPrompts
        self.isQueuePaused = isQueuePaused
        self.activeUserMessageID = activeUserMessageID
        self.pendingOptimisticUserMessageID = pendingOptimisticUserMessageID
        self.thinkingActorsByCode = thinkingActorsByCode
        self.streamingResponsesByActorCode = streamingResponsesByActorCode
        self.streamingActorTag = streamingActorTag
    }

    /// Начальное чистое состояние сессии без активного хода.
    package static let idle = ChatSessionLiveState()

    /// Сбрасывает эфемерные поля стриминга текущего хода, сохраняя очередь, паузу, бейдж песочницы и отложенные
    /// предложения.
    package mutating func resetStreaming() {
        isTurnInFlight = false
        turnStartedAt = nil
        streamingAssistantText = ""
        streamingReasoningText = ""
        activeModuleSlot = nil
        liveStreamingSteps = []
        liveActorActivities = []
        activeUserMessageID = nil
        pendingOptimisticUserMessageID = nil
        thinkingActorsByCode = [:]
        streamingResponsesByActorCode = [:]
        streamingActorTag = nil
    }
}
