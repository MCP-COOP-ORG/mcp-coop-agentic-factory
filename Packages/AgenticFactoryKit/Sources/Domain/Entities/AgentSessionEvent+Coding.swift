// ABOUTME: Domain/Entities/AgentSessionEvent+Coding.swift
// ROLE: Детерминированная сериализация и десериализация JSONL-схемы AgentSessionEventPayload без legacy-фолбэков.
// BOUNDARIES: Запрещены файловый ввод-вывод и UI-зависимости; только Codable-кодек доменного перечисления.
// CONTEXT: Обеспечивает компактную сериализацию событий журнала сессии, агентов и хэндоффов (#H-N).

import Foundation

/// Токены описаний полезной нагрузки событий сессии агента.
private enum AgentSessionEventCodingTokens: Sendable {
    static let unknownPayloadErrorDescription = "Unknown AgentSessionEventPayload case"
}

extension AgentSessionEventPayload: Codable {
    private enum CodingKeys: String, CodingKey {
        case sessionStarted, hookExecuted, userPromptSubmitted, agentResponseEmitted
        case subagentSpawned, subagentStateChanged, agentSpawned, agentDismissed
        case handoffPublished, squadPlanUpdated, logEmitted
        case fileChanged, artifactProduced, artifactRemoved
        case cognitiveBranchTurnRecorded, contextCompacted, agentTurnRated, turnFailedOrCancelled, stickyModeChanged
    }

    private enum SessionStartedKeys: String, CodingKey { case authority }
    private enum HookExecutedKeys: String, CodingKey { case decision, durationMilliseconds }
    private enum UserPromptSubmittedKeys: String, CodingKey {
        case promptPreview, blobReference, attachments, slashCommandSlug, mentions
    }

    private enum AgentResponseEmittedKeys: String, CodingKey {
        case responsePreview, blobReference, steps, totalDurationMilliseconds
        case hasFileChangesInTurn, grillQuestion, hasActionablePlan, actorRoleTitle, interactiveOutcome
        case timelineSegments
    }

    private enum SubagentSpawnedKeys: String, CodingKey { case contextSlice }
    private enum SubagentStateChangedKeys: String, CodingKey { case state, resetMemory }
    private enum AgentSpawnedKeys: String, CodingKey { case agent }
    private enum AgentDismissedKeys: String, CodingKey { case agentID }
    private enum HandoffPublishedKeys: String, CodingKey { case projection }
    private enum SquadPlanUpdatedKeys: String, CodingKey { case roster }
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
    private enum TurnFailedOrCancelledKeys: String, CodingKey { case userEventID, error }
    private enum StickyModeChangedKeys: String, CodingKey { case mode }

    package func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        if try encodeLifecycleEvent(into: &container) {
            return
        }
        if try encodeSquadEvent(into: &container) {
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
        case .userPromptSubmitted:
            try encodeUserPromptSubmitted(into: &container)
        case .agentResponseEmitted:
            try encodeAgentResponseEmitted(into: &container)
        case let .logEmitted(record):
            var nested = container.nestedContainer(keyedBy: LogEmittedKeys.self, forKey: .logEmitted)
            try nested.encode(record, forKey: .record)
        default:
            return false
        }
        return true
    }

    private func encodeSquadEvent(into container: inout KeyedEncodingContainer<CodingKeys>) throws -> Bool {
        switch self {
        case let .subagentSpawned(contextSlice):
            var nested = container.nestedContainer(keyedBy: SubagentSpawnedKeys.self, forKey: .subagentSpawned)
            try nested.encode(contextSlice, forKey: .contextSlice)
        case let .subagentStateChanged(state, resetMemory):
            var nested = container.nestedContainer(
                keyedBy: SubagentStateChangedKeys.self, forKey: .subagentStateChanged
            )
            try nested.encode(state, forKey: .state)
            try nested.encode(resetMemory, forKey: .resetMemory)
        case let .agentSpawned(agent):
            var nested = container.nestedContainer(keyedBy: AgentSpawnedKeys.self, forKey: .agentSpawned)
            try nested.encode(agent, forKey: .agent)
        case let .agentDismissed(agentID):
            var nested = container.nestedContainer(keyedBy: AgentDismissedKeys.self, forKey: .agentDismissed)
            try nested.encode(agentID, forKey: .agentID)
        case let .handoffPublished(projection):
            var nested = container.nestedContainer(keyedBy: HandoffPublishedKeys.self, forKey: .handoffPublished)
            try nested.encode(projection, forKey: .projection)
        case let .squadPlanUpdated(roster):
            var nested = container.nestedContainer(keyedBy: SquadPlanUpdatedKeys.self, forKey: .squadPlanUpdated)
            try nested.encode(roster, forKey: .roster)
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
        case let .turnFailedOrCancelled(userEventID, error):
            var nested = container.nestedContainer(
                keyedBy: TurnFailedOrCancelledKeys.self, forKey: .turnFailedOrCancelled
            )
            try nested.encodeIfPresent(userEventID, forKey: .userEventID)
            try nested.encode(error, forKey: .error)
        case let .stickyModeChanged(mode):
            var nested = container.nestedContainer(keyedBy: StickyModeChangedKeys.self, forKey: .stickyModeChanged)
            try nested.encodeIfPresent(mode, forKey: .mode)
        default:
            break
        }
    }

    private func encodeUserPromptSubmitted(into container: inout KeyedEncodingContainer<CodingKeys>) throws {
        guard case let .userPromptSubmitted(
            promptPreview, blobReference, attachments, slashCommandSlug, mentions
        ) = self else { return }
        var nested = container.nestedContainer(keyedBy: UserPromptSubmittedKeys.self, forKey: .userPromptSubmitted)
        try nested.encode(promptPreview, forKey: .promptPreview)
        try nested.encodeIfPresent(blobReference, forKey: .blobReference)
        try nested.encode(attachments, forKey: .attachments)
        try nested.encodeIfPresent(slashCommandSlug, forKey: .slashCommandSlug)
        try nested.encode(mentions, forKey: .mentions)
    }

    private func encodeAgentResponseEmitted(into container: inout KeyedEncodingContainer<CodingKeys>) throws {
        guard case let .agentResponseEmitted(
            responsePreview, blobReference, steps, totalDurationMilliseconds,
            hasFileChangesInTurn, grillQuestion, hasActionablePlan, actorRoleTitle, interactiveOutcome,
            timelineSegments
        ) = self else { return }
        var nested = container.nestedContainer(
            keyedBy: AgentResponseEmittedKeys.self,
            forKey: .agentResponseEmitted
        )
        try nested.encode(responsePreview, forKey: .responsePreview)
        try nested.encodeIfPresent(blobReference, forKey: .blobReference)
        try nested.encode(steps, forKey: .steps)
        try nested.encodeIfPresent(totalDurationMilliseconds, forKey: .totalDurationMilliseconds)
        try nested.encode(hasFileChangesInTurn, forKey: .hasFileChangesInTurn)
        try nested.encodeIfPresent(grillQuestion, forKey: .grillQuestion)
        try nested.encode(hasActionablePlan, forKey: .hasActionablePlan)
        try nested.encodeIfPresent(actorRoleTitle, forKey: .actorRoleTitle)
        try nested.encodeIfPresent(interactiveOutcome, forKey: .interactiveOutcome)
        try nested.encode(timelineSegments, forKey: .timelineSegments)
    }

    package init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let decoded = try Self.decodeLifecycleEvent(from: container) {
            self = decoded
        } else if let decoded = try Self.decodeSquadEvent(from: container) {
            self = decoded
        } else if let decoded = try Self.decodeWorkspaceAndArtifactEvent(from: container) {
            self = decoded
        } else {
            throw DecodingError.dataCorrupted(
                DecodingError.Context(
                    codingPath: decoder.codingPath,
                    debugDescription: AgentSessionEventCodingTokens.unknownPayloadErrorDescription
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
        if container.contains(.logEmitted) {
            let nested = try container.nestedContainer(keyedBy: LogEmittedKeys.self, forKey: .logEmitted)
            return try .logEmitted(record: nested.decode(AgentRuntimeLogRecord.self, forKey: .record))
        }
        return nil
    }

    private static func decodeSquadEvent(
        from container: KeyedDecodingContainer<CodingKeys>
    ) throws -> AgentSessionEventPayload? {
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
                resetMemory: nested.decode(Bool.self, forKey: .resetMemory)
            )
        }
        if container.contains(.agentSpawned) {
            let nested = try container.nestedContainer(keyedBy: AgentSpawnedKeys.self, forKey: .agentSpawned)
            return try .agentSpawned(agent: nested.decode(AgentInstanceDescriptor.self, forKey: .agent))
        }
        if container.contains(.agentDismissed) {
            let nested = try container.nestedContainer(keyedBy: AgentDismissedKeys.self, forKey: .agentDismissed)
            return try .agentDismissed(agentID: nested.decode(AgentInstanceID.self, forKey: .agentID))
        }
        if container.contains(.handoffPublished) {
            let nested = try container.nestedContainer(keyedBy: HandoffPublishedKeys.self, forKey: .handoffPublished)
            return try .handoffPublished(projection: nested.decode(HandoffChipProjection.self, forKey: .projection))
        }
        if container.contains(.squadPlanUpdated) {
            let nested = try container.nestedContainer(keyedBy: SquadPlanUpdatedKeys.self, forKey: .squadPlanUpdated)
            return try .squadPlanUpdated(roster: nested.decode(SquadPlanRoster.self, forKey: .roster))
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
        if container.contains(.turnFailedOrCancelled) {
            let nested = try container.nestedContainer(
                keyedBy: TurnFailedOrCancelledKeys.self,
                forKey: .turnFailedOrCancelled
            )
            return try .turnFailedOrCancelled(
                userEventID: nested.decodeIfPresent(UUID.self, forKey: .userEventID),
                error: nested.decode(ConversationTurnErrorInfo.self, forKey: .error)
            )
        }
        if container.contains(.stickyModeChanged) {
            let nested = try container.nestedContainer(keyedBy: StickyModeChangedKeys.self, forKey: .stickyModeChanged)
            return try .stickyModeChanged(
                mode: nested.decodeIfPresent(SessionStickySlashMode.self, forKey: .mode)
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
            attachments: nested.decode([AgentArtifactItem].self, forKey: .attachments),
            slashCommandSlug: nested.decodeIfPresent(String.self, forKey: .slashCommandSlug),
            mentions: nested.decode([AtMentionAttachment].self, forKey: .mentions)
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
            steps: nested.decode([ConversationAgentStepItem].self, forKey: .steps),
            totalDurationMilliseconds: nested.decodeIfPresent(Int.self, forKey: .totalDurationMilliseconds),
            hasFileChangesInTurn: nested.decode(Bool.self, forKey: .hasFileChangesInTurn),
            grillQuestion: nested.decodeIfPresent(InteractiveGrillQuestionPayload.self, forKey: .grillQuestion),
            hasActionablePlan: nested.decode(Bool.self, forKey: .hasActionablePlan),
            actorRoleTitle: nested.decodeIfPresent(String.self, forKey: .actorRoleTitle),
            interactiveOutcome: nested.decodeIfPresent(
                ConversationInteractiveOutcome.self,
                forKey: .interactiveOutcome
            ),
            timelineSegments: nested.decode([ConversationTimelineSegment].self, forKey: .timelineSegments)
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
            byteCount: nested.decode(Int.self, forKey: .byteCount),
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
