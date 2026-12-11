// ABOUTME: Domain/ValueObjects/RuntimeDomainEvent.swift
// ROLE: Унифицированные типизированные события домена рантайма и живых дельт хода агента.
// BOUNDARIES: Чистый Domain value-type; запрещены UI, SwiftUI, @MainActor и импорты Engine-слоёв.
// CONTEXT: Единый контракт потока событий между AgentEventBus, AgentKernel и подписчиками PresentationState.

package import Foundation

/// Эфемерные живые дельты исполнения текущего хода агента для потокового обновления UI.
package enum TurnLiveDeltaEvent: Sendable, Equatable {
    case activeModuleChanged(actorTag: AgentActorTag, moduleKind: AgentModelModuleKind)
    case chunkEmitted(actorTag: AgentActorTag, text: String)
    case partialStepReset(actorTag: AgentActorTag)
    case stepStarted(actorTag: AgentActorTag, step: ConversationAgentStepItem)
    case stepCompleted(actorTag: AgentActorTag, step: ConversationAgentStepItem)
    case telemetryUpdated(summary: AgentTelemetryTurnSummary?)
}

/// Унифицированный поток доменных событий рантайма, объединяющий персистентные и эфемерные каналы.
package enum RuntimeDomainEvent: Sendable, Equatable {
    case sessionEvent(AgentSessionEvent)
    case turnDelta(sessionID: UUID, delta: TurnLiveDeltaEvent)
    case contextQueryPulse(ContextGraphQueryPulseEvent)
    case modelRateLimit(LLMProviderRateLimitSnapshot)
    case securityAudit(SecurityAuditEvent)
    case lessonCandidateProposed(sessionID: UUID, candidate: ProjectLessonRecord)
    case ambientRoutineStatusChanged(projectID: UUID, status: AmbientRoutineStatus)
    case speculativeRaceUpdated(sessionID: UUID, outcome: SpeculativeRaceOutcome)
}
