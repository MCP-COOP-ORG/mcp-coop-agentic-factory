// ABOUTME: Domain/Entities/AgentSessionEvent.swift
// ROLE: Атомарные события журнала сессии агента (AgentSessionEvent), полезная нагрузка и запись лога рантайма.
// BOUNDARIES: Запрещены файловый ввод-вывод JSONLSessionEventStore и UI-модели инспектора.
// CONTEXT: Каноническая схема событий сессионного журнала в модуле Domain пакета AgenticFactoryKit.

package import Foundation

/// Сериализуемая запись диагностического лога рантайма внутри сессионного журнала событий.
package struct AgentRuntimeLogRecord: Identifiable, Sendable, Equatable, Hashable, Codable {
    package let id: UUID
    package let level: AgentLogLevel
    package let actorTag: AgentActorTag
    package let message: String
    package let timestamp: Date
    package let turnID: UUID?
    package let category: AgentLogCategory
    package let diagnosticCode: RuntimeDiagnosticCode?
    package let details: String?
    package let durationMilliseconds: Int?

    private enum CodingKeys: String, CodingKey {
        case id
        case level
        case actorTag
        case message
        case timestamp
        case turnID
        case category
        case diagnosticCode
        case details
        case durationMilliseconds
    }

    package init(
        id: UUID = UUID(),
        level: AgentLogLevel,
        actorTag: AgentActorTag,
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

    package init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.level = try container.decode(AgentLogLevel.self, forKey: .level)
        self.actorTag = try container.decode(AgentActorTag.self, forKey: .actorTag)
        self.message = try container.decode(String.self, forKey: .message)
        self.timestamp = try container.decode(Date.self, forKey: .timestamp)
        self.turnID = try container.decodeIfPresent(UUID.self, forKey: .turnID)
        self.category = try container.decodeIfPresent(AgentLogCategory.self, forKey: .category) ?? .general
        self.diagnosticCode = try container.decodeIfPresent(RuntimeDiagnosticCode.self, forKey: .diagnosticCode)
        self.details = try container.decodeIfPresent(String.self, forKey: .details)
        self.durationMilliseconds = try container.decodeIfPresent(Int.self, forKey: .durationMilliseconds)
    }
}

/// Токены описаний полезной нагрузки событий сессии агента.
package enum AgentSessionEventTokens: Sendable {
    package static let unknownPayloadErrorDescription = "Unknown AgentSessionEventPayload case"
}

/// Тип полезной нагрузки события сессионного журнала и шины событий.
package enum AgentSessionEventPayload: Sendable, Equatable, Hashable, Codable {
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
        interactiveOutcome: ConversationInteractiveOutcome? = nil
    )
    case subagentSpawned(contextSlice: SubagentContextSlice)
    case subagentStateChanged(state: SubagentLifecycleState, resetMemory: Bool)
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

    private enum CodingKeys: String, CodingKey {
        case sessionStarted
        case hookExecuted
        case userPromptSubmitted
        case agentResponseEmitted
        case subagentSpawned
        case subagentStateChanged
        case logEmitted
        case fileChanged
        case artifactProduced
        case artifactRemoved
        case cognitiveBranchTurnRecorded
        case contextCompacted
        case agentTurnRated
    }

    private enum SessionStartedKeys: String, CodingKey {
        case authority
    }

    private enum HookExecutedKeys: String, CodingKey {
        case decision
        case durationMilliseconds
    }

    private enum UserPromptSubmittedKeys: String, CodingKey {
        case promptPreview
        case blobReference
        case attachments
        case slashCommandSlug
        case mentions
    }

    private enum AgentResponseEmittedKeys: String, CodingKey {
        case responsePreview
        case blobReference
        case steps
        case totalDurationMilliseconds
        case hasFileChangesInTurn
        case grillQuestion
        case hasActionablePlan
        case actorRoleTitle
        case interactiveOutcome
    }

    private enum SubagentSpawnedKeys: String, CodingKey {
        case contextSlice
    }

    private enum SubagentStateChangedKeys: String, CodingKey {
        case state
        case resetMemory
    }

    private enum LogEmittedKeys: String, CodingKey {
        case record
    }

    private enum FileChangedKeys: String, CodingKey {
        case directoryPath
        case fileName
        case kind
        case addedLines
        case deletedLines
    }

    private enum ArtifactProducedKeys: String, CodingKey {
        case fileName
        case kind
        case artifactFilePath
        case byteCount
        case sha256Hex
    }

    private enum ArtifactRemovedKeys: String, CodingKey {
        case fileName
        case kind
    }

    private enum CognitiveBranchTurnRecordedKeys: String, CodingKey {
        case module
        case requestPreview
        case requestBlobReference
        case responsePreview
        case responseBlobReference
    }

    private enum ContextCompactedKeys: String, CodingKey {
        case summary
    }

    private enum AgentTurnRatedKeys: String, CodingKey {
        case targetMessageID
        case rating
    }

    package func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case let .sessionStarted(authority):
            var nested = container.nestedContainer(keyedBy: SessionStartedKeys.self, forKey: .sessionStarted)
            try nested.encode(authority, forKey: .authority)

        case let .hookExecuted(decision, durationMilliseconds):
            var nested = container.nestedContainer(keyedBy: HookExecutedKeys.self, forKey: .hookExecuted)
            try nested.encode(decision, forKey: .decision)
            try nested.encode(durationMilliseconds, forKey: .durationMilliseconds)

        case let .userPromptSubmitted(promptPreview, blobReference, attachments, slashCommandSlug, mentions):
            var nested = container.nestedContainer(keyedBy: UserPromptSubmittedKeys.self, forKey: .userPromptSubmitted)
            try nested.encode(promptPreview, forKey: .promptPreview)
            try nested.encodeIfPresent(blobReference, forKey: .blobReference)
            if !attachments.isEmpty {
                try nested.encode(attachments, forKey: .attachments)
            }
            try nested.encodeIfPresent(slashCommandSlug, forKey: .slashCommandSlug)
            if !mentions.isEmpty {
                try nested.encode(mentions, forKey: .mentions)
            }

        case let .agentResponseEmitted(
            responsePreview,
            blobReference,
            steps,
            totalDurationMilliseconds,
            hasFileChangesInTurn,
            grillQuestion,
            hasActionablePlan,
            actorRoleTitle,
            interactiveOutcome
        ):
            var nested = container.nestedContainer(
                keyedBy: AgentResponseEmittedKeys.self,
                forKey: .agentResponseEmitted
            )
            try nested.encode(responsePreview, forKey: .responsePreview)
            try nested.encodeIfPresent(blobReference, forKey: .blobReference)
            if !steps.isEmpty {
                try nested.encode(steps, forKey: .steps)
            }
            try nested.encodeIfPresent(totalDurationMilliseconds, forKey: .totalDurationMilliseconds)
            if hasFileChangesInTurn {
                try nested.encode(hasFileChangesInTurn, forKey: .hasFileChangesInTurn)
            }
            try nested.encodeIfPresent(grillQuestion, forKey: .grillQuestion)
            if hasActionablePlan {
                try nested.encode(hasActionablePlan, forKey: .hasActionablePlan)
            }
            try nested.encodeIfPresent(actorRoleTitle, forKey: .actorRoleTitle)
            try nested.encodeIfPresent(interactiveOutcome, forKey: .interactiveOutcome)

        case let .subagentSpawned(contextSlice):
            var nested = container.nestedContainer(keyedBy: SubagentSpawnedKeys.self, forKey: .subagentSpawned)
            try nested.encode(contextSlice, forKey: .contextSlice)

        case let .subagentStateChanged(state, resetMemory):
            var nested = container.nestedContainer(
                keyedBy: SubagentStateChangedKeys.self,
                forKey: .subagentStateChanged
            )
            try nested.encode(state, forKey: .state)
            if resetMemory {
                try nested.encode(resetMemory, forKey: .resetMemory)
            }

        case let .logEmitted(record):
            var nested = container.nestedContainer(keyedBy: LogEmittedKeys.self, forKey: .logEmitted)
            try nested.encode(record, forKey: .record)

        case let .fileChanged(directoryPath, fileName, kind, addedLines, deletedLines):
            var nested = container.nestedContainer(keyedBy: FileChangedKeys.self, forKey: .fileChanged)
            try nested.encode(directoryPath, forKey: .directoryPath)
            try nested.encode(fileName, forKey: .fileName)
            try nested.encode(kind, forKey: .kind)
            try nested.encode(addedLines, forKey: .addedLines)
            try nested.encode(deletedLines, forKey: .deletedLines)

        case let .artifactProduced(fileName, kind, artifactFilePath, byteCount, sha256Hex):
            var nested = container.nestedContainer(keyedBy: ArtifactProducedKeys.self, forKey: .artifactProduced)
            try nested.encode(fileName, forKey: .fileName)
            try nested.encode(kind, forKey: .kind)
            try nested.encodeIfPresent(artifactFilePath, forKey: .artifactFilePath)
            try nested.encode(byteCount, forKey: .byteCount)
            try nested.encodeIfPresent(sha256Hex, forKey: .sha256Hex)

        case let .artifactRemoved(fileName, kind):
            var nested = container.nestedContainer(keyedBy: ArtifactRemovedKeys.self, forKey: .artifactRemoved)
            try nested.encode(fileName, forKey: .fileName)
            try nested.encode(kind, forKey: .kind)

        case let .cognitiveBranchTurnRecorded(module, requestPreview, requestBlobRef, responsePreview, responseBlobRef):
            var nested = container.nestedContainer(
                keyedBy: CognitiveBranchTurnRecordedKeys.self,
                forKey: .cognitiveBranchTurnRecorded
            )
            try nested.encode(module, forKey: .module)
            try nested.encode(requestPreview, forKey: .requestPreview)
            try nested.encodeIfPresent(requestBlobRef, forKey: .requestBlobReference)
            try nested.encode(responsePreview, forKey: .responsePreview)
            try nested.encodeIfPresent(responseBlobRef, forKey: .responseBlobReference)

        case let .contextCompacted(summary):
            var nested = container.nestedContainer(keyedBy: ContextCompactedKeys.self, forKey: .contextCompacted)
            try nested.encode(summary, forKey: .summary)

        case let .agentTurnRated(targetMessageID, rating):
            var nested = container.nestedContainer(keyedBy: AgentTurnRatedKeys.self, forKey: .agentTurnRated)
            try nested.encode(targetMessageID, forKey: .targetMessageID)
            try nested.encodeIfPresent(rating, forKey: .rating)
        }
    }

    package init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        if container.contains(.sessionStarted) {
            let nested = try container.nestedContainer(keyedBy: SessionStartedKeys.self, forKey: .sessionStarted)
            let authority = try nested.decode(WorkspaceAuthority.self, forKey: .authority)
            self = .sessionStarted(authority: authority)
        } else if container.contains(.hookExecuted) {
            let nested = try container.nestedContainer(keyedBy: HookExecutedKeys.self, forKey: .hookExecuted)
            let decision = try nested.decode(AgentHookDecision.self, forKey: .decision)
            let duration = try nested.decode(Int.self, forKey: .durationMilliseconds)
            self = .hookExecuted(decision: decision, durationMilliseconds: duration)
        } else if container.contains(.userPromptSubmitted) {
            let nested = try container.nestedContainer(
                keyedBy: UserPromptSubmittedKeys.self,
                forKey: .userPromptSubmitted
            )
            let promptPreview = try nested.decode(String.self, forKey: .promptPreview)
            let blobReference = try nested.decodeIfPresent(SessionBlobReference.self, forKey: .blobReference)
            let attachments = try nested.decodeIfPresent([AgentArtifactItem].self, forKey: .attachments) ?? []
            let slashCommandSlug = try nested.decodeIfPresent(String.self, forKey: .slashCommandSlug)
            let mentions = try nested.decodeIfPresent([AtMentionAttachment].self, forKey: .mentions) ?? []
            self = .userPromptSubmitted(
                promptPreview: promptPreview,
                blobReference: blobReference,
                attachments: attachments,
                slashCommandSlug: slashCommandSlug,
                mentions: mentions
            )
        } else if container.contains(.agentResponseEmitted) {
            let nested = try container.nestedContainer(
                keyedBy: AgentResponseEmittedKeys.self,
                forKey: .agentResponseEmitted
            )
            let responsePreview = try nested.decode(String.self, forKey: .responsePreview)
            let blobReference = try nested.decodeIfPresent(SessionBlobReference.self, forKey: .blobReference)
            let steps = try nested.decodeIfPresent([ConversationAgentStepItem].self, forKey: .steps) ?? []
            let totalDuration = try nested.decodeIfPresent(Int.self, forKey: .totalDurationMilliseconds)
            let hasFileChanges = try nested.decodeIfPresent(Bool.self, forKey: .hasFileChangesInTurn) ?? false
            let grillQuestion = try nested.decodeIfPresent(InteractiveGrillQuestionPayload.self, forKey: .grillQuestion)
            let hasActionablePlan = try nested.decodeIfPresent(Bool.self, forKey: .hasActionablePlan) ?? false
            let actorRoleTitle = try nested.decodeIfPresent(String.self, forKey: .actorRoleTitle)
            let interactiveOutcome = try nested.decodeIfPresent(
                ConversationInteractiveOutcome.self,
                forKey: .interactiveOutcome
            )
            self = .agentResponseEmitted(
                responsePreview: responsePreview,
                blobReference: blobReference,
                steps: steps,
                totalDurationMilliseconds: totalDuration,
                hasFileChangesInTurn: hasFileChanges,
                grillQuestion: grillQuestion,
                hasActionablePlan: hasActionablePlan,
                actorRoleTitle: actorRoleTitle,
                interactiveOutcome: interactiveOutcome
            )
        } else if container.contains(.subagentSpawned) {
            let nested = try container.nestedContainer(keyedBy: SubagentSpawnedKeys.self, forKey: .subagentSpawned)
            let contextSlice = try nested.decode(SubagentContextSlice.self, forKey: .contextSlice)
            self = .subagentSpawned(contextSlice: contextSlice)
        } else if container.contains(.subagentStateChanged) {
            let nested = try container.nestedContainer(
                keyedBy: SubagentStateChangedKeys.self,
                forKey: .subagentStateChanged
            )
            let state = try nested.decode(SubagentLifecycleState.self, forKey: .state)
            let resetMemory = try nested.decodeIfPresent(Bool.self, forKey: .resetMemory) ?? false
            self = .subagentStateChanged(state: state, resetMemory: resetMemory)
        } else if container.contains(.logEmitted) {
            let nested = try container.nestedContainer(keyedBy: LogEmittedKeys.self, forKey: .logEmitted)
            let record = try nested.decode(AgentRuntimeLogRecord.self, forKey: .record)
            self = .logEmitted(record: record)
        } else if container.contains(.fileChanged) {
            let nested = try container.nestedContainer(keyedBy: FileChangedKeys.self, forKey: .fileChanged)
            let directoryPath = try nested.decode(String.self, forKey: .directoryPath)
            let fileName = try nested.decode(String.self, forKey: .fileName)
            let kind = try nested.decode(AgentChangeKind.self, forKey: .kind)
            let addedLines = try nested.decode(Int.self, forKey: .addedLines)
            let deletedLines = try nested.decode(Int.self, forKey: .deletedLines)
            self = .fileChanged(
                directoryPath: directoryPath,
                fileName: fileName,
                kind: kind,
                addedLines: addedLines,
                deletedLines: deletedLines
            )
        } else if container.contains(.artifactProduced) {
            let nested = try container.nestedContainer(keyedBy: ArtifactProducedKeys.self, forKey: .artifactProduced)
            let fileName = try nested.decode(String.self, forKey: .fileName)
            let kind = try nested.decode(AgentArtifactKind.self, forKey: .kind)
            let artifactFilePath = try nested.decodeIfPresent(String.self, forKey: .artifactFilePath)
            let byteCount = try nested.decodeIfPresent(Int.self, forKey: .byteCount) ?? 0
            let sha256Hex = try nested.decodeIfPresent(String.self, forKey: .sha256Hex)
            self = .artifactProduced(
                fileName: fileName,
                kind: kind,
                artifactFilePath: artifactFilePath,
                byteCount: byteCount,
                sha256Hex: sha256Hex
            )
        } else if container.contains(.artifactRemoved) {
            let nested = try container.nestedContainer(keyedBy: ArtifactRemovedKeys.self, forKey: .artifactRemoved)
            let fileName = try nested.decode(String.self, forKey: .fileName)
            let kind = try nested.decode(AgentArtifactKind.self, forKey: .kind)
            self = .artifactRemoved(fileName: fileName, kind: kind)
        } else if container.contains(.cognitiveBranchTurnRecorded) {
            let nested = try container.nestedContainer(
                keyedBy: CognitiveBranchTurnRecordedKeys.self,
                forKey: .cognitiveBranchTurnRecorded
            )
            let module = try nested.decode(AgentModelModuleKind.self, forKey: .module)
            let requestPreview = try nested.decode(String.self, forKey: .requestPreview)
            let requestBlobRef = try nested.decodeIfPresent(SessionBlobReference.self, forKey: .requestBlobReference)
            let responsePreview = try nested.decode(String.self, forKey: .responsePreview)
            let responseBlobRef = try nested.decodeIfPresent(SessionBlobReference.self, forKey: .responseBlobReference)
            self = .cognitiveBranchTurnRecorded(
                module: module,
                requestPreview: requestPreview,
                requestBlobReference: requestBlobRef,
                responsePreview: responsePreview,
                responseBlobReference: responseBlobRef
            )
        } else if container.contains(.contextCompacted) {
            let nested = try container.nestedContainer(keyedBy: ContextCompactedKeys.self, forKey: .contextCompacted)
            let summary = try nested.decode(ContextCompactionSummaryMetadata.self, forKey: .summary)
            self = .contextCompacted(summary: summary)
        } else if container.contains(.agentTurnRated) {
            let nested = try container.nestedContainer(keyedBy: AgentTurnRatedKeys.self, forKey: .agentTurnRated)
            let targetMessageID = try nested.decode(UUID.self, forKey: .targetMessageID)
            let rating = try nested.decodeIfPresent(AgentTurnTaskRating.self, forKey: .rating)
            self = .agentTurnRated(targetMessageID: targetMessageID, rating: rating)
        } else {
            throw DecodingError.dataCorrupted(
                DecodingError.Context(
                    codingPath: decoder.codingPath,
                    debugDescription: AgentSessionEventTokens.unknownPayloadErrorDescription
                )
            )
        }
    }
}

/// Неизменяемый конверт события сессии агента, сохраняемый в формате JSONL.
package struct AgentSessionEvent: Identifiable, Sendable, Equatable, Hashable, Codable {
    package let id: UUID
    package let sessionID: UUID
    package let actorTag: AgentActorTag
    package let timestamp: Date
    package let payload: AgentSessionEventPayload

    package init(
        id: UUID = UUID(),
        sessionID: UUID,
        actorTag: AgentActorTag,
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
