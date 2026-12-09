// ABOUTME: EngineRuntime/Kernel/Subagents/SessionAgentTreeRegistry.swift
// ROLE: Потокобезопасный реестр единого рекурсивного дерева экземпляров агентов (AgentInstanceDescriptor) в рамках сессии.
// BOUNDARIES: Nonisolated Sendable-сервис на базе MutexBox; запрещены файловый/сетевой I/O, удержание блокировки поверх await и UI-импорты.
// CONTEXT: Управляет корнем из SystemHarnessSessionPreset, глубиной maxDelegationDepth, тёплым Standby-переиспользованием и каскадом поддеревьев.

package import Domain
package import Foundation
import CommonFoundation
import SystemHarness

/// Потокобезопасный реестр живого рекурсивного дерева `AgentInstanceDescriptor` для всех активных сессий.
package final class SessionAgentTreeRegistry: Sendable {
    private enum TreeTokens {
        static let rootDepth = 0
    }

    private let systemHarnessProvider: any SystemHarnessProviding
    private let maxDelegationDepthOverride: Int?
    private let sessions = MutexBox<[UUID: SessionAgentTreeState]>([:])

    package init(
        systemHarnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared,
        maxDelegationDepthOverride: Int? = nil
    ) {
        self.systemHarnessProvider = systemHarnessProvider
        self.maxDelegationDepthOverride = maxDelegationDepthOverride
    }

    /// Гарантирует инициализацию единственного корневого агента сессии из `SystemHarnessSessionPreset` (`0` лишних
    /// ролей-призраков).
    @discardableResult
    package func ensureRootInitialized(
        sessionID: UUID,
        preset: SystemHarnessSessionPreset? = nil
    ) -> AgentInstanceDescriptor {
        let resolvedPreset = resolveEffectivePreset(explicitPreset: preset)
        return sessions.withLock { map in
            var tree = ensureSessionTreeLocked(in: &map, sessionID: sessionID, preset: resolvedPreset)
            let rootDesc = tree.descriptorsByID[tree.rootAgentID] ?? makeRootDescriptor(preset: tree.preset)
            tree.descriptorsByID[tree.rootAgentID] = rootDesc
            map[sessionID] = tree
            return rootDesc
        }
    }

    /// Обновляет `SystemHarnessSessionPreset` для существующей или новой сессии; если в дереве только корень и
    /// изменилась корневая роль, заменяет корневой дескриптор.
    @discardableResult
    package func updateSessionPreset(
        sessionID: UUID,
        preset: SystemHarnessSessionPreset
    ) -> AgentInstanceDescriptor {
        let resolvedPreset = resolveEffectivePreset(explicitPreset: preset)
        return sessions.withLock { map in
            guard var tree = map[sessionID] else {
                let fresh = ensureSessionTreeLocked(in: &map, sessionID: sessionID, preset: resolvedPreset)
                return fresh.descriptorsByID[fresh.rootAgentID] ?? makeRootDescriptor(preset: resolvedPreset)
            }
            tree.preset = resolvedPreset
            let nextRootDesc = makeRootDescriptor(preset: resolvedPreset)
            let onlyRootExists = tree.orderedAgentIDs == [tree.rootAgentID]
            if onlyRootExists, nextRootDesc.id != tree.rootAgentID {
                tree.descriptorsByID.removeValue(forKey: tree.rootAgentID)
                tree.rootAgentID = nextRootDesc.id
                tree.descriptorsByID[nextRootDesc.id] = nextRootDesc
                tree.orderedAgentIDs = [nextRootDesc.id]
            } else if tree.descriptorsByID[tree.rootAgentID] == nil {
                tree.descriptorsByID[tree.rootAgentID] = nextRootDesc
            }
            map[sessionID] = tree
            return tree.descriptorsByID[tree.rootAgentID] ?? nextRootDesc
        }
    }

    /// Возвращает сохранённый пресет сессии или `nil`, если дерево сессии ещё не инициализировано.
    package func sessionPreset(in sessionID: UUID) -> SystemHarnessSessionPreset? {
        sessions.read { map in map[sessionID]?.preset }
    }

    /// Обновляет `maxDelegationDepth` в пресете сессии (например, из конфигурации проекта).
    package func updateMaxDelegationDepth(sessionID: UUID, maxDelegationDepth: Int) {
        let clamped = min(
            AgentToolTokens.maxConfigurableDelegationDepth,
            max(AgentToolTokens.minDelegationDepth, maxDelegationDepth)
        )
        let basePreset = sessionPreset(in: sessionID) ?? resolveEffectivePreset(explicitPreset: nil)
        guard basePreset.maxDelegationDepth != clamped else { return }
        _ = updateSessionPreset(
            sessionID: sessionID,
            preset: SystemHarnessSessionPreset(
                rootRoleSlug: basePreset.rootRoleSlug,
                maxDelegationDepth: clamped
            )
        )
    }

    /// Возвращает идентификатор корневого агента сессии (или `.defaultRoot`, если сессия ещё не инициализирована).
    package func rootAgentID(in sessionID: UUID) -> AgentInstanceID {
        sessions.read { map in map[sessionID]?.rootAgentID ?? .defaultRoot }
    }

    package func allAgents(in sessionID: UUID) -> [AgentInstanceDescriptor] {
        sessions.read { map in
            guard let tree = map[sessionID] else { return [] }
            return tree.orderedAgentIDs.compactMap { tree.descriptorsByID[$0] }
        }
    }

    package func activeAgents(in sessionID: UUID) -> [AgentInstanceDescriptor] {
        allAgents(in: sessionID).filter(\.lifecycleState.isActiveInSession)
    }

    package func descriptor(sessionID: UUID, agentID: AgentInstanceID) -> AgentInstanceDescriptor? {
        sessions.read { map in map[sessionID]?.descriptorsByID[agentID] }
    }

    package func parentAgentID(sessionID: UUID, of agentID: AgentInstanceID) -> AgentInstanceID? {
        descriptor(sessionID: sessionID, agentID: agentID)?.parentAgentID
    }

    /// Атомарно проверяет `maxDelegationDepth`, выделяет новый `AgentInstanceID` или пробуждает тёплый `Standby`.
    package func allocateOrWakeChild(
        _ request: ChildAgentAllocationRequest,
        availableRolesSummary: String
    ) throws(SessionAgentTreeError) -> ChildAgentAllocationOutcome {
        let defaultPreset = resolveEffectivePreset(explicitPreset: nil)
        let result: Result<ChildAgentAllocationOutcome, SessionAgentTreeError> = sessions.withLock { map in
            do {
                return try .success(performAllocationLocked(
                    request: request,
                    availableRolesSummary: availableRolesSummary,
                    defaultPreset: defaultPreset,
                    in: &map
                ))
            } catch let treeError as SessionAgentTreeError {
                return .failure(treeError)
            } catch {
                return .failure(.agentBusy(agentID: request.parentAgentID))
            }
        }
        return try result.get()
    }

    package func recordOutboundHandoff(
        sessionID: UUID,
        authorAgentID: AgentInstanceID,
        handoffID: HandoffID
    ) {
        sessions.withLock { map in
            guard var tree = map[sessionID], let existing = tree.descriptorsByID[authorAgentID] else { return }
            let updatedOutbound = AgentTreeAllocationEvaluator.mergeUniqueHandoffs(
                prior: existing.outboundHandoffIDs,
                added: [handoffID]
            )
            tree.descriptorsByID[authorAgentID] = AgentTreeAllocationEvaluator.replacingState(
                existing,
                lifecycleState: existing.lifecycleState,
                outboundHandoffIDs: updatedOutbound
            )
            map[sessionID] = tree
        }
    }

    @discardableResult
    package func transitionLifecycleState(
        sessionID: UUID,
        agentID: AgentInstanceID,
        to state: AgentLifecycleState,
        markWarmHistory: Bool = false,
        clearWarmHistory: Bool = false
    ) -> (descriptor: AgentInstanceDescriptor?, roster: SquadPlanRoster?) {
        sessions.withLock { map in
            guard var tree = map[sessionID], let existing = tree.descriptorsByID[agentID] else { return (nil, nil) }
            let updated = AgentTreeAllocationEvaluator.replacingState(existing, lifecycleState: state)
            tree.descriptorsByID[agentID] = updated
            if markWarmHistory {
                tree.hasWarmHistoryByID.insert(agentID)
            }
            if clearWarmHistory || state == .dismissed {
                tree.hasWarmHistoryByID.remove(agentID)
            }
            let roster = AgentTreeAllocationEvaluator.buildSquadRoster(in: tree)
            map[sessionID] = tree
            return (updated, roster)
        }
    }

    /// Возвращает упорядоченное в ширину (BFS) поддерево `[targetAgentID] + все потомки любой глубины`.
    package func descendantSubtree(
        sessionID: UUID,
        from targetAgentID: AgentInstanceID,
        includeDismissed: Bool = false
    ) -> [AgentInstanceDescriptor] {
        sessions.read { map in
            guard let tree = map[sessionID] else { return [] }
            return AgentTreeAllocationEvaluator.collectSubtree(
                in: tree,
                from: targetAgentID,
                includeDismissed: includeDismissed
            )
        }
    }

    package func currentSquadRoster(sessionID: UUID) -> SquadPlanRoster {
        sessions.read { map in
            guard let tree = map[sessionID] else {
                return SquadPlanRoster(
                    title: AgentTreeAllocationEvaluator.defaultRosterTitle,
                    members: [],
                    isApprovedByUser: true
                )
            }
            return AgentTreeAllocationEvaluator.buildSquadRoster(in: tree)
        }
    }

    package func evictSession(_ sessionID: UUID) {
        sessions.withLock { map in _ = map.removeValue(forKey: sessionID) }
    }

    // MARK: - Приватные мутации состояния под MutexBox

    private func performAllocationLocked(
        request: ChildAgentAllocationRequest,
        availableRolesSummary: String,
        defaultPreset: SystemHarnessSessionPreset,
        in map: inout [UUID: SessionAgentTreeState]
    ) throws(SessionAgentTreeError) -> ChildAgentAllocationOutcome {
        var tree = ensureSessionTreeLocked(in: &map, sessionID: request.sessionID, preset: defaultPreset)
        let parentDesc = resolveOrSeedParentLocked(parentID: request.parentAgentID, in: &tree)
        guard parentDesc.lifecycleState != .dismissed else {
            throw .parentAgentDismissed(parentID: request.parentAgentID)
        }
        if request.roleSpec.roleSlug.caseInsensitiveCompare(tree.preset.rootRoleSlug) == .orderedSame {
            throw .rootDelegationTargetForbidden(rootID: tree.rootAgentID, availableRoles: availableRolesSummary)
        }

        let childDepth = parentDesc.depth + 1
        let maxDepth = maxDelegationDepthOverride ?? tree.preset.maxDelegationDepth
        guard childDepth <= maxDepth else {
            throw .maxDelegationDepthExceeded(parentID: parentDesc.id, requestedDepth: childDepth, maxDepth: maxDepth)
        }

        let targetID = try AgentTreeAllocationEvaluator.selectTargetAgentID(
            request: request,
            parentID: parentDesc.id,
            in: tree
        )
        let existing = tree.descriptorsByID[targetID]
        let wasDismissed = existing?.lifecycleState == .dismissed
        let effectiveReset = request.resetContext || wasDismissed
        let isWarmReuse = (existing != nil) && !wasDismissed && tree.hasWarmHistoryByID
            .contains(targetID) && !effectiveReset
        let isNewlySpawned = (existing == nil) || wasDismissed
        let updatedDescriptor = Self.makeChildDescriptor(
            targetID: targetID,
            parentID: parentDesc.id,
            childDepth: childDepth,
            existing: effectiveReset ? nil : existing,
            request: request
        )

        if !tree.orderedAgentIDs.contains(targetID) {
            tree.orderedAgentIDs.append(targetID)
        }
        tree.descriptorsByID[targetID] = updatedDescriptor
        tree.latestObjectivesByID[targetID] = String(
            request.objectiveSummary.prefix(SquadOrchestrationTokens.maxSquadObjectivePreviewLength)
        )
        if effectiveReset {
            tree.hasWarmHistoryByID.remove(targetID)
        }
        let roster = AgentTreeAllocationEvaluator.buildSquadRoster(in: tree)
        map[request.sessionID] = tree
        return ChildAgentAllocationOutcome(
            descriptor: updatedDescriptor,
            isNewlySpawned: isNewlySpawned,
            isWarmStandbyReuse: isWarmReuse,
            effectiveResetContext: effectiveReset,
            squadRoster: roster
        )
    }

    private static func makeChildDescriptor(
        targetID: AgentInstanceID,
        parentID: AgentInstanceID,
        childDepth: Int,
        existing: AgentInstanceDescriptor?,
        request: ChildAgentAllocationRequest
    ) -> AgentInstanceDescriptor {
        let mergedInbound = AgentTreeAllocationEvaluator.mergeUniqueHandoffs(
            prior: existing?.inboundHandoffIDs ?? [],
            added: request.inboundHandoffIDs
        )
        return AgentInstanceDescriptor(
            id: targetID,
            roleSlug: request.roleSpec.roleSlug,
            displayName: targetID.displayLabel,
            department: request.roleSpec.department,
            parentAgentID: parentID,
            depth: childDepth,
            isolationMode: request.isolationMode,
            allowedRelativePaths: request.allowedRelativePaths,
            skillParameters: request.skillParameters,
            inboundHandoffIDs: mergedInbound,
            outboundHandoffIDs: existing?.outboundHandoffIDs ?? [],
            lifecycleState: .working,
            createdAt: existing?.createdAt ?? Date()
        )
    }

    private func resolveEffectivePreset(explicitPreset: SystemHarnessSessionPreset?) -> SystemHarnessSessionPreset {
        let base = explicitPreset ?? systemHarnessProvider.defaultSessionPreset
        guard let maxDelegationDepthOverride else { return base }
        return SystemHarnessSessionPreset(
            id: base.id,
            displayName: base.displayName,
            rootRoleSlug: base.rootRoleSlug,
            availableRoleSlugs: base.availableRoleSlugs,
            maxDelegationDepth: maxDelegationDepthOverride
        )
    }

    private func ensureSessionTreeLocked(
        in map: inout [UUID: SessionAgentTreeState],
        sessionID: UUID,
        preset: SystemHarnessSessionPreset
    ) -> SessionAgentTreeState {
        if let existing = map[sessionID] {
            return existing
        }
        let rootDesc = makeRootDescriptor(preset: preset)
        let fresh = SessionAgentTreeState(
            preset: preset,
            rootAgentID: rootDesc.id,
            descriptorsByID: [rootDesc.id: rootDesc],
            orderedAgentIDs: [rootDesc.id]
        )
        map[sessionID] = fresh
        return fresh
    }

    private func makeRootDescriptor(preset: SystemHarnessSessionPreset) -> AgentInstanceDescriptor {
        let rootSpec = systemHarnessProvider.roleSpec(forRoleSlug: preset.rootRoleSlug)
        let rootID = AgentInstanceID(roleSlug: rootSpec.roleSlug, ordinal: AgentInstanceID.defaultOrdinal)
        return AgentInstanceDescriptor(
            id: rootID,
            roleSlug: rootSpec.roleSlug,
            displayName: rootID.displayLabel,
            department: rootSpec.department,
            parentAgentID: nil,
            depth: TreeTokens.rootDepth,
            lifecycleState: .standby
        )
    }

    private func resolveOrSeedParentLocked(
        parentID: AgentInstanceID,
        in tree: inout SessionAgentTreeState
    ) -> AgentInstanceDescriptor {
        if let existing = tree.descriptorsByID[parentID] {
            return existing
        }
        let parentSpec = systemHarnessProvider.roleSpec(for: parentID)
        let seeded = AgentInstanceDescriptor(
            id: parentID,
            roleSlug: parentSpec.roleSlug,
            displayName: parentID.displayLabel,
            department: parentSpec.department,
            parentAgentID: nil,
            depth: TreeTokens.rootDepth,
            lifecycleState: .working
        )
        tree.descriptorsByID[parentID] = seeded
        if !tree.orderedAgentIDs.contains(parentID) {
            tree.orderedAgentIDs.insert(parentID, at: 0)
        }
        return seeded
    }
}
