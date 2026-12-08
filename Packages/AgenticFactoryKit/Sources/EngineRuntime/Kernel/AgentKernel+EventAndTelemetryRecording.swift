// ABOUTME: EngineRuntime/Kernel/AgentKernel+EventAndTelemetryRecording.swift
// ROLE: Персистентная запись ответов агентов, когнитивных веток, сжатия контекста, логов и шагов телеметрии в JSONL-журналы сессии.
// BOUNDARIES: Расширение актора AgentKernel; запрещены @MainActor, SwiftUI, @Observable, AppStrings и сетевые вызовы LLM/инструментов.
// CONTEXT: Фиксирует события в JSONLSessionEventStore и публикует обновления в AgentEventBus для последующего event-sourced воспроизведения.

package import Domain
package import Foundation
import EngineSandbox

package extension AgentKernel {
    /// Инкрементально или финально сохраняет сгенерированный ответ модели в `events-<agentCode>.jsonl` и транслирует
    /// событие в `AgentEventBus`.
    func recordAgentResponse(
        _ responseText: String,
        sessionID: UUID,
        eventID: UUID = UUID(),
        steps: [ConversationAgentStepItem] = [],
        totalDurationMilliseconds: Int? = nil,
        hasFileChangesInTurn: Bool = false,
        grillQuestion: InteractiveGrillQuestionPayload? = nil,
        hasActionablePlan: Bool = false,
        actorTag: AgentActorTag = .defaultRoot,
        publishToEventBus: Bool = true,
        timelineSegments: [ConversationTimelineSegment] = []
    ) async throws {
        _ = try requireAuthority(for: sessionID)
        let offloadedResponse = try await offloadTextIfNeeded(responseText, sessionID: sessionID)
        let offloadedSegments = try await offloadTimelineSegments(timelineSegments, sessionID: sessionID)
        let offloadedSteps: [ConversationAgentStepItem] = if offloadedSegments.isEmpty {
            try await offloadStepDetails(steps, sessionID: sessionID)
        } else {
            []
        }
        let event = AgentSessionEvent(
            id: eventID,
            sessionID: sessionID,
            actorTag: actorTag,
            payload: .agentResponseEmitted(
                responsePreview: offloadedResponse.preview,
                blobReference: offloadedResponse.blobReference,
                steps: offloadedSteps,
                totalDurationMilliseconds: totalDurationMilliseconds,
                hasFileChangesInTurn: hasFileChangesInTurn,
                grillQuestion: grillQuestion,
                hasActionablePlan: hasActionablePlan,
                timelineSegments: offloadedSegments
            )
        )
        try await sessionStore.upsertEvent(event)
        if publishToEventBus {
            await eventBus.publish(event)
        }
        try await touchSessionManifestTimestamp(sessionID: sessionID)
    }

    private func offloadTimelineSegments(
        _ segments: [ConversationTimelineSegment],
        sessionID: UUID
    ) async throws -> [ConversationTimelineSegment] {
        var result: [ConversationTimelineSegment] = []
        result.reserveCapacity(segments.count)
        for segment in segments {
            switch segment {
            case let .text(id, content, _):
                let offloaded = try await offloadTextIfNeeded(content, sessionID: sessionID)
                result.append(.text(id: id, content: offloaded.preview, blobReference: offloaded.blobReference))
            case let .steps(id, items):
                try await result.append(.steps(id: id, items: offloadStepDetails(items, sessionID: sessionID)))
            }
        }
        return result
    }

    private func offloadStepDetails(
        _ steps: [ConversationAgentStepItem],
        sessionID: UUID
    ) async throws -> [ConversationAgentStepItem] {
        var offloadedSteps: [ConversationAgentStepItem] = []
        offloadedSteps.reserveCapacity(steps.count)
        for var step in steps {
            if let detail = step.detailContent {
                let offloaded = try await offloadTextIfNeeded(detail, sessionID: sessionID)
                step.blobReference = offloaded.blobReference
                step.detailContent = offloaded.preview
            }
            offloadedSteps.append(step)
        }
        return offloadedSteps
    }

    /// Персистентно фиксирует изменение или снятие липкого режима (`Sticky Read-Only`) в журнале сессии и шине событий.
    func recordStickyModeChanged(
        _ mode: SessionStickySlashMode?,
        sessionID: UUID,
        actorTag: AgentActorTag = .defaultRoot,
        publishToEventBus: Bool = true
    ) async throws {
        _ = try requireAuthority(for: sessionID)
        if publishToEventBus {
            _ = try await recordAndPublish(
                sessionID: sessionID,
                actorTag: actorTag,
                payload: .stickyModeChanged(mode: mode)
            )
        } else {
            let event = AgentSessionEvent(
                sessionID: sessionID,
                actorTag: actorTag,
                payload: .stickyModeChanged(mode: mode)
            )
            try await sessionStore.appendEvent(event)
        }
        try await touchSessionManifestTimestamp(sessionID: sessionID)
    }

    /// Персистентно записывает чекпоинт сжатия `/compact` и инвалидирует серверные префиксы кэша сессии.
    @discardableResult
    func recordContextCompaction(
        _ summary: ContextCompactionSummaryMetadata,
        sessionID: UUID,
        actorTag: AgentActorTag = .defaultRoot
    ) async throws -> AgentSessionEvent {
        _ = try requireAuthority(for: sessionID)
        promptCacheCoordinator.invalidateSession(sessionID)
        readCacheStore.invalidateSession(sessionID)
        let event = try await recordAndPublish(
            sessionID: sessionID,
            actorTag: actorTag,
            payload: .contextCompacted(summary: summary)
        )
        try await touchSessionManifestTimestamp(sessionID: sessionID)
        return event
    }

    /// Персистентно записывает обмен внутри изолированной когнитивной ветки (`Decide` или `Execute`) в
    /// `events-<agentCode>.jsonl`.
    func recordCognitiveBranchTurn(
        sessionID: UUID,
        module: AgentModelModuleKind,
        requestText: String,
        responseText: String,
        actorTag: AgentActorTag = .defaultRoot
    ) async throws {
        guard authority(for: sessionID) != nil else { return }
        let req = try await offloadTextIfNeeded(requestText, sessionID: sessionID)
        let resp = try await offloadTextIfNeeded(responseText, sessionID: sessionID)
        try await recordAndPublish(
            sessionID: sessionID,
            actorTag: actorTag,
            payload: .cognitiveBranchTurnRecorded(
                module: module,
                requestPreview: req.preview,
                requestBlobReference: req.blobReference,
                responsePreview: resp.preview,
                responseBlobReference: resp.blobReference
            )
        )
    }

    /// Записывает структурированное диагностическое событие рантайма в `events-<agentCode>.jsonl` и публикует его в
    /// `AgentEventBus`.
    func emitRuntimeLog(_ record: AgentRuntimeLogRecord, sessionID: UUID) async throws {
        guard authority(for: sessionID) != nil else { return }
        try await recordAndPublish(
            sessionID: sessionID,
            actorTag: record.actorTag,
            payload: .logEmitted(record: record)
        )
    }

    /// Записывает диагностическое событие рантайма в `events-<agentCode>.jsonl` и публикует его в `AgentEventBus`.
    func emitRuntimeLog(
        sessionID: UUID,
        level: AgentLogLevel,
        actorTag: AgentActorTag,
        message: String,
        turnID: UUID? = nil,
        category: AgentLogCategory = .general,
        diagnosticCode: RuntimeDiagnosticCode? = nil,
        details: String? = nil,
        durationMilliseconds: Int? = nil
    ) async throws {
        let record = AgentRuntimeLogRecord(
            level: level,
            actorTag: actorTag,
            message: message,
            turnID: turnID,
            category: category,
            diagnosticCode: diagnosticCode,
            details: details,
            durationMilliseconds: durationMilliseconds
        )
        try await emitRuntimeLog(record, sessionID: sessionID)
    }

    /// Персистентно сохраняет запись шага телеметрии в `JSONLTelemetryStore`.
    func recordTelemetryStep(_ record: AgentTelemetryStepRecord) async throws {
        try await telemetryStore.appendStepRecord(record)
    }

    /// Загружает сохранённые снимки телеметрии по всем агентам указанной сессии с учётом сброса памяти саб-агентов.
    func loadSessionTelemetrySnapshots(
        sessionID: UUID,
        agents: [AgentActorTag]? = nil
    ) async -> [AgentActorTag: AgentSessionTelemetrySnapshot] {
        let targetAgents = agents ?? systemHarnessProvider.declaredSquadAgents
        var result: [AgentActorTag: AgentSessionTelemetrySnapshot] = [:]
        for agent in targetAgents {
            let allRecords = await (try? telemetryStore.loadStepRecords(sessionID: sessionID, agentActor: agent)) ?? []
            var activeRecords = allRecords
            if !agent.isDefaultRoot, !allRecords.isEmpty {
                let events = await (try? sessionStore.loadEvents(sessionID: sessionID, actorTag: agent)) ?? []
                let hasReset = events.contains {
                    if case let .subagentStateChanged(_, reset) = $0.payload {
                        return reset
                    }
                    return false
                }
                if hasReset {
                    let activeEvents = SessionCatalogService.sliceEventsAfterSubagentReset(events, actorTag: agent)
                    let activeTurnIDs = Set(activeEvents.compactMap {
                        if case .userPromptSubmitted = $0.payload {
                            return $0.id
                        }
                        return nil
                    })
                    activeRecords = allRecords.filter { activeTurnIDs.contains($0.turnID) }
                }
            }
            result[agent] = AgentSessionTelemetrySnapshot.rebuilding(
                sessionID: sessionID,
                agentActor: agent,
                from: activeRecords
            )
        }
        return result
    }
}
