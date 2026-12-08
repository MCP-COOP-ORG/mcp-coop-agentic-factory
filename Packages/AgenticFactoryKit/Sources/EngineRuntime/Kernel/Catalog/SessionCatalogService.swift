// ABOUTME: EngineRuntime/Kernel/Catalog/SessionCatalogService.swift
// ROLE: Каталог манифестов сессий и детерминированная event-sourced реконструкция (Replay) истории из JSONL.
// BOUNDARIES: Nonisolated-структура; запрещены SwiftUI/AppStrings, акторная блокировка активного хода AgentKernel и операции промоушена.
// CONTEXT: Восстанавливает историю диалогов, метрики и ленту сообщений поверх JSONLSessionEventStore для AppComposition и SessionLifecycleCoordinator.

package import Domain
package import EngineSandbox
package import Foundation
import SystemHarness

/// Потокобезопасный сервис управления каталогом сессий и реконструкцией диалогов, логов, изменений и веток из `JSONL`.
package struct SessionCatalogService: Sendable {
    package let projectConfigStore: ProjectConfigStore
    package let sessionStore: JSONLSessionEventStore
    package let scratchProvider: ScratchWorkspaceProvider
    package let snapshotService: WorkspaceSnapshotService
    package let handoffLedgerStore: JSONLHandoffLedgerStore

    package init(
        projectConfigStore: ProjectConfigStore = ProjectConfigStore(),
        sessionStore: JSONLSessionEventStore = JSONLSessionEventStore(),
        scratchProvider: ScratchWorkspaceProvider = ScratchWorkspaceProvider(),
        snapshotService: WorkspaceSnapshotService = WorkspaceSnapshotService(),
        handoffLedgerStore: JSONLHandoffLedgerStore? = nil
    ) {
        self.projectConfigStore = projectConfigStore
        self.sessionStore = sessionStore
        self.scratchProvider = scratchProvider
        self.snapshotService = snapshotService
        self.handoffLedgerStore = handoffLedgerStore
            ?? JSONLHandoffLedgerStore(sessionsRootURL: sessionStore.sessionsRootURL)
    }

    /// Загружает все манифесты сессий из `~/.mcp-coop/sessions/`, отсортированные по закреплению и дате обновления.
    @concurrent
    package func loadAllSessionManifests() async throws -> [AgentSessionManifest] {
        try await sessionStore.loadAllManifests()
    }

    /// Детерминированно загружает сохранённые конверты хэндоффов `#H-N` сессии из `handoffs.jsonl`.
    @concurrent
    package func loadHandoffEnvelopes(sessionID: UUID) async throws -> [HandoffEnvelope] {
        try await handoffLedgerStore.loadEnvelopes(sessionID: sessionID)
    }

    /// Восстанавливает RAM-плоскость `SessionHandoffBlackboard` сессии из дискового журнала `handoffs.jsonl`.
    @concurrent
    @discardableResult
    package func replayHandoffBlackboard(
        sessionID: UUID,
        into blackboard: SessionHandoffBlackboard
    ) async throws -> [HandoffEnvelope] {
        let records = try await handoffLedgerStore.loadRecords(sessionID: sessionID)
        blackboard.hydrate(sessionID: sessionID, records: records)
        return records.map(\.envelope)
    }

    /// Реконструирует историю сообщений `ConversationMessage` по каждому агенту с подгрузкой вынесенных блобов `> 64
    /// KB`.
    @concurrent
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
    @concurrent
    package func loadUnifiedGroupConversationHistory(
        sessionID: UUID,
        agents: [AgentActorTag] = DefaultSystemHarnessProvider.shared.declaredSquadAgents
    ) async throws -> [ConversationMessage] {
        let messagesByAgent = try await loadConversationHistory(sessionID: sessionID, agents: agents)
        var unified = messagesByAgent.values
            .flatMap(\.self)
            .filter { !($0.role == .user && !$0.actorTag.isDefaultRoot) }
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
    @concurrent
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

    /// Собирает активное окно диалога для вызова LLM с учётом сброса памяти сабагента и последнего чекпоинта
    /// `/compact`.
    @concurrent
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

    /// Реконструирует изолированные ветки диалоговой памяти (`Decide` и `Execute`) после последнего сброса и
    /// `/compact`.
    @concurrent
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
        guard !actorTag.isDefaultRoot, !events.isEmpty, let lastResetIndex = events.lastIndex(where: {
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
}
