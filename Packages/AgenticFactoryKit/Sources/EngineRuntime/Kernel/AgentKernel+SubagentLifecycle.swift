// ABOUTME: EngineRuntime/Kernel/AgentKernel+SubagentLifecycle.swift
// ROLE: Конкурентное управление активными ходами саб-агентов, изоляция SubagentContextSlice, сброс кэшей и каскадный откат JSONL.
// BOUNDARIES: Запрещены @MainActor, SwiftUI, @Observable и AppStrings.
// CONTEXT: .context/entities/modules/mod-core-runtime.md; spec/phase-2-headless-engine-sdd.md (Slice 2.7b)

package import Domain
package import Foundation

package extension AgentKernel {
    private enum SubagentKernelTokens {
        static let subagentActorExpectation = "subAgent(1..N)"
        static let idleSubagentExpectation = "idleActor"
    }

    /// Регистрирует старт конкурентного исполнения хода для `[MA]` или `[SA-N]` при параллельном делегировании.
    @discardableResult
    func beginAgentTurnExecution(_ actorTag: AgentActorTag) throws(AgentKernelError) -> WorkspaceAuthority {
        let authority: WorkspaceAuthority
        switch state {
        case let .ready(activeAuthority):
            authority = activeAuthority
        case let .executingTurn(activeAuthority):
            guard !activeExecutingAgents.contains(actorTag) else {
                throw AgentKernelError.invalidStateTransition(
                    current: state.label,
                    expected: SubagentKernelTokens.idleSubagentExpectation
                )
            }
            authority = activeAuthority
        case .uninitialized, .bootstrappingSession, .terminated:
            throw AgentKernelError.invalidStateTransition(
                current: state.label,
                expected: State.readyLabel
            )
        }

        activeExecutingAgents.insert(actorTag)
        state = .executingTurn(authority)
        return authority
    }

    /// Завершает регистрацию конкурентного хода агента и возвращает ядро в `.ready`, когда все агенты завершили работу.
    func endAgentTurnExecution(_ actorTag: AgentActorTag) {
        _ = activeExecutingAgents.remove(actorTag)
        if activeExecutingAgents.isEmpty, case let .executingTurn(authority) = state {
            state = .ready(authority)
        }
    }

    /// Принудительно снимает флаги активного исполнения всех агентов и возвращает ядро в `.ready`.
    func cancelAllActiveTurnExecutions() {
        activeExecutingAgents.removeAll()
        if case let .executingTurn(authority) = state {
            state = .ready(authority)
        }
    }

    /// Создаёт изолированный срез контекста `SubagentContextSlice` (без истории чата родителя) и опциональный файловый снапшот.
    func spawnSubagentSlice(
        targetSubagentTag: AgentActorTag,
        taskGoal: String,
        allowedRelativePaths: [String] = [],
        targetContextNodeIDs: [String] = [],
        resetContext: Bool = false,
        createIsolatedSnapshot: Bool = true
    ) async throws -> SubagentContextSlice {
        guard let authority = state.activeAuthority else {
            throw AgentKernelError.invalidStateTransition(current: state.label, expected: State.readyLabel)
        }

        var snapshotPath: String?
        if createIsolatedSnapshot {
            let snapshot = try await snapshotService.createSnapshot(for: targetSubagentTag, authority: authority)
            activeSnapshotsByAgent[targetSubagentTag] = snapshot
            snapshotPath = snapshot.snapshotDirectoryPath
        }

        let parentSpawnEventID = UUID()
        let contextSlice = SubagentContextSlice(
            parentSessionID: authority.sessionID,
            parentEventID: parentSpawnEventID,
            parentActorTag: .mainAgent,
            targetSubagentTag: targetSubagentTag,
            taskGoal: taskGoal,
            allowedRelativePaths: allowedRelativePaths,
            isolatedWorktreePath: snapshotPath,
            targetContextNodeIDs: targetContextNodeIDs,
            resetContext: resetContext
        )

        let parentEvent = AgentSessionEvent(
            id: parentSpawnEventID,
            sessionID: authority.sessionID,
            actorTag: .mainAgent,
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

    /// Персистентно фиксирует переход жизненного цикла саб-агента в `events-SA-N.jsonl` и при `resetMemory == true` инвалидирует его кэши.
    @discardableResult
    func recordSubagentLifecycleTransition(
        actorTag: AgentActorTag,
        state targetState: SubagentLifecycleState,
        resetMemory: Bool = false
    ) async throws -> AgentSessionEvent {
        guard actorTag.isSubAgent else {
            throw AgentKernelError.invalidStateTransition(
                current: actorTag.code,
                expected: SubagentKernelTokens.subagentActorExpectation
            )
        }
        guard let authority = state.activeAuthority else {
            throw AgentKernelError.invalidStateTransition(
                current: state.label,
                expected: State.readyLabel
            )
        }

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

    /// Фиксирует старт делегирования задачи `[MA] -> [SA-N]` в общем корне воркспейса (`createIsolatedSnapshot: false`) и записывает входной бриф.
    func recordSubagentDelegationStart(
        request: SubagentDelegationRequest,
        formattedPrompt: String
    ) async throws -> (slice: SubagentContextSlice, promptEventID: UUID) {
        guard let authority = state.activeAuthority else {
            throw AgentKernelError.invalidStateTransition(
                current: state.label,
                expected: State.readyLabel
            )
        }

        if request.resetContext {
            _ = try await recordSubagentLifecycleTransition(
                actorTag: request.targetAgent,
                state: .sleeping,
                resetMemory: true
            )
        }

        let slice = try await spawnSubagentSlice(
            targetSubagentTag: request.targetAgent,
            taskGoal: request.objective,
            allowedRelativePaths: request.allowedRelativePaths,
            targetContextNodeIDs: request.targetContextNodeIDs,
            resetContext: request.resetContext,
            createIsolatedSnapshot: false
        )

        _ = try await recordSubagentLifecycleTransition(
            actorTag: request.targetAgent,
            state: .working,
            resetMemory: false
        )

        let offloadedPrompt = try await offloadTextIfNeeded(formattedPrompt, sessionID: authority.sessionID)
        let promptEvent = try await recordAndPublish(
            sessionID: authority.sessionID,
            actorTag: request.targetAgent,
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

    /// Усекает связанные записи в `events-SA-N.jsonl` и `telemetry-SA-N.jsonl` при откате родительского хода `[MA]`.
    func rollbackSpawnedSubagentEventsIfNeeded(
        fromRemovedParentEvents removedParentEvents: [AgentSessionEvent],
        sessionID: UUID
    ) async {
        var earliestSliceIDBySubagent: [AgentActorTag: UUID] = [:]
        for event in removedParentEvents {
            guard case let .subagentSpawned(slice) = event.payload,
                  slice.targetSubagentTag.isSubAgent else {
                continue
            }
            if earliestSliceIDBySubagent[slice.targetSubagentTag] == nil {
                earliestSliceIDBySubagent[slice.targetSubagentTag] = slice.id
            }
        }

        for (subagentTag, earliestSliceID) in earliestSliceIDBySubagent {
            let subagentEvents = (try? await sessionStore.loadEvents(sessionID: sessionID, actorTag: subagentTag)) ?? []
            guard let matchingSpawnEvent = subagentEvents.first(where: { event in
                if case let .subagentSpawned(slice) = event.payload {
                    return slice.id == earliestSliceID
                }
                return false
            }) else {
                continue
            }

            let removedSubagentEvents = (try? await sessionStore.truncateEventsFrom(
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
