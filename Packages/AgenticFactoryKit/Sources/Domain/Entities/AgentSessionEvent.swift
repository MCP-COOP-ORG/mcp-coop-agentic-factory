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
enum AgentSessionEventTokens: Sendable {
    static let unknownPayloadErrorDescription = "Unknown AgentSessionEventPayload case"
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
        case sessionStarted, hookExecuted, userPromptSubmitted, agentResponseEmitted
        case subagentSpawned, subagentStateChanged, logEmitted
        case fileChanged, artifactProduced, artifactRemoved
        case cognitiveBranchTurnRecorded, contextCompacted, agentTurnRated
    }

    private enum SessionStartedKeys: String, CodingKey { case authority }
    private enum HookExecutedKeys: String, CodingKey { case decision, durationMilliseconds }
    private enum UserPromptSubmittedKeys: String, CodingKey {
        case promptPreview, blobReference, attachments, slashCommandSlug, mentions
    }

    private enum AgentResponseEmittedKeys: String, CodingKey {
        case responsePreview, blobReference, steps, totalDurationMilliseconds
        case hasFileChangesInTurn, grillQuestion, hasActionablePlan, actorRoleTitle, interactiveOutcome
    }

    private enum SubagentSpawnedKeys: String, CodingKey { case contextSlice }
    private enum SubagentStateChangedKeys: String, CodingKey { case state, resetMemory }
    private enum LogEmittedKeys: String, CodingKey { case record }
    private enum FileChangedKeys: String, CodingKey {
        case directoryPath, fileName, kind, addedLines, deletedLines
    }

    private enum ArtifactProducedKeys: String, CodingKey {
        case fileName, kind, artifactFilePath, byteCount, sha256Hex
    }

    private enum ArtifactRemovedKeys: String, CodingKey { case fileName, kind }
    private enum CognitiveBranchTurnRecordedKeys: String, CodingKey {
        case module, requestPreview, requestBlobReference, responsePreview, responseBlobReference
    }

    private enum ContextCompactedKeys: String, CodingKey { case summary }
    private enum AgentTurnRatedKeys: String, CodingKey { case targetMessageID, rating }

    package func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        if try encodeLifecycleEvent(into: &container) {
            return
        }
        try encodeWorkspaceAndArtifactEvent(into: &container)
    }

    private func encodeLifecycleEvent(into container: inout KeyedEncodingContainer<CodingKeys>) throws -> Bool {
        switch self {
        case let .sessionStarted(authority):
            var nested = container.nestedContainer(keyedBy: SessionStartedKeys.self, forKey: .sessionStarted)
            try nested.encode(authority, forKey: .authority)
        case let .hookExecuted(decision, durationMilliseconds):
            var nested = container.nestedContainer(keyedBy: HookExecutedKeys.self, forKey: .hookExecuted)
            try nested.encode(decision, forKey: .decision)
            try nested.encode(durationMilliseconds, forKey: .durationMilliseconds)
        case let .userPromptSubmitted(promptPreview, blobReference, attachments, slashCommandSlug, mentions):
            try encodeUserPromptSubmitted(
                into: &container, promptPreview: promptPreview, blobReference: blobReference,
                attachments: attachments, slashCommandSlug: slashCommandSlug, mentions: mentions
            )
        case let .agentResponseEmitted(
            responsePreview, blobReference, steps, totalDurationMilliseconds,
            hasFileChangesInTurn, grillQuestion, hasActionablePlan, actorRoleTitle, interactiveOutcome
        ):
            try encodeAgentResponseEmitted(
                into: &container, responsePreview: responsePreview, blobReference: blobReference,
                steps: steps, totalDurationMilliseconds: totalDurationMilliseconds,
                hasFileChangesInTurn: hasFileChangesInTurn, grillQuestion: grillQuestion,
                hasActionablePlan: hasActionablePlan, actorRoleTitle: actorRoleTitle,
                interactiveOutcome: interactiveOutcome
            )
        case let .subagentSpawned(contextSlice):
            var nested = container.nestedContainer(keyedBy: SubagentSpawnedKeys.self, forKey: .subagentSpawned)
            try nested.encode(contextSlice, forKey: .contextSlice)
        case let .subagentStateChanged(state, resetMemory):
            var nested = container.nestedContainer(
                keyedBy: SubagentStateChangedKeys.self, forKey: .subagentStateChanged
            )
            try nested.encode(state, forKey: .state)
            if resetMemory {
                try nested.encode(resetMemory, forKey: .resetMemory)
            }
        case let .logEmitted(record):
            var nested = container.nestedContainer(keyedBy: LogEmittedKeys.self, forKey: .logEmitted)
            try nested.encode(record, forKey: .record)
        default:
            return false
        }
        return true
    }

    private func encodeWorkspaceAndArtifactEvent(into container: inout KeyedEncodingContainer<CodingKeys>) throws {
        switch self {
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
                keyedBy: CognitiveBranchTurnRecordedKeys.self, forKey: .cognitiveBranchTurnRecorded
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
        default:
            break
        }
    }

    // swiftlint:disable:next function_parameter_count
    private func encodeUserPromptSubmitted(
        into container: inout KeyedEncodingContainer<CodingKeys>,
        promptPreview: String,
        blobReference: SessionBlobReference?,
        attachments: [AgentArtifactItem],
        slashCommandSlug: String?,
        mentions: [AtMentionAttachment]
    ) throws {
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
    }

    // swiftlint:disable:next function_parameter_count
    private func encodeAgentResponseEmitted(
        into container: inout KeyedEncodingContainer<CodingKeys>,
        responsePreview: String,
        blobReference: SessionBlobReference?,
        steps: [ConversationAgentStepItem],
        totalDurationMilliseconds: Int?,
        hasFileChangesInTurn: Bool,
        grillQuestion: InteractiveGrillQuestionPayload?,
        hasActionablePlan: Bool,
        actorRoleTitle: String?,
        interactiveOutcome: ConversationInteractiveOutcome?
    ) throws {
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
    }

    package init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let decoded = try Self.decodeLifecycleEvent(from: container) {
            self = decoded
        } else if let decoded = try Self.decodeWorkspaceAndArtifactEvent(from: container) {
            self = decoded
        } else {
            throw DecodingError.dataCorrupted(
                DecodingError.Context(
                    codingPath: decoder.codingPath,
                    debugDescription: AgentSessionEventTokens.unknownPayloadErrorDescription
                )
            )
        }
    }

    private static func decodeLifecycleEvent(
        from container: KeyedDecodingContainer<CodingKeys>
    ) throws -> AgentSessionEventPayload? {
        if container.contains(.sessionStarted) {
            let nested = try container.nestedContainer(keyedBy: SessionStartedKeys.self, forKey: .sessionStarted)
            return try .sessionStarted(authority: nested.decode(WorkspaceAuthority.self, forKey: .authority))
        }
        if container.contains(.hookExecuted) {
            let nested = try container.nestedContainer(keyedBy: HookExecutedKeys.self, forKey: .hookExecuted)
            return try .hookExecuted(
                decision: nested.decode(AgentHookDecision.self, forKey: .decision),
                durationMilliseconds: nested.decode(Int.self, forKey: .durationMilliseconds)
            )
        }
        if container.contains(.userPromptSubmitted) {
            return try decodeUserPromptSubmitted(from: container)
        }
        if container.contains(.agentResponseEmitted) {
            return try decodeAgentResponseEmitted(from: container)
        }
        if container.contains(.subagentSpawned) {
            let nested = try container.nestedContainer(keyedBy: SubagentSpawnedKeys.self, forKey: .subagentSpawned)
            return try .subagentSpawned(contextSlice: nested.decode(SubagentContextSlice.self, forKey: .contextSlice))
        }
        if container.contains(.subagentStateChanged) {
            let nested = try container.nestedContainer(
                keyedBy: SubagentStateChangedKeys.self,
                forKey: .subagentStateChanged
            )
            return try .subagentStateChanged(
                state: nested.decode(SubagentLifecycleState.self, forKey: .state),
                resetMemory: nested.decodeIfPresent(Bool.self, forKey: .resetMemory) ?? false
            )
        }
        if container.contains(.logEmitted) {
            let nested = try container.nestedContainer(keyedBy: LogEmittedKeys.self, forKey: .logEmitted)
            return try .logEmitted(record: nested.decode(AgentRuntimeLogRecord.self, forKey: .record))
        }
        return nil
    }

    private static func decodeWorkspaceAndArtifactEvent(
        from container: KeyedDecodingContainer<CodingKeys>
    ) throws -> AgentSessionEventPayload? {
        if container.contains(.fileChanged) {
            return try decodeFileChanged(from: container)
        }
        if container.contains(.artifactProduced) {
            return try decodeArtifactProduced(from: container)
        }
        if container.contains(.artifactRemoved) {
            let nested = try container.nestedContainer(keyedBy: ArtifactRemovedKeys.self, forKey: .artifactRemoved)
            return try .artifactRemoved(
                fileName: nested.decode(String.self, forKey: .fileName),
                kind: nested.decode(AgentArtifactKind.self, forKey: .kind)
            )
        }
        if container.contains(.cognitiveBranchTurnRecorded) {
            return try decodeCognitiveBranchTurnRecorded(from: container)
        }
        if container.contains(.contextCompacted) {
            let nested = try container.nestedContainer(keyedBy: ContextCompactedKeys.self, forKey: .contextCompacted)
            return try .contextCompacted(
                summary: nested.decode(ContextCompactionSummaryMetadata.self, forKey: .summary)
            )
        }
        if container.contains(.agentTurnRated) {
            let nested = try container.nestedContainer(keyedBy: AgentTurnRatedKeys.self, forKey: .agentTurnRated)
            return try .agentTurnRated(
                targetMessageID: nested.decode(UUID.self, forKey: .targetMessageID),
                rating: nested.decodeIfPresent(AgentTurnTaskRating.self, forKey: .rating)
            )
        }
        return nil
    }

    private static func decodeUserPromptSubmitted(
        from container: KeyedDecodingContainer<CodingKeys>
    ) throws -> AgentSessionEventPayload {
        let nested = try container.nestedContainer(keyedBy: UserPromptSubmittedKeys.self, forKey: .userPromptSubmitted)
        return try .userPromptSubmitted(
            promptPreview: nested.decode(String.self, forKey: .promptPreview),
            blobReference: nested.decodeIfPresent(SessionBlobReference.self, forKey: .blobReference),
            attachments: nested.decodeIfPresent([AgentArtifactItem].self, forKey: .attachments) ?? [],
            slashCommandSlug: nested.decodeIfPresent(String.self, forKey: .slashCommandSlug),
            mentions: nested.decodeIfPresent([AtMentionAttachment].self, forKey: .mentions) ?? []
        )
    }

    private static func decodeAgentResponseEmitted(
        from container: KeyedDecodingContainer<CodingKeys>
    ) throws -> AgentSessionEventPayload {
        let nested = try container.nestedContainer(
            keyedBy: AgentResponseEmittedKeys.self,
            forKey: .agentResponseEmitted
        )
        return try .agentResponseEmitted(
            responsePreview: nested.decode(String.self, forKey: .responsePreview),
            blobReference: nested.decodeIfPresent(SessionBlobReference.self, forKey: .blobReference),
            steps: nested.decodeIfPresent([ConversationAgentStepItem].self, forKey: .steps) ?? [],
            totalDurationMilliseconds: nested.decodeIfPresent(Int.self, forKey: .totalDurationMilliseconds),
            hasFileChangesInTurn: nested.decodeIfPresent(Bool.self, forKey: .hasFileChangesInTurn) ?? false,
            grillQuestion: nested.decodeIfPresent(InteractiveGrillQuestionPayload.self, forKey: .grillQuestion),
            hasActionablePlan: nested.decodeIfPresent(Bool.self, forKey: .hasActionablePlan) ?? false,
            actorRoleTitle: nested.decodeIfPresent(String.self, forKey: .actorRoleTitle),
            interactiveOutcome: nested.decodeIfPresent(
                ConversationInteractiveOutcome.self,
                forKey: .interactiveOutcome
            )
        )
    }

    private static func decodeFileChanged(
        from container: KeyedDecodingContainer<CodingKeys>
    ) throws -> AgentSessionEventPayload {
        let nested = try container.nestedContainer(keyedBy: FileChangedKeys.self, forKey: .fileChanged)
        return try .fileChanged(
            directoryPath: nested.decode(String.self, forKey: .directoryPath),
            fileName: nested.decode(String.self, forKey: .fileName),
            kind: nested.decode(AgentChangeKind.self, forKey: .kind),
            addedLines: nested.decode(Int.self, forKey: .addedLines),
            deletedLines: nested.decode(Int.self, forKey: .deletedLines)
        )
    }

    private static func decodeArtifactProduced(
        from container: KeyedDecodingContainer<CodingKeys>
    ) throws -> AgentSessionEventPayload {
        let nested = try container.nestedContainer(keyedBy: ArtifactProducedKeys.self, forKey: .artifactProduced)
        return try .artifactProduced(
            fileName: nested.decode(String.self, forKey: .fileName),
            kind: nested.decode(AgentArtifactKind.self, forKey: .kind),
            artifactFilePath: nested.decodeIfPresent(String.self, forKey: .artifactFilePath),
            byteCount: nested.decodeIfPresent(Int.self, forKey: .byteCount) ?? 0,
            sha256Hex: nested.decodeIfPresent(String.self, forKey: .sha256Hex)
        )
    }

    private static func decodeCognitiveBranchTurnRecorded(
        from container: KeyedDecodingContainer<CodingKeys>
    ) throws -> AgentSessionEventPayload {
        let nested = try container.nestedContainer(
            keyedBy: CognitiveBranchTurnRecordedKeys.self,
            forKey: .cognitiveBranchTurnRecorded
        )
        return try .cognitiveBranchTurnRecorded(
            module: nested.decode(AgentModelModuleKind.self, forKey: .module),
            requestPreview: nested.decode(String.self, forKey: .requestPreview),
            requestBlobReference: nested.decodeIfPresent(SessionBlobReference.self, forKey: .requestBlobReference),
            responsePreview: nested.decode(String.self, forKey: .responsePreview),
            responseBlobReference: nested.decodeIfPresent(SessionBlobReference.self, forKey: .responseBlobReference)
        )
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
