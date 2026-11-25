// ABOUTME: EngineRuntime/Kernel/Catalog/SessionCatalogService.swift
// ROLE: Каталог манифестов сессий и детерминированная event-sourced реконструкция (`Replay`) истории из `JSONL`.
// BOUNDARIES: Без UI/AppStrings, без акторной блокировки активного хода `AgentKernel` и без операций промоушена `Scratch -> Project`.
// CONTEXT: Модуль EngineRuntime (Kernel) пакета AgenticFactoryKit.

package import Domain
package import Foundation
import EngineSandbox
import SystemHarness

/// Потокобезопасный сервис управления каталогом сессий и реконструкцией диалогов, логов, изменений и веток из `JSONL`.
package struct SessionCatalogService: Sendable {
    package let projectConfigStore: any ProjectConfigStoring
    package let sessionStore: any SessionEventStoring
    package let scratchProvider: any ScratchWorkspaceProviding
    package let snapshotService: any WorkspaceSnapshotting

    package init(
        projectConfigStore: any ProjectConfigStoring = ProjectConfigStore(),
        sessionStore: any SessionEventStoring = JSONLSessionEventStore(),
        scratchProvider: any ScratchWorkspaceProviding = ScratchWorkspaceProvider(),
        snapshotService: any WorkspaceSnapshotting = WorkspaceSnapshotService()
    ) {
        self.projectConfigStore = projectConfigStore
        self.sessionStore = sessionStore
        self.scratchProvider = scratchProvider
        self.snapshotService = snapshotService
    }

    /// Загружает все манифесты сессий из `~/.mcp-coop/sessions/`, отсортированные по закреплению и дате обновления.
    package func loadAllSessionManifests() async throws -> [AgentSessionManifest] {
        try await sessionStore.loadAllManifests()
    }

    /// Реконструирует историю сообщений `ConversationMessage` по каждому агенту с подгрузкой вынесенных блобов `> 64
    /// KB`.
    package func loadConversationHistory(
        sessionID: UUID,
        agents: [AgentActorTag] = DefaultSystemHarnessProvider.shared.declaredSquadAgents
    ) async throws -> [AgentActorTag: [ConversationMessage]] {
        var messagesByAgent: [AgentActorTag: [ConversationMessage]] = [:]
        for agent in agents {
            messagesByAgent[agent] = try await buildConversationMessages(for: agent, sessionID: sessionID)
        }
        return messagesByAgent
    }

    private func buildConversationMessages(
        for agent: AgentActorTag,
        sessionID: UUID
    ) async throws -> [ConversationMessage] {
        let allEvents = try await sessionStore.loadEvents(sessionID: sessionID, actorTag: agent)
        let events = Self.sliceEventsAfterSubagentReset(allEvents, actorTag: agent)
        var agentMessages: [ConversationMessage] = []
        var pendingExternalHookSteps: [ConversationAgentStepItem] = []

        for event in events {
            await applyConversationEvent(
                event,
                agent: agent,
                sessionID: sessionID,
                messages: &agentMessages,
                pendingHookSteps: &pendingExternalHookSteps
            )
        }

        if !pendingExternalHookSteps.isEmpty, !agentMessages.isEmpty {
            agentMessages.append(ConversationMessage(
                role: .agent,
                text: "",
                externalHookSteps: pendingExternalHookSteps
            ))
        }
        return agentMessages
    }

    private func applyConversationEvent(
        _ event: AgentSessionEvent,
        agent: AgentActorTag,
        sessionID: UUID,
        messages: inout [ConversationMessage],
        pendingHookSteps: inout [ConversationAgentStepItem]
    ) async {
        switch event.payload {
        case let .hookExecuted(decision, durationMs) where decision.shouldDisplayInChatTimeline:
            pendingHookSteps.append(makeHookTimelineStep(event: event, decision: decision, durationMs: durationMs))

        case let .userPromptSubmitted(preview, blobRef, attachments, slashCommandSlug, mentions):
            let resolvedText = await resolvePayloadText(preview: preview, blobReference: blobRef, sessionID: sessionID)
            messages.append(ConversationMessage(
                id: event.id, role: .user, text: resolvedText, timestamp: event.timestamp,
                attachments: attachments, mentions: mentions,
                invokedSlashCommandSlug: slashCommandSlug, actorTag: event.actorTag
            ))

        case let .agentResponseEmitted(
            preview, blobRef, steps, totalDuration, hasChanges, grill, hasPlan, roleTitle, outcome, timelineSegments
        ):
            let message = await makeAgentResponseMessage(
                event: event,
                agent: agent,
                sessionID: sessionID,
                pendingHookSteps: pendingHookSteps,
                payload: AgentResponsePayload(
                    preview: preview,
                    blobRef: blobRef,
                    steps: steps,
                    totalDuration: totalDuration,
                    hasChanges: hasChanges,
                    grill: grill,
                    hasPlan: hasPlan,
                    roleTitle: roleTitle,
                    outcome: outcome,
                    timelineSegments: timelineSegments
                )
            )
            messages.append(message)
            pendingHookSteps.removeAll()

        case let .contextCompacted(summary):
            messages.append(ConversationMessage(
                id: event.id,
                role: .agent,
                text: "",
                timestamp: event.timestamp,
                compactionSummary: summary,
                actorTag: event.actorTag
            ))

        case let .agentTurnRated(targetMessageID, rating):
            if let targetIndex = messages.lastIndex(where: { $0.id == targetMessageID }) {
                messages[targetIndex].taskRating = rating
            }

        case let .turnFailedOrCancelled(userEventID, error):
            Self.applyTurnFailureEvent(event, userEventID: userEventID, error: error, into: &messages)

        default:
            break
        }
    }

    private func makeHookTimelineStep(
        event: AgentSessionEvent,
        decision: AgentHookDecision,
        durationMs: Int
    ) -> ConversationAgentStepItem {
        ConversationAgentStepItem(
            id: event.id,
            kind: .externalHook(decision.eventKind),
            title: decision.hookID,
            durationMilliseconds: durationMs,
            status: decision.isAllowed ? .succeeded : .failed,
            detailContent: decision.contextSummary ?? decision.reason,
            actorTag: event.actorTag,
            startedAt: event.timestamp,
            completedAt: event.timestamp
        )
    }

    private struct AgentResponsePayload {
        let preview: String
        let blobRef: SessionBlobReference?
        let steps: [ConversationAgentStepItem]
        let totalDuration: Int?
        let hasChanges: Bool
        let grill: InteractiveGrillQuestionPayload?
        let hasPlan: Bool
        let roleTitle: String?
        let outcome: ConversationInteractiveOutcome?
        let timelineSegments: [ConversationTimelineSegment]
    }

    private func makeAgentResponseMessage(
        event: AgentSessionEvent,
        agent: AgentActorTag,
        sessionID: UUID,
        pendingHookSteps: [ConversationAgentStepItem],
        payload: AgentResponsePayload
    ) async -> ConversationMessage {
        let resolvedText = await resolvePayloadText(
            preview: payload.preview,
            blobReference: payload.blobRef,
            sessionID: sessionID
        )
        let resolvedSteps = await resolveStepBlobs(payload.steps, sessionID: sessionID)
        var resolvedSegments: [ConversationTimelineSegment] = []
        resolvedSegments.reserveCapacity(payload.timelineSegments.count)
        for segment in payload.timelineSegments {
            switch segment {
            case let .text(id, content, blobRef):
                let fullText = await resolvePayloadText(preview: content, blobReference: blobRef, sessionID: sessionID)
                resolvedSegments.append(.text(id: id, content: fullText))
            case let .steps(id, items):
                let resolved = await resolveStepBlobs(items, sessionID: sessionID)
                resolvedSegments.append(.steps(id: id, items: resolved))
            }
        }
        let effectiveSteps = resolvedSteps.isEmpty ? resolvedSegments.flattenedSteps : resolvedSteps
        let (messageText, executionSteps): (String, [ConversationAgentStepItem]) =
            if effectiveSteps.isEmpty, resolvedText.contains(AgentToolTokens.inlineChatToolPrefix) {
                ConversationContentParser.extractLegacyInlineToolSteps(from: resolvedText)
            } else {
                (resolvedText, effectiveSteps)
            }
        return ConversationMessage(
            id: event.id,
            role: .agent,
            text: messageText,
            timestamp: event.timestamp,
            externalHookSteps: pendingHookSteps,
            executionSteps: executionSteps,
            timelineSegments: resolvedSegments,
            totalWorkedDurationMilliseconds: payload.totalDuration,
            hasFileChangesInTurn: payload.hasChanges,
            grillQuestionPayload: payload.grill,
            hasActionablePlanArtifact: payload.hasPlan,
            actorTag: event.actorTag,
            actorRoleTitle: payload.roleTitle ?? agent.defaultRoleTitle,
            interactiveOutcome: payload.outcome
        )
    }

    /// Собирает единую хронологическую ленту группового чата для всех активных агентов сессии (`[MA]` + `[SA-1..N]`).
    package func loadUnifiedGroupConversationHistory(
        sessionID: UUID,
        agents: [AgentActorTag] = DefaultSystemHarnessProvider.shared.declaredSquadAgents
    ) async throws -> [ConversationMessage] {
        let messagesByAgent = try await loadConversationHistory(sessionID: sessionID, agents: agents)
        var unified = messagesByAgent.values
            .flatMap(\.self)
            .filter { !($0.role == .user && $0.actorTag.isSubAgent) }
            .sorted { lhs, rhs in
                if lhs.timestamp != rhs.timestamp {
                    return lhs.timestamp < rhs.timestamp
                }
                return lhs.id.uuidString < rhs.id.uuidString
            }
        Self.projectUserDeliveryStatuses(in: &unified)
        return unified
    }

    /// Фиксирует пользовательскую оценку качества выполнения задачи агентом в журнале событий сессии для телеметрии.
    package func recordAgentTurnRating(
        sessionID: UUID,
        messageID: UUID,
        actorTag: AgentActorTag,
        rating: AgentTurnTaskRating?
    ) async throws {
        let event = AgentSessionEvent(
            sessionID: sessionID,
            actorTag: actorTag,
            payload: .agentTurnRated(targetMessageID: messageID, rating: rating)
        )
        try await sessionStore.appendEvent(event)
    }

    /// Загружает хронологически упорядоченную историю диагностических записей лога сессии с учётом отметки очистки
    /// `clearedAfter`.
    package func loadSessionLogRecords(
        sessionID: UUID,
        agents: [AgentActorTag] = DefaultSystemHarnessProvider.shared.declaredSquadAgents,
        clearedAfter: Date? = nil
    ) async throws -> [AgentRuntimeLogRecord] {
        let events = try await collectChronologicalEvents(sessionID: sessionID, agents: agents) {
            if case .logEmitted = $0 {
                return true
            }
            return false
        }
        return events.compactMap { event in
            guard case let .logEmitted(record) = event.payload else { return nil }
            if let clearedAfter, record.timestamp <= clearedAfter {
                return nil
            }
            return record
        }.sorted { $0.timestamp < $1.timestamp }
    }

    /// Реконструирует детерминированный список изменённых файлов сессии из событий `.fileChanged`.
    package func loadSessionChangedFiles(
        sessionID: UUID,
        agents: [AgentActorTag] = DefaultSystemHarnessProvider.shared.declaredSquadAgents,
        workspaceRootPath: String? = nil
    ) async throws -> [AgentChangedFileItem] {
        let chronologicalEvents = try await collectChronologicalEvents(sessionID: sessionID, agents: agents) {
            if case .fileChanged = $0 {
                return true
            }
            return false
        }

        var latestByRelativePath: [String: AgentChangedFileItem] = [:]
        for event in chronologicalEvents {
            guard case let .fileChanged(dirPath, fileName, kind, added, deleted) = event.payload else { continue }
            let item = AgentChangedFileItem(
                id: event.id,
                directoryPath: dirPath,
                fileName: fileName,
                kind: kind,
                addedLines: added,
                deletedLines: deleted,
                timestamp: event.timestamp,
                actorTag: event.actorTag,
                workspaceRootPath: workspaceRootPath
            )
            latestByRelativePath[item.relativePath] = item
        }
        return AgentChangedFileItem.sortDeterministically(Array(latestByRelativePath.values))
    }

    /// Реконструирует детерминированный список артефактов сессии с учётом `.artifactProduced` и `.artifactRemoved`.
    package func loadSessionArtifacts(
        sessionID: UUID,
        agents: [AgentActorTag] = DefaultSystemHarnessProvider.shared.declaredSquadAgents
    ) async throws -> [AgentArtifactItem] {
        let chronologicalEvents = try await collectChronologicalEvents(sessionID: sessionID, agents: agents) {
            switch $0 {
            case .artifactProduced, .artifactRemoved: true
            default: false
            }
        }

        var latestByIdentityKey: [String: AgentArtifactItem] = [:]
        for event in chronologicalEvents {
            switch event.payload {
            case let .artifactProduced(fileName, kind, filePath, byteCount, sha256Hex):
                let item = AgentArtifactItem(
                    id: event.id,
                    fileName: fileName,
                    kind: kind,
                    timestamp: event.timestamp,
                    actorTag: event.actorTag,
                    artifactFilePath: filePath,
                    byteCount: byteCount,
                    sha256Hex: sha256Hex
                )
                latestByIdentityKey[item.runtimeIdentityKey] = item
            case let .artifactRemoved(fileName, kind):
                latestByIdentityKey.removeValue(forKey: AgentArtifactItem.runtimeIdentityKey(
                    kind: kind,
                    fileName: fileName
                ))
            default:
                break
            }
        }
        return AgentArtifactItem.sortDeterministically(Array(latestByIdentityKey.values))
    }

    /// Собирает активное окно диалога для вызова LLM с учётом сброса памяти сабагента и последнего чекпоинта
    /// `/compact`.
    package func loadActiveLLMConversationMessages(
        sessionID: UUID,
        actorTag: AgentActorTag,
        artifactStore: any SessionArtifactStoring
    ) async throws -> [LLMChatMessage] {
        let allEvents = try await sessionStore.loadEvents(sessionID: sessionID, actorTag: actorTag)
        let events = Array(Self.sliceEventsAfterSubagentReset(allEvents, actorTag: actorTag))
        guard !events.isEmpty else { return [] }

        var result: [LLMChatMessage] = []
        let relevantEvents: ArraySlice<AgentSessionEvent>

        if let lastCompactionIndex = Self.lastCompactionIndex(in: events) {
            guard case let .contextCompacted(summary) = events[lastCompactionIndex].payload else { return [] }
            result.append(LLMChatMessage(
                role: .user,
                content: SlashCommandTokens.compactedSummaryUserHeader + summary.summaryMarkdown
            ))
            result.append(LLMChatMessage(role: .agent, content: SlashCommandTokens.compactedSummaryAgentAck))
            relevantEvents = events[(lastCompactionIndex + 1)...]
        } else {
            relevantEvents = events[...]
        }

        for event in relevantEvents {
            switch event.payload {
            case let .userPromptSubmitted(preview, blobRef, attachments, _, _):
                let text = await resolvePayloadText(preview: preview, blobReference: blobRef, sessionID: sessionID)
                let images = artifactStore.loadImageAttachments(for: attachments)
                result.append(LLMChatMessage(role: .user, content: text, imageAttachments: images))
            case let .agentResponseEmitted(preview, blobRef, _, _, _, _, _, _, _, _):
                let text = await resolvePayloadText(preview: preview, blobReference: blobRef, sessionID: sessionID)
                if text.trimmedNonEmpty != nil {
                    result.append(LLMChatMessage(role: .agent, content: text))
                }
            default:
                break
            }
        }
        return result
    }

    /// Реконструирует изолированные ветки диалоговой памяти (`[DEC]` и `[EXC]`) после последнего сброса и `/compact`.
    package func loadCognitiveBranchHistories(
        sessionID: UUID,
        actorTag: AgentActorTag
    ) async throws -> [AgentModelModuleKind: [LLMChatMessage]] {
        let allEvents = try await sessionStore.loadEvents(sessionID: sessionID, actorTag: actorTag)
        let events = Array(Self.sliceEventsAfterSubagentReset(allEvents, actorTag: actorTag))
        var histories: [AgentModelModuleKind: [LLMChatMessage]] = [.decision: [], .execution: []]

        let relevantEvents: ArraySlice<AgentSessionEvent> =
            if let lastCompactionIndex = Self.lastCompactionIndex(in: events) {
                events[(lastCompactionIndex + 1)...]
            } else {
                events[...]
            }

        for event in relevantEvents {
            guard case let .cognitiveBranchTurnRecorded(module, reqPreview, reqBlob, respPreview, respBlob) = event
                .payload else {
                continue
            }
            let req = await resolvePayloadText(preview: reqPreview, blobReference: reqBlob, sessionID: sessionID)
            let resp = await resolvePayloadText(preview: respPreview, blobReference: respBlob, sessionID: sessionID)
            histories[module, default: []].append(LLMChatMessage(role: .user, content: req))
            histories[module, default: []].append(LLMChatMessage(role: .agent, content: resp))
        }
        return histories
    }

    /// Отсекает события резидентного сабагента до последнего маркера `.subagentStateChanged(_, resetMemory: true)`.
    package static func sliceEventsAfterSubagentReset(
        _ events: [AgentSessionEvent],
        actorTag: AgentActorTag
    ) -> ArraySlice<AgentSessionEvent> {
        guard actorTag.isSubAgent, !events.isEmpty, let lastResetIndex = events.lastIndex(where: {
            if case let .subagentStateChanged(_, resetMemory) = $0.payload {
                return resetMemory
            }
            return false
        }) else {
            return events[...]
        }
        let nextIndex = lastResetIndex + 1
        return nextIndex < events.count ? events[nextIndex...] : ArraySlice()
    }

    private static func lastCompactionIndex(in events: [AgentSessionEvent]) -> Int? {
        events.lastIndex {
            if case .contextCompacted = $0.payload {
                return true
            }
            return false
        }
    }

    private func resolvePayloadText(
        preview: String,
        blobReference: SessionBlobReference?,
        sessionID: UUID
    ) async -> String {
        if let blobReference,
           let fullText = try? await sessionStore.loadBlobText(reference: blobReference, sessionID: sessionID) {
            return fullText
        }
        return preview
    }

    private func resolveStepBlobs(
        _ steps: [ConversationAgentStepItem],
        sessionID: UUID
    ) async -> [ConversationAgentStepItem] {
        var resolved: [ConversationAgentStepItem] = []
        resolved.reserveCapacity(steps.count)
        for var step in steps {
            if let blobRef = step.blobReference,
               let fullDetail = try? await sessionStore.loadBlobText(reference: blobRef, sessionID: sessionID) {
                step.detailContent = fullDetail
            }
            resolved.append(step)
        }
        return resolved
    }

    private func collectChronologicalEvents(
        sessionID: UUID,
        agents: [AgentActorTag],
        matching predicate: (AgentSessionEventPayload) -> Bool
    ) async throws -> [AgentSessionEvent] {
        var matched: [AgentSessionEvent] = []
        for agent in agents {
            let events = try await sessionStore.loadEvents(sessionID: sessionID, actorTag: agent)
            for event in events where predicate(event.payload) {
                matched.append(event)
            }
        }
        matched.sort { $0.timestamp < $1.timestamp }
        return matched
    }
}
