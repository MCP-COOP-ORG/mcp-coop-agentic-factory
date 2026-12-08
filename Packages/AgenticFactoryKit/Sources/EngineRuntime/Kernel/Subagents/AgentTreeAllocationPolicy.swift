// ABOUTME: EngineRuntime/Kernel/Subagents/AgentTreeAllocationPolicy.swift
// ROLE: Чистая политика выделения экземпляров агентов, проверки maxDelegationDepth, циклов, BFS-обхода и сборки SquadPlanRoster.
// BOUNDARIES: Чистые nonisolated Sendable-типы без блокировок, I/O и зависимостей от UI.
// CONTEXT: Выделяет чистые алгоритмы рекурсивного дерева отчётности из потокобезопасного хранилища SessionAgentTreeRegistry.

package import Domain
package import Foundation

/// Ошибки построения и валидации рекурсивного дерева агентов сессии.
package enum SessionAgentTreeError: Error, LocalizedError, Sendable, Equatable {
    case rootDelegationTargetForbidden(rootID: AgentInstanceID, availableRoles: String)
    case selfOrAncestorDelegationForbidden(parentID: AgentInstanceID, targetID: AgentInstanceID)
    case parentAgentDismissed(parentID: AgentInstanceID)
    case maxDelegationDepthExceeded(parentID: AgentInstanceID, requestedDepth: Int, maxDepth: Int)
    case agentBusy(agentID: AgentInstanceID)

    private enum ErrorTokens {
        static let rootForbiddenPrefix = "Cannot delegate child task to root coordinator '"
        static let rootForbiddenInfix = "'. Available specialist roles: "
        static let cyclePrefix = "Cannot delegate from '"
        static let cycleInfix = "' to self or ancestor '"
        static let cycleSuffix = "' in the reporting tree."
        static let parentDismissedPrefix = "Parent agent '"
        static let parentDismissedSuffix = "' has been dismissed and cannot spawn child agents."
        static let depthPrefix = "[MAX_DELEGATION_DEPTH_EXCEEDED]: Parent agent '"
        static let depthInfixRequested = "' attempted to spawn child at depth "
        static let depthInfixLimit = ", exceeding session maxDelegationDepth ("
        static let depthSuffix = "). Execute directly or return findings via complete_handoff."
        static let busyPrefix = "Agent "
        static let busySuffix = " is already executing a turn. Wait for completion or target another agent_id."
    }

    package var errorDescription: String? {
        switch self {
        case let .rootDelegationTargetForbidden(rootID, availableRoles):
            "\(ErrorTokens.rootForbiddenPrefix)\(rootID.rawValue)\(ErrorTokens.rootForbiddenInfix)\(availableRoles)"
        case let .selfOrAncestorDelegationForbidden(parentID, targetID):
            "\(ErrorTokens.cyclePrefix)\(parentID.rawValue)\(ErrorTokens.cycleInfix)\(targetID.rawValue)\(ErrorTokens.cycleSuffix)"
        case let .parentAgentDismissed(parentID):
            "\(ErrorTokens.parentDismissedPrefix)\(parentID.rawValue)\(ErrorTokens.parentDismissedSuffix)"
        case let .maxDelegationDepthExceeded(parentID, requestedDepth, maxDepth):
            "\(ErrorTokens.depthPrefix)\(parentID.rawValue)\(ErrorTokens.depthInfixRequested)\(requestedDepth)\(ErrorTokens.depthInfixLimit)\(maxDepth)\(ErrorTokens.depthSuffix)"
        case let .agentBusy(agentID):
            "\(ErrorTokens.busyPrefix)\(agentID.displayLabel)\(ErrorTokens.busySuffix)"
        }
    }
}

/// Запрос на спавн нового или тёплое пробуждение `Standby`-экземпляра дочернего агента в дереве сессии.
package struct ChildAgentAllocationRequest: Sendable {
    package let sessionID: UUID
    package let parentAgentID: AgentInstanceID
    package let roleSpec: SystemHarnessAgentRoleSpec
    package let explicitAgentID: AgentInstanceID?
    package let isolationMode: AgentWorkspaceIsolationMode
    package let allowedRelativePaths: [String]
    package let skillParameters: [String: String]
    package let inboundHandoffIDs: [HandoffID]
    package let objectiveSummary: String
    package let resetContext: Bool

    package init(
        sessionID: UUID,
        parentAgentID: AgentInstanceID,
        roleSpec: SystemHarnessAgentRoleSpec,
        explicitAgentID: AgentInstanceID? = nil,
        isolationMode: AgentWorkspaceIsolationMode = .sharedDisjointPaths,
        allowedRelativePaths: [String] = [],
        skillParameters: [String: String] = [:],
        inboundHandoffIDs: [HandoffID] = [],
        objectiveSummary: String,
        resetContext: Bool = false
    ) {
        self.sessionID = sessionID
        self.parentAgentID = parentAgentID
        self.roleSpec = roleSpec
        self.explicitAgentID = explicitAgentID
        self.isolationMode = isolationMode
        self.allowedRelativePaths = allowedRelativePaths
        self.skillParameters = skillParameters
        self.inboundHandoffIDs = inboundHandoffIDs
        self.objectiveSummary = objectiveSummary
        self.resetContext = resetContext
    }
}

/// Результат выделения или повторного пробуждения дочернего экземпляра агента в дереве сессии.
package struct ChildAgentAllocationOutcome: Sendable, Equatable {
    package let descriptor: AgentInstanceDescriptor
    package let isNewlySpawned: Bool
    package let isWarmStandbyReuse: Bool
    package let effectiveResetContext: Bool
    package let squadRoster: SquadPlanRoster

    package init(
        descriptor: AgentInstanceDescriptor,
        isNewlySpawned: Bool,
        isWarmStandbyReuse: Bool,
        effectiveResetContext: Bool,
        squadRoster: SquadPlanRoster
    ) {
        self.descriptor = descriptor
        self.isNewlySpawned = isNewlySpawned
        self.isWarmStandbyReuse = isWarmStandbyReuse
        self.effectiveResetContext = effectiveResetContext
        self.squadRoster = squadRoster
    }
}

/// Снимок состояния дерева агентов одной сессии для чистых вычислений `AgentTreeAllocationEvaluator`.
struct SessionAgentTreeState: Sendable {
    var preset: SystemHarnessSessionPreset
    var rootAgentID: AgentInstanceID
    var descriptorsByID: [AgentInstanceID: AgentInstanceDescriptor] = [:]
    var orderedAgentIDs: [AgentInstanceID] = []
    var latestObjectivesByID: [AgentInstanceID: String] = [:]
    var hasWarmHistoryByID: Set<AgentInstanceID> = []
}

/// Чистый вычислитель правил выделения `AgentInstanceID`, проверки циклов, BFS-поддерева и проекции `SquadPlanRoster`.
enum AgentTreeAllocationEvaluator: Sendable {
    static let defaultRosterTitle = "Active Session Squad"

    static func selectTargetAgentID(
        request: ChildAgentAllocationRequest,
        parentID: AgentInstanceID,
        in tree: SessionAgentTreeState
    ) throws(SessionAgentTreeError) -> AgentInstanceID {
        if let explicitID = request.explicitAgentID {
            if explicitID == tree.rootAgentID {
                throw .rootDelegationTargetForbidden(rootID: tree.rootAgentID, availableRoles: "")
            }
            if isSelfOrAncestor(candidateID: explicitID, of: parentID, in: tree) {
                throw .selfOrAncestorDelegationForbidden(parentID: parentID, targetID: explicitID)
            }
            if let existing = tree.descriptorsByID[explicitID], existing.lifecycleState == .working {
                throw .agentBusy(agentID: explicitID)
            }
            return explicitID
        }

        for candidateID in tree.orderedAgentIDs {
            guard let existing = tree.descriptorsByID[candidateID],
                  existing.roleSlug == request.roleSpec.roleSlug,
                  existing.parentAgentID == parentID,
                  existing.lifecycleState == .standby else {
                continue
            }
            return candidateID
        }

        var ordinal = AgentInstanceID.defaultOrdinal
        while true {
            let candidate = AgentInstanceID(roleSlug: request.roleSpec.roleSlug, ordinal: ordinal)
            if let existing = tree.descriptorsByID[candidate] {
                if existing.lifecycleState == .dismissed,
                   !isSelfOrAncestor(candidateID: candidate, of: parentID, in: tree) {
                    return candidate
                }
                ordinal += 1
            } else {
                return candidate
            }
        }
    }

    static func isSelfOrAncestor(
        candidateID: AgentInstanceID,
        of parentID: AgentInstanceID,
        in tree: SessionAgentTreeState
    ) -> Bool {
        var cursor: AgentInstanceID? = parentID
        var visited = Set<AgentInstanceID>()
        while let current = cursor, visited.insert(current).inserted {
            if current == candidateID {
                return true
            }
            cursor = tree.descriptorsByID[current]?.parentAgentID
        }
        return false
    }

    static func collectSubtree(
        in tree: SessionAgentTreeState,
        from targetAgentID: AgentInstanceID,
        includeDismissed: Bool
    ) -> [AgentInstanceDescriptor] {
        if targetAgentID == tree.rootAgentID || targetAgentID.isDefaultRoot {
            return tree.orderedAgentIDs
                .compactMap { tree.descriptorsByID[$0] }
                .filter { includeDismissed || $0.lifecycleState.isActiveInSession }
        }
        guard let startDesc = tree.descriptorsByID[targetAgentID] else {
            return []
        }
        var visited: Set<AgentInstanceID> = [targetAgentID]
        var queue: [AgentInstanceDescriptor] = [startDesc]
        var cursor = 0
        while cursor < queue.count {
            let current = queue[cursor]
            cursor += 1
            for candidateID in tree.orderedAgentIDs where !visited.contains(candidateID) {
                guard let candidate = tree.descriptorsByID[candidateID],
                      candidate.parentAgentID == current.id,
                      includeDismissed || candidate.lifecycleState.isActiveInSession else {
                    continue
                }
                visited.insert(candidateID)
                queue.append(candidate)
            }
        }
        return queue
    }

    static func buildSquadRoster(in tree: SessionAgentTreeState) -> SquadPlanRoster {
        let members: [SquadPlanMemberSpec] = tree.orderedAgentIDs.compactMap { id in
            guard let desc = tree.descriptorsByID[id],
                  let parentID = desc.parentAgentID,
                  desc.lifecycleState.isActiveInSession else {
                return nil
            }
            return SquadPlanMemberSpec(
                id: desc.id,
                roleSlug: desc.roleSlug,
                displayName: desc.displayName,
                department: desc.department,
                parentAgentID: parentID,
                objectiveSummary: tree.latestObjectivesByID[id] ?? desc.displayName,
                allowedRelativePaths: desc.allowedRelativePaths,
                workspaceMode: desc.isolationMode
            )
        }
        return SquadPlanRoster(title: defaultRosterTitle, members: members, isApprovedByUser: true)
    }

    static func mergeUniqueHandoffs(prior: [HandoffID], added: [HandoffID]) -> [HandoffID] {
        var combined = prior
        for id in added where !combined.contains(id) {
            combined.append(id)
        }
        return combined
    }

    static func replacingState(
        _ descriptor: AgentInstanceDescriptor,
        lifecycleState: AgentLifecycleState,
        outboundHandoffIDs: [HandoffID]? = nil
    ) -> AgentInstanceDescriptor {
        AgentInstanceDescriptor(
            id: descriptor.id,
            roleSlug: descriptor.roleSlug,
            displayName: descriptor.displayName,
            department: descriptor.department,
            parentAgentID: descriptor.parentAgentID,
            depth: descriptor.depth,
            isolationMode: descriptor.isolationMode,
            allowedRelativePaths: descriptor.allowedRelativePaths,
            skillParameters: descriptor.skillParameters,
            inboundHandoffIDs: descriptor.inboundHandoffIDs,
            outboundHandoffIDs: outboundHandoffIDs ?? descriptor.outboundHandoffIDs,
            lifecycleState: lifecycleState,
            createdAt: descriptor.createdAt
        )
    }
}
