// ABOUTME: EngineRuntime/Kernel/AgentKernel+SubagentLifecycle.swift
// ROLE: Конкурентное управление активными ходами агентов дерева, изоляция SubagentContextSlice, сброс кешей и рекурсивный откат JSONL.
// BOUNDARIES: Расширение актора AgentKernel; запрещены @MainActor, SwiftUI, @Observable и AppStrings.
// CONTEXT: Координирует жизненный цикл рекурсивных агентов совместно с SubagentOrchestrationService и SubagentWorkingContextTracker.

package import Domain
package import EngineSandbox
package import Foundation

/// Параметры создания изолированного среза контекста дочернего агента `SubagentContextSlice`.
package struct SubagentSliceSpawnSpec: Sendable {
    package let sessionID: UUID
    package let targetAgentID: AgentInstanceID
    package let parentAgentID: AgentInstanceID
    package let depth: Int
    package let roleSlug: String
    package let taskGoal: String
    package let allowedRelativePaths: [String]
    package let targetContextNodeIDs: [String]
    package let inboundHandoffIDs: [HandoffID]
    package let skillParameters: [String: String]
    package let resetContext: Bool
    package let createIsolatedSnapshot: Bool
    package let precreatedSnapshot: IsolatedWorkspaceSnapshot?

    package init(
        sessionID: UUID,
        targetAgentID: AgentInstanceID,
        parentAgentID: AgentInstanceID = .defaultRoot,
        depth: Int = 1,
        roleSlug: String? = nil,
        taskGoal: String,
        allowedRelativePaths: [String] = [],
        targetContextNodeIDs: [String] = [],
        inboundHandoffIDs: [HandoffID] = [],
        skillParameters: [String: String] = [:],
        resetContext: Bool = false,
        createIsolatedSnapshot: Bool = false,
        precreatedSnapshot: IsolatedWorkspaceSnapshot? = nil
    ) {
        self.sessionID = sessionID
        self.targetAgentID = targetAgentID
        self.parentAgentID = parentAgentID
        self.depth = max(1, depth)
        self.roleSlug = roleSlug ?? targetAgentID.roleSlug
        self.taskGoal = taskGoal
        self.allowedRelativePaths = allowedRelativePaths
        self.targetContextNodeIDs = targetContextNodeIDs
        self.inboundHandoffIDs = inboundHandoffIDs
        self.skillParameters = skillParameters
        self.resetContext = resetContext
        self.createIsolatedSnapshot = createIsolatedSnapshot
        self.precreatedSnapshot = precreatedSnapshot
    }
}

package extension AgentKernel {
    private enum SubagentKernelTokens {
        static let subagentActorExpectation = "childAgent"
        static let idleSubagentExpectation = "idleActor"
    }

    /// Регистрирует старт конкурентного исполнения хода для любого экземпляра агента в дереве сессии.
    @discardableResult
    func beginAgentTurnExecution(
        sessionID: UUID,
        actorTag: AgentActorTag
    ) throws(AgentKernelError) -> WorkspaceAuthority {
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

    /// Предоставляет инъектированный сервис изолированных снапшотов `WorkspaceSnapshotService` для `.isolatedCoW`.
    nonisolated var workspaceSnapshotService: WorkspaceSnapshotService {
        snapshotService
    }

    /// Возвращает порядковый номер текущего пользовательского хода корневого агента (для привязки `#H-N` к `Undo`).
    func currentUserTurnSequence(sessionID: UUID) async -> Int {
        let rootEvents = await (try? sessionStore.loadEvents(sessionID: sessionID, actorTag: .defaultRoot)) ?? []
        return rootEvents.count { event in
            if case .userPromptSubmitted = event.payload {
                return true
            }
            return false
        }
    }

    /// Записывает структурное событие жизненного цикла дерева агентов или доски `#H-N` в `JSONL` и публикует в
    /// `AgentEventBus`.
    @discardableResult
    func recordSquadLifecycleEvent(
        sessionID: UUID,
        actorTag: AgentActorTag,
        payload: AgentSessionEventPayload
    ) async throws -> AgentSessionEvent {
        _ = try requireAuthority(for: sessionID)
        return try await recordAndPublish(
            sessionID: sessionID,
            actorTag: actorTag,
            payload: payload
        )
    }

    /// Удаляет активный изолированный CoW/worktree снапшот конкретного агента при его роспуске (`dismiss`).
    func removeAgentIsolatedSnapshot(sessionID: UUID, actorTag: AgentActorTag) async {
        guard let existing = sessions[sessionID]?.activeSnapshotsByAgent.removeValue(forKey: actorTag) else {
            return
        }
        try? await snapshotService.removeSnapshot(existing)
    }

    /// Создаёт изолированный срез контекста `SubagentContextSlice` в рекурсивном дереве отчётности.
    func spawnRecursiveSubagentSlice(
        _ spec: SubagentSliceSpawnSpec
    ) async throws -> SubagentContextSlice {
        let authority = try requireAuthority(for: spec.sessionID)

        var snapshotPath: String?
        if let precreated = spec.precreatedSnapshot {
            sessions[spec.sessionID]?.activeSnapshotsByAgent[spec.targetAgentID] = precreated
            snapshotPath = precreated.snapshotDirectoryPath
        } else if spec.createIsolatedSnapshot {
            let snapshot = try await snapshotService.createSnapshot(for: spec.targetAgentID, authority: authority)
            sessions[spec.sessionID]?.activeSnapshotsByAgent[spec.targetAgentID] = snapshot
            snapshotPath = snapshot.snapshotDirectoryPath
        }

        let parentSpawnEventID = UUID()
        let contextSlice = SubagentContextSlice(
            parentSessionID: authority.sessionID,
            parentEventID: parentSpawnEventID,
            agentID: spec.targetAgentID,
            parentAgentID: spec.parentAgentID,
            depth: spec.depth,
            roleSlug: spec.roleSlug,
            taskGoal: spec.taskGoal,
            allowedRelativePaths: spec.allowedRelativePaths,
            isolatedWorktreePath: snapshotPath,
            targetContextNodeIDs: spec.targetContextNodeIDs,
            inboundHandoffIDs: spec.inboundHandoffIDs,
            skillParameters: spec.skillParameters,
            lifecycleState: .working,
            resetContext: spec.resetContext
        )

        let parentEvent = AgentSessionEvent(
            id: parentSpawnEventID,
            sessionID: authority.sessionID,
            actorTag: spec.parentAgentID,
            payload: .subagentSpawned(contextSlice: contextSlice)
        )
        try await sessionStore.appendEvent(parentEvent)
        await eventBus.publish(parentEvent)

        try await recordAndPublish(
            sessionID: authority.sessionID,
            actorTag: spec.targetAgentID,
            payload: .subagentSpawned(contextSlice: contextSlice)
        )
        return contextSlice
    }

    /// Персистентно фиксирует переход жизненного цикла дочернего агента в `events-<agentID>.jsonl` и при
    /// `resetMemory == true` инвалидирует его кэши.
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

    /// Фиксирует старт делегирования задачи `parentAgentID -> targetAgentID` с поддержкой рекурсивной глубины и CoW.
    func recordSubagentDelegationStart(
        sessionID: UUID,
        request: AgentDelegationSpec,
        formattedPrompt: String,
        parentAgentID: AgentActorTag = .defaultRoot,
        depth: Int = 1,
        precreatedSnapshot: IsolatedWorkspaceSnapshot? = nil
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

        let slice = try await spawnRecursiveSubagentSlice(
            SubagentSliceSpawnSpec(
                sessionID: sessionID,
                targetAgentID: request.targetAgentID,
                parentAgentID: parentAgentID,
                depth: depth,
                roleSlug: request.roleSlug,
                taskGoal: request.objective,
                allowedRelativePaths: request.allowedRelativePaths,
                targetContextNodeIDs: request.targetContextNodeIDs,
                inboundHandoffIDs: request.inputHandoffIDs,
                skillParameters: request.skillParameters,
                resetContext: request.resetContext,
                createIsolatedSnapshot: false,
                precreatedSnapshot: precreatedSnapshot
            )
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

    /// Рекурсивно усекает связанные записи в `events-<agentID>.jsonl` и `telemetry-<agentID>.jsonl` по всему дереву
    /// потомков при откате родительского хода.
    @discardableResult
    func rollbackSpawnedSubagentEventsIfNeeded(
        fromRemovedParentEvents removedParentEvents: [AgentSessionEvent],
        sessionID: UUID
    ) async -> [AgentSessionEvent] {
        var allRemovedDescendantEvents: [AgentSessionEvent] = []
        var pendingBatch: [AgentSessionEvent] = removedParentEvents
        var processedAgents = Set<AgentActorTag>()

        while !pendingBatch.isEmpty {
            var earliestSliceIDByAgent: [AgentActorTag: UUID] = [:]
            for event in pendingBatch {
                guard case let .subagentSpawned(slice) = event.payload,
                      !slice.agentID.isDefaultRoot,
                      !processedAgents.contains(slice.agentID) else {
                    continue
                }
                if earliestSliceIDByAgent[slice.agentID] == nil {
                    earliestSliceIDByAgent[slice.agentID] = slice.id
                }
            }
            pendingBatch.removeAll()

            for (childAgentID, earliestSliceID) in earliestSliceIDByAgent {
                processedAgents.insert(childAgentID)
                let removedFromChild = await truncateChildEventsFromSlice(
                    sessionID: sessionID,
                    childAgentID: childAgentID,
                    earliestSliceID: earliestSliceID
                )
                allRemovedDescendantEvents.append(contentsOf: removedFromChild)
                pendingBatch.append(contentsOf: removedFromChild)
            }
        }
        return allRemovedDescendantEvents
    }

    private func truncateChildEventsFromSlice(
        sessionID: UUID,
        childAgentID: AgentActorTag,
        earliestSliceID: UUID
    ) async -> [AgentSessionEvent] {
        let childEvents = await (try? sessionStore.loadEvents(sessionID: sessionID, actorTag: childAgentID)) ?? []
        guard let matchingSpawnEvent = childEvents.first(where: { event in
            if case let .subagentSpawned(slice) = event.payload {
                return slice.id == earliestSliceID
            }
            return false
        }) else {
            return []
        }

        let removedChildEvents = await (try? sessionStore.truncateEventsFrom(
            eventID: matchingSpawnEvent.id,
            sessionID: sessionID,
            actorTag: childAgentID
        )) ?? []

        var childTurnIDs = Set<UUID>()
        for removedEvent in removedChildEvents {
            switch removedEvent.payload {
            case .userPromptSubmitted:
                childTurnIDs.insert(removedEvent.id)
            case let .subagentSpawned(slice):
                childTurnIDs.insert(slice.id)
            default:
                break
            }
        }
        if !childTurnIDs.isEmpty {
            try? await telemetryStore.truncateStepRecords(
                sessionID: sessionID,
                agentActor: childAgentID,
                removingTurnIDs: childTurnIDs
            )
        }
        return removedChildEvents
    }
}
