// ABOUTME: PresentationState/ChatSessionLiveState.swift
// ROLE: Изолированный per-session буфер живого состояния хода диалога, стриминга, очереди промптов и фазы Thinking.
// BOUNDARIES: Запрещены импорты SwiftUI, AppKit и Engine*; хранит только реактивные value-поля для [UUID: ChatSessionLiveState].
// CONTEXT: Обеспечивает мгновенное переключение между чатами в ChatSessionStore без утечки спиннеров, очереди, текста и ошибок.

package import Domain
package import Foundation

/// Хронологический элемент активного хода в конвейерной ленте (`текст` или `шаги`).
package enum ChatLiveTimelineEntry: Identifiable, Sendable, Equatable {
    case text(id: UUID, actorTag: AgentActorTag, actorRoleTitle: String?, text: String)
    case steps(id: UUID, actorTag: AgentActorTag, items: [ConversationAgentStepItem])

    package var id: UUID {
        switch self {
        case let .text(id, _, _, _), let .steps(id, _, _):
            id
        }
    }

    package var actorTag: AgentActorTag {
        switch self {
        case let .text(_, actorTag, _, _), let .steps(_, actorTag, _):
            actorTag
        }
    }
}

/// Живое состояние выполнения хода, стриминга, очереди промптов, оверлеев и бейджей безопасности для конкретной
/// чат-сессии.
package struct ChatSessionLiveState: Equatable, Sendable {
    package var isTurnInFlight: Bool
    package var turnStartedAt: Date?
    package var streamingReasoningText: String
    package var activeModuleSlot: AgentModelModuleKind?
    package var liveStreamingSteps: [ConversationAgentStepItem]
    package var liveTimelineEntries: [ChatLiveTimelineEntry]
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

    package init(
        isTurnInFlight: Bool = false,
        turnStartedAt: Date? = nil,
        streamingReasoningText: String = "",
        activeModuleSlot: AgentModelModuleKind? = nil,
        liveStreamingSteps: [ConversationAgentStepItem] = [],
        liveTimelineEntries: [ChatLiveTimelineEntry] = [],
        liveActorActivities: [ChatLiveActorActivity] = [],
        pendingUndoConfirmation: ConversationUndoConfirmationState? = nil,
        pendingLearnProposal: HarnessLearnProposal? = nil,
        activeSandboxContourBadge: ActiveSandboxContourBadge = .initial,
        blockedSecurityEventsCount: Int = 0,
        queuedPrompts: [QueuedPromptItem] = [],
        isQueuePaused: Bool = false,
        activeUserMessageID: UUID? = nil,
        pendingOptimisticUserMessageID: UUID? = nil,
        thinkingActorsByCode: [String: ChatActorThinkingState] = [:]
    ) {
        self.isTurnInFlight = isTurnInFlight
        self.turnStartedAt = turnStartedAt
        self.streamingReasoningText = streamingReasoningText
        self.activeModuleSlot = activeModuleSlot
        self.liveStreamingSteps = liveStreamingSteps
        self.liveTimelineEntries = liveTimelineEntries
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
    }

    /// Единая проекция непустых потоковых ответов по акторам из `liveTimelineEntries` (SSOT).
    package var streamingResponses: [ChatActorStreamingState] {
        var orderedCodes: [String] = []
        var byCode: [String: ChatActorStreamingState] = [:]
        for entry in liveTimelineEntries {
            guard case let .text(_, actorTag, actorRoleTitle, text) = entry,
                  text.trimmedNonEmpty != nil else { continue }
            if var existing = byCode[actorTag.code] {
                existing.text += "\n\n" + text
                byCode[actorTag.code] = existing
            } else {
                orderedCodes.append(actorTag.code)
                byCode[actorTag.code] = ChatActorStreamingState(
                    actorTag: actorTag,
                    actorRoleTitle: actorRoleTitle ?? actorTag.defaultRoleTitle,
                    text: text,
                    startedAt: .distantPast
                )
            }
        }
        return orderedCodes.compactMap { byCode[$0] }
    }

    /// Единая точка истины (SSOT) для текущего актора, отдающего непустой потоковый ответ.
    package var streamingActorTag: AgentActorTag? {
        streamingResponses.last?.actorTag
    }

    /// Единая точка истины (SSOT) для текста активного потокового ответа.
    package var streamingAssistantText: String {
        streamingResponses.last?.text ?? ""
    }

    /// Начальное чистое состояние сессии без активного хода.
    package static let idle = ChatSessionLiveState()

    /// Сбрасывает эфемерные поля стриминга текущего хода, сохраняя очередь, паузу, бейдж песочницы и отложенные
    /// предложения.
    package mutating func resetStreaming() {
        isTurnInFlight = false
        turnStartedAt = nil
        streamingReasoningText = ""
        activeModuleSlot = nil
        liveStreamingSteps = []
        liveTimelineEntries = []
        liveActorActivities = []
        activeUserMessageID = nil
        pendingOptimisticUserMessageID = nil
        thinkingActorsByCode = [:]
    }
}
