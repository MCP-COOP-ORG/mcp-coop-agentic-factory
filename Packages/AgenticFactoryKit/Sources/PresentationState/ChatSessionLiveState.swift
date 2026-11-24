// ABOUTME: PresentationState/ChatSessionLiveState.swift
// ROLE: Изолированный per-session буфер живого состояния хода диалога, стриминга и интерактивов.
// BOUNDARIES: Запрещены импорты SwiftUI, AppKit и Engine*; хранит только реактивные value-поля для [UUID: ChatSessionLiveState].
// CONTEXT: Обеспечивает мгновенное переключение между чатами в ChatSessionStore без утечки спиннеров, текста и ошибок.

package import Domain
package import Foundation

/// Живое состояние выполнения хода, стриминга, оверлеев и бейджей безопасности для конкретной чат-сессии.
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
    package var lastErrorMessage: String?
    package var activeSandboxContourBadge: ActiveSandboxContourBadge
    package var blockedSecurityEventsCount: Int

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
        lastErrorMessage: String? = nil,
        activeSandboxContourBadge: ActiveSandboxContourBadge = .initial,
        blockedSecurityEventsCount: Int = 0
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
        self.lastErrorMessage = lastErrorMessage
        self.activeSandboxContourBadge = activeSandboxContourBadge
        self.blockedSecurityEventsCount = blockedSecurityEventsCount
    }

    /// Начальное чистое состояние сессии без активного хода.
    package static let idle = ChatSessionLiveState()

    /// Сбрасывает эфемерные поля стриминга хода, сохраняя бейдж песочницы, счётчик угроз и отложенные предложения.
    package mutating func resetStreaming() {
        isTurnInFlight = false
        turnStartedAt = nil
        streamingAssistantText = ""
        streamingReasoningText = ""
        activeModuleSlot = nil
        liveStreamingSteps = []
        liveActorActivities = []
    }
}
