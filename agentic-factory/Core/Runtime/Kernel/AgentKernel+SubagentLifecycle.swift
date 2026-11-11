//
//  AgentKernel+SubagentLifecycle.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Kernel
//  Расширение актора AgentKernel для конкурентного исполнения резидентных саб-агентов (activeExecutingAgents), записи маркеров жизненного цикла .subagentStateChanged, сброса 5-контурного кэша и каскадного отката Undo (SDD AC-3, AC-6, AC-8, AC-11 / SRP / Clean Architecture / Swift 6 Actor / Zero Magic)
//

import Foundation

extension AgentKernel {
    private enum SubagentKernelTokens {
        static let subagentActorExpectation = "subAgent(1..N)"
        static let idleSubagentExpectation = "idleActor"
    }

    // MARK: - Конкурентное управление активными ходами [MA] и [SA-1..N] (AC-3, AC-4)

    /// Регистрирует старт конкурентного исполнения хода для `[MA]` или `[SA-N]` без ложного `invalidStateTransition`,
    /// когда `[MA]` уже находится в `.executingTurn` и делегирует задачи саб-агентам параллельно (`AC-3`, `AC-4`).
    @discardableResult
    public func beginAgentTurnExecution(_ actorTag: AgentActorTag) throws(AgentKernelError) -> WorkspaceAuthority {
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

    /// Завершает регистрацию конкурентного хода агента и возвращает ядро в `.ready`, когда все активные агенты завершили работу (`AC-3`).
    public func endAgentTurnExecution(_ actorTag: AgentActorTag) {
        activeExecutingAgents.remove(actorTag)
        if activeExecutingAgents.isEmpty, case let .executingTurn(authority) = state {
            state = .ready(authority)
        }
    }

    /// Принудительно снимает флаги активного исполнения всех агентов и возвращает ядро в `.ready`
    /// (вызывается при каскадном `Stop` родительского `[MA]` или переключении/удалении сессии во время стриминга).
    public func cancelAllActiveTurnExecutions() {
        activeExecutingAgents.removeAll()
        if case let .executingTurn(authority) = state {
            state = .ready(authority)
        }
    }

    // MARK: - Маркеры жизненного цикла и сброс памяти саб-агента (AC-3, AC-6, AC-11)

    /// Персистентно фиксирует переход жизненного цикла саб-агента (`sleeping`, `working`, `standby`, `stopped`) в `events-SA-N.jsonl`,
    /// публикует событие в `AgentEventBus` и при `resetMemory == true` инвалидирует ветки `promptCacheCoordinator` и `readCacheStore` (`AC-3`, `AC-6`, `AC-11`).
    @discardableResult
    public func recordSubagentLifecycleTransition(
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

    /// Фиксирует старт делегирования задачи `[MA] -> [SA-N]` в общем корне рабочей области (`createIsolatedSnapshot: false` — `AC-8`),
    /// опционально сбрасывая предшествующую память (`reset_context: true` — `AC-6`), и записывает входной бриф в `events-SA-N.jsonl`
    /// без перезаписи `lastSubmittedUserPromptEventID` родительского хода `[MA]`.
    public func recordSubagentDelegationStart(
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

    // MARK: - Каскадный откат журналов саб-агентов при Undo родительского хода [MA] (AC-8)

    /// При откате хода пользователя на `[MA]` усекает связанные записи в `events-SA-N.jsonl` и `telemetry-SA-N.jsonl`,
    /// порождённые в рамках отменённых ходов родителя (`100% DRY`).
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
