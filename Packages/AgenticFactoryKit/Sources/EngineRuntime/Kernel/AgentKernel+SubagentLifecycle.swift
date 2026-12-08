// ABOUTME: EngineRuntime/Kernel/AgentKernel+SubagentLifecycle.swift
// ROLE: Конкурентное управление активными ходами субагентов, изоляция SubagentContextSlice, сброс кешей и каскадный откат JSONL.
// BOUNDARIES: Расширение актора AgentKernel; запрещены @MainActor, SwiftUI, @Observable и AppStrings.
// CONTEXT: Координирует жизненный цикл резидентных субагентов совместно с SubagentOrchestrationService и SubagentWorkingContextTracker.

package import Domain
package import Foundation

package extension AgentKernel {
    private enum SubagentKernelTokens {
        static let subagentActorExpectation = "subAgent(1..N)"
        static let idleSubagentExpectation = "idleActor"
    }

    /// Регистрирует старт конкурентного исполнения хода для `[MA]` или `[SA-N]` при параллельном делегировании.
    @discardableResult
    func beginAgentTurnExecution(sessionID: UUID,
                                 actorTag: AgentActorTag) throws(AgentKernelError) -> WorkspaceAuthority {
        let currentState = state(for: sessionID)
        let authority: WorkspaceAuthority
        switch currentState {
        case let .ready(activeAuthority):
            authority = activeAuthority
        case let .executingTurn(activeAuthority):
            guard !activeExecutingAgents(for: sessionID).contains(actorTag) else {
                throw AgentKernelError.invalidStateTransition(
                    current: currentState.label,
                    expected: SubagentKernelTokens.idleSubagentExpectation
                )
            }
            authority = activeAuthority
        case .uninitialized, .bootstrappingSession, .terminated:
            throw AgentKernelError.invalidStateTransition(
                current: currentState.label,
                expected: State.readyLabel
            )
        }

        sessions[sessionID]?.activeExecutingAgents.insert(actorTag)
        sessions[sessionID]?.state = .executingTurn(authority)
        return authority
    }

    /// Завершает регистрацию конкурентного хода агента и возвращает сессию в `.ready`, когда все агенты завершили
    /// работу.
    func endAgentTurnExecution(sessionID: UUID, actorTag: AgentActorTag) {
        _ = sessions[sessionID]?.activeExecutingAgents.remove(actorTag)
        if sessions[sessionID]?.activeExecutingAgents.isEmpty == true {
            releaseDirectCheckoutReservation(for: sessionID)
            if case let .executingTurn(authority) = sessions[sessionID]?.state {
                sessions[sessionID]?.state = .ready(authority)
            }
        }
    }

    /// Принудительно снимает флаги активного исполнения всех агентов указанной сессии и возвращает её в `.ready`.
    func cancelActiveTurnExecutions(sessionID: UUID) {
        sessions[sessionID]?.activeExecutingAgents.removeAll()
        releaseDirectCheckoutReservation(for: sessionID)
        if case let .executingTurn(authority) = sessions[sessionID]?.state {
            sessions[sessionID]?.state = .ready(authority)
        }
    }

    /// Создаёт изолированный срез контекста `SubagentContextSlice` (без истории чата родителя) и опциональный файловый
    /// снапшот.
    func spawnSubagentSlice(
        sessionID: UUID,
        targetSubagentTag: AgentActorTag,
        taskGoal: String,
        allowedRelativePaths: [String] = [],
        targetContextNodeIDs: [String] = [],
        resetContext: Bool = false,
        createIsolatedSnapshot: Bool = true
    ) async throws -> SubagentContextSlice {
        let authority = try requireAuthority(for: sessionID)

        var snapshotPath: String?
        if createIsolatedSnapshot {
            let snapshot = try await snapshotService.createSnapshot(for: targetSubagentTag, authority: authority)
            sessions[sessionID]?.activeSnapshotsByAgent[targetSubagentTag] = snapshot
            snapshotPath = snapshot.snapshotDirectoryPath
        }

        let parentSpawnEventID = UUID()
        let contextSlice = SubagentContextSlice(
            parentSessionID: authority.sessionID,
            parentEventID: parentSpawnEventID,
            agentID: targetSubagentTag,
            parentAgentID: .defaultRoot,
            taskGoal: taskGoal,
            allowedRelativePaths: allowedRelativePaths,
            isolatedWorktreePath: snapshotPath,
            targetContextNodeIDs: targetContextNodeIDs,
            resetContext: resetContext
        )

        let parentEvent = AgentSessionEvent(
            id: parentSpawnEventID,
            sessionID: authority.sessionID,
            actorTag: .defaultRoot,
            payload: .subagentSpawned(contextSlice: contextSlice)
        )
        try await sessionStore.appendEvent(parentEvent)
        await eventBus.publish(parentEvent)

        try await recordAndPublish(
            sessionID: authority.sessionID,
            actorTag: targetSubagentTag,
            payload: .subagentSpawned(contextSlice: contextSlice)
        )
        return contextSlice
    }

    /// Персистентно фиксирует переход жизненного цикла саб-агента в `events-<agentID>.jsonl` и при `resetMemory ==
    /// true`
    /// инвалидирует его кэши.
    @discardableResult
    func recordSubagentLifecycleTransition(
        sessionID: UUID,
        actorTag: AgentActorTag,
        state targetState: SubagentLifecycleState,
        resetMemory: Bool = false
    ) async throws -> AgentSessionEvent {
        guard !actorTag.isDefaultRoot else {
            throw AgentKernelError.invalidStateTransition(
                current: actorTag.code,
                expected: SubagentKernelTokens.subagentActorExpectation
            )
        }
        let authority = try requireAuthority(for: sessionID)

        if resetMemory {
            promptCacheCoordinator.invalidateAgent(sessionID: authority.sessionID, actorTag: actorTag)
            readCacheStore.invalidateAgent(sessionID: authority.sessionID, actorTag: actorTag)
        }

        let event = try await recordAndPublish(
            sessionID: authority.sessionID,
            actorTag: actorTag,
            payload: .subagentStateChanged(state: targetState, resetMemory: resetMemory)
        )
        try await touchSessionManifestTimestamp(sessionID: authority.sessionID)
        return event
    }

    /// Фиксирует старт делегирования задачи `Coordinator -> <agentID>` в общем корне воркспейса
    /// (`createIsolatedSnapshot: false`)
    /// и записывает входной бриф.
    func recordSubagentDelegationStart(
        sessionID: UUID,
        request: AgentDelegationSpec,
        formattedPrompt: String
    ) async throws -> (slice: SubagentContextSlice, promptEventID: UUID) {
        let authority = try requireAuthority(for: sessionID)

        if request.resetContext {
            _ = try await recordSubagentLifecycleTransition(
                sessionID: sessionID,
                actorTag: request.targetAgentID,
                state: .sleeping,
                resetMemory: true
            )
        }

        let slice = try await spawnSubagentSlice(
            sessionID: sessionID,
            targetSubagentTag: request.targetAgentID,
            taskGoal: request.objective,
            allowedRelativePaths: request.allowedRelativePaths,
            targetContextNodeIDs: request.targetContextNodeIDs,
            resetContext: request.resetContext,
            createIsolatedSnapshot: false
        )

        _ = try await recordSubagentLifecycleTransition(
            sessionID: sessionID,
            actorTag: request.targetAgentID,
            state: .working,
            resetMemory: false
        )

        let offloadedPrompt = try await offloadTextIfNeeded(formattedPrompt, sessionID: authority.sessionID)
        let promptEvent = try await recordAndPublish(
            sessionID: authority.sessionID,
            actorTag: request.targetAgentID,
            payload: .userPromptSubmitted(
                promptPreview: offloadedPrompt.preview,
                blobReference: offloadedPrompt.blobReference,
                attachments: [],
                slashCommandSlug: nil
            )
        )
        try await touchSessionManifestTimestamp(sessionID: authority.sessionID)
        return (slice, promptEvent.id)
    }

    /// Усекает связанные записи в `events-<agentID>.jsonl` и `telemetry-<agentID>.jsonl` при откате родительского хода
    /// `Coordinator`.
    func rollbackSpawnedSubagentEventsIfNeeded(
        fromRemovedParentEvents removedParentEvents: [AgentSessionEvent],
        sessionID: UUID
    ) async {
        var earliestSliceIDBySubagent: [AgentActorTag: UUID] = [:]
        for event in removedParentEvents {
            guard case let .subagentSpawned(slice) = event.payload,
                  !slice.agentID.isDefaultRoot else {
                continue
            }
            if earliestSliceIDBySubagent[slice.agentID] == nil {
                earliestSliceIDBySubagent[slice.agentID] = slice.id
            }
        }

        for (subagentTag, earliestSliceID) in earliestSliceIDBySubagent {
            let subagentEvents = await (try? sessionStore.loadEvents(sessionID: sessionID, actorTag: subagentTag)) ?? []
            guard let matchingSpawnEvent = subagentEvents.first(where: { event in
                if case let .subagentSpawned(slice) = event.payload {
                    return slice.id == earliestSliceID
                }
                return false
            }) else {
                continue
            }

            let removedSubagentEvents = await (try? sessionStore.truncateEventsFrom(
                eventID: matchingSpawnEvent.id,
                sessionID: sessionID,
                actorTag: subagentTag
            )) ?? []

            var subagentTurnIDs = Set<UUID>()
            for removedEvent in removedSubagentEvents {
                switch removedEvent.payload {
                case .userPromptSubmitted:
                    subagentTurnIDs.insert(removedEvent.id)
                case let .subagentSpawned(slice):
                    subagentTurnIDs.insert(slice.id)
                default:
                    break
                }
            }
            if !subagentTurnIDs.isEmpty {
                try? await telemetryStore.truncateStepRecords(
                    sessionID: sessionID,
                    agentActor: subagentTag,
                    removingTurnIDs: subagentTurnIDs
                )
            }
        }
    }
}
