// ABOUTME: EngineRuntime/Kernel/AgentKernel+EventAndTelemetryRecording.swift
// ROLE: Персистентная запись ответов агентов, когнитивных веток, сжатия контекста, логов и шагов телеметрии в JSONL-журналы сессии.
// BOUNDARIES: Запрещены @MainActor, SwiftUI, @Observable, AppStrings и сетевые вызовы LLM/инструментов.
// CONTEXT: Модуль EngineRuntime (Kernel) пакета AgenticFactoryKit.

package import Domain
package import Foundation

package extension AgentKernel {
    /// Инкрементально или финально сохраняет сгенерированный ответ модели в `events-<agentCode>.jsonl` и транслирует
    /// событие в `AgentEventBus`.
    func recordAgentResponse(
        _ responseText: String,
        eventID: UUID = UUID(),
        steps: [ConversationAgentStepItem] = [],
        totalDurationMilliseconds: Int? = nil,
        hasFileChangesInTurn: Bool = false,
        grillQuestion: InteractiveGrillQuestionPayload? = nil,
        hasActionablePlan: Bool = false,
        actorTag: AgentActorTag = .mainAgent
    ) async throws {
        guard let authority = state.activeAuthority else {
            throw AgentKernelError.invalidStateTransition(current: state.label, expected: State.readyLabel)
        }
        var offloadedSteps: [ConversationAgentStepItem] = []
        offloadedSteps.reserveCapacity(steps.count)
        for var step in steps {
            if let detail = step.detailContent {
                let offloaded = try await offloadTextIfNeeded(detail, sessionID: authority.sessionID)
                step.blobReference = offloaded.blobReference
                step.detailContent = offloaded.preview
            }
            offloadedSteps.append(step)
        }
        let event = AgentSessionEvent(
            id: eventID,
            sessionID: authority.sessionID,
            actorTag: actorTag,
            payload: .agentResponseEmitted(
                responsePreview: responseText,
                blobReference: nil,
                steps: offloadedSteps,
                totalDurationMilliseconds: totalDurationMilliseconds,
                hasFileChangesInTurn: hasFileChangesInTurn,
                grillQuestion: grillQuestion,
                hasActionablePlan: hasActionablePlan
            )
        )
        try await sessionStore.upsertEvent(event)
        await eventBus.publish(event)
        try await touchSessionManifestTimestamp(sessionID: authority.sessionID)
    }

    /// Персистентно записывает чекпоинт сжатия `/compact` и инвалидирует серверные префиксы кэша сессии.
    @discardableResult
    func recordContextCompaction(
        _ summary: ContextCompactionSummaryMetadata,
        actorTag: AgentActorTag = .mainAgent
    ) async throws -> AgentSessionEvent {
        guard let authority = state.activeAuthority else {
            throw AgentKernelError.invalidStateTransition(current: state.label, expected: State.readyLabel)
        }
        promptCacheCoordinator.invalidateSession(authority.sessionID)
        readCacheStore.invalidateSession(authority.sessionID)
        let event = try await recordAndPublish(
            sessionID: authority.sessionID,
            actorTag: actorTag,
            payload: .contextCompacted(summary: summary)
        )
        try await touchSessionManifestTimestamp(sessionID: authority.sessionID)
        return event
    }

    /// Персистентно записывает обмен внутри изолированной когнитивной ветки (`[DEC]` или `[EXC]`) в
    /// `events-<agentCode>.jsonl`.
    func recordCognitiveBranchTurn(
        module: AgentModelModuleKind,
        requestText: String,
        responseText: String,
        actorTag: AgentActorTag = .mainAgent
    ) async throws {
        guard let authority = state.activeAuthority else { return }
        let req = try await offloadTextIfNeeded(requestText, sessionID: authority.sessionID)
        let resp = try await offloadTextIfNeeded(responseText, sessionID: authority.sessionID)
        try await recordAndPublish(
            sessionID: authority.sessionID,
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
    func emitRuntimeLog(_ record: AgentRuntimeLogRecord) async throws {
        guard let authority = state.activeAuthority else { return }
        try await recordAndPublish(
            sessionID: authority.sessionID,
            actorTag: record.actorTag,
            payload: .logEmitted(record: record)
        )
    }

    /// Записывает диагностическое событие рантайма в `events-<agentCode>.jsonl` и публикует его в `AgentEventBus`.
    func emitRuntimeLog(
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
        try await emitRuntimeLog(record)
    }

    /// Персистентно сохраняет запись шага телеметрии в `SessionTelemetryStoring`.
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
            if agent.isSubAgent, !allRecords.isEmpty {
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
