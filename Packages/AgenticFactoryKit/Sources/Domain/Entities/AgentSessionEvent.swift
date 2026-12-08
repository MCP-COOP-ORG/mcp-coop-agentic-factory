// ABOUTME: Domain/Entities/AgentSessionEvent.swift
// ROLE: Атомарные события журнала сессии агента (AgentSessionEvent), полезная нагрузка и запись лога рантайма.
// BOUNDARIES: Запрещены файловый ввод-вывод JSONLSessionEventStore и UI-модели инспектора.
// CONTEXT: Каноническая схема событий сессионного журнала для персистентности и шины событий.

package import Foundation

/// Сериализуемая запись диагностического лога рантайма внутри сессионного журнала событий.
package struct AgentRuntimeLogRecord: Identifiable, Sendable, Equatable, Hashable, Codable {
    package let id: UUID
    package let level: AgentLogLevel
    package let actorTag: AgentInstanceID
    package let message: String
    package let timestamp: Date
    package let turnID: UUID?
    package let category: AgentLogCategory
    package let diagnosticCode: RuntimeDiagnosticCode?
    package let details: String?
    package let durationMilliseconds: Int?

    package init(
        id: UUID = UUID(),
        level: AgentLogLevel,
        actorTag: AgentInstanceID,
        message: String,
        timestamp: Date = Date(),
        turnID: UUID? = nil,
        category: AgentLogCategory = .general,
        diagnosticCode: RuntimeDiagnosticCode? = nil,
        details: String? = nil,
        durationMilliseconds: Int? = nil
    ) {
        self.id = id
        self.level = level
        self.actorTag = actorTag
        self.message = message
        self.timestamp = timestamp
        self.turnID = turnID
        self.category = category
        self.diagnosticCode = diagnosticCode
        self.details = details
        self.durationMilliseconds = durationMilliseconds
    }
}

/// Тип полезной нагрузки события сессионного журнала и шины событий.
package enum AgentSessionEventPayload: Sendable, Equatable, Hashable {
    case sessionStarted(authority: WorkspaceAuthority)
    case hookExecuted(decision: AgentHookDecision, durationMilliseconds: Int)
    case userPromptSubmitted(
        promptPreview: String,
        blobReference: SessionBlobReference?,
        attachments: [AgentArtifactItem] = [],
        slashCommandSlug: String? = nil,
        mentions: [AtMentionAttachment] = []
    )
    case agentResponseEmitted(
        responsePreview: String,
        blobReference: SessionBlobReference?,
        steps: [ConversationAgentStepItem] = [],
        totalDurationMilliseconds: Int? = nil,
        hasFileChangesInTurn: Bool = false,
        grillQuestion: InteractiveGrillQuestionPayload? = nil,
        hasActionablePlan: Bool = false,
        actorRoleTitle: String? = nil,
        interactiveOutcome: ConversationInteractiveOutcome? = nil,
        timelineSegments: [ConversationTimelineSegment] = []
    )
    case subagentSpawned(contextSlice: SubagentContextSlice)
    case subagentStateChanged(state: SubagentLifecycleState, resetMemory: Bool)
    case agentSpawned(agent: AgentInstanceDescriptor)
    case agentDismissed(agentID: AgentInstanceID)
    case handoffPublished(projection: HandoffChipProjection)
    case squadPlanUpdated(roster: SquadPlanRoster)
    case logEmitted(record: AgentRuntimeLogRecord)
    case fileChanged(directoryPath: String, fileName: String, kind: AgentChangeKind, addedLines: Int, deletedLines: Int)
    case artifactProduced(
        fileName: String,
        kind: AgentArtifactKind,
        artifactFilePath: String? = nil,
        byteCount: Int = 0,
        sha256Hex: String? = nil
    )
    case artifactRemoved(fileName: String, kind: AgentArtifactKind)
    case cognitiveBranchTurnRecorded(
        module: AgentModelModuleKind,
        requestPreview: String,
        requestBlobReference: SessionBlobReference? = nil,
        responsePreview: String,
        responseBlobReference: SessionBlobReference? = nil
    )
    case contextCompacted(summary: ContextCompactionSummaryMetadata)
    case agentTurnRated(targetMessageID: UUID, rating: AgentTurnTaskRating?)
    case turnFailedOrCancelled(userEventID: UUID?, error: ConversationTurnErrorInfo)
    case stickyModeChanged(mode: SessionStickySlashMode?)
}

/// Неизменяемый конверт события сессии агента, сохраняемый в формате JSONL.
package struct AgentSessionEvent: Identifiable, Sendable, Equatable, Hashable, Codable {
    package let id: UUID
    package let sessionID: UUID
    package let actorTag: AgentInstanceID
    package let timestamp: Date
    package let payload: AgentSessionEventPayload

    package init(
        id: UUID = UUID(),
        sessionID: UUID,
        actorTag: AgentInstanceID,
        timestamp: Date = Date(),
        payload: AgentSessionEventPayload
    ) {
        self.id = id
        self.sessionID = sessionID
        self.actorTag = actorTag
        self.timestamp = timestamp
        self.payload = payload
    }
}
