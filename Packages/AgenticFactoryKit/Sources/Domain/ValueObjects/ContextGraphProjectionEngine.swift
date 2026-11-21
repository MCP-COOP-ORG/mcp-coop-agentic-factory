// ABOUTME: Domain/ValueObjects/ContextGraphProjectionEngine.swift
// ROLE: Чистый детерминированный движок проекции ContextGraphSnapshot в сцену Mission Map.
// BOUNDARIES: Запрещены зависимости от SwiftUI, AppKit, PresentationState и дискового ввода-вывода.
// CONTEXT: Вычисляет видимые узлы, рёбра, веса 3 линз, Local Focus и скоуп субагентов.

import Foundation

// MARK: - Движок проекции

/// Чистый детерминированный движок проекции `ContextGraphSnapshot` в сцену Mission Map.
package enum ContextGraphProjectionEngine: Sendable {
    private enum Tokens {
        static let autoFadeLabelNodeThreshold = 80
        static let heatSaturationHits = 5.0
        static let architectureIndexBaseWeight = 0.9
        static let architectureMinWeight = 0.2
        static let architectureDegreeWeightScale = 0.8
        static let tokensMinWeight = 0.15
        static let brokenIssueWeight = 0.85
        static let warningIssueWeight = 0.55
        static let healthyWeight = 0.2
    }

    /// Строит проекцию сцены для заданной линзы, фильтров, локального фокуса, скоупа субагентов и живого радара.
    package static func project(
        snapshot: ContextGraphSnapshot,
        lens: ContextGraphLensMode = .architecture,
        filter: ContextGraphFilterCriteria = .default,
        localFocus: ContextGraphLocalFocus? = nil,
        liveActivity: ContextGraphLiveActivityState = .idle,
        subagentContexts: [AgentActorTag: SubagentWorkingContextSnapshot] = [:],
        roleSpecsByTag: [AgentActorTag: SystemHarnessAgentRoleSpec] = [:]
    ) -> ContextGraphProjectedScene {
        guard !snapshot.isEmpty else { return .empty }

        let neighborhoodIDs = localFocus.map {
            computeNeighborhoodIDs(
                in: snapshot,
                centerNodeID: $0.centerNodeID,
                hops: $0.hops
            )
        }

        let normalizedQuery = filter.searchQuery
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()

        let filteredNodes = snapshot.orderedNodes.filter { node in
            if let neighborhoodIDs, !neighborhoodIDs.contains(node.id) {
                return false
            }
            guard filter.includedKinds.contains(node.kind) else { return false }
            if filter.onlyWithIssues && node.validationIssues.isEmpty {
                return false
            }
            if let maxDepth = filter.maxTreeDepth, node.treeDepth > maxDepth {
                return false
            }
            if !normalizedQuery.isEmpty, !matchesSearch(node: node, query: normalizedQuery) {
                return false
            }
            return true
        }

        let visibleIDSet = Set(filteredNodes.map(\.id))
        let visibleEdges = buildVisibleEdges(
            from: filteredNodes,
            visibleIDSet: visibleIDSet,
            liveActivity: liveActivity
        )

        var degreeByID: [String: Int] = [:]
        for edge in visibleEdges {
            degreeByID[edge.sourceID, default: 0] += 1
            degreeByID[edge.targetID, default: 0] += 1
        }

        let maxDegree = max(1, degreeByID.values.max() ?? 1)
        let maxTokens = max(1, filteredNodes.map(\.markdownTokens).max() ?? 1)
        let maxHits = max(
            Tokens.heatSaturationHits,
            Double(liveActivity.visitedNodeHitCounts.values.max() ?? 0)
        )
        let scopedIDs = resolveScopedNodeIDs(
            snapshot: snapshot,
            actorTag: filter.scopedActorTag,
            subagentContexts: subagentContexts,
            roleSpecsByTag: roleSpecsByTag
        )
        let untrackedCount = snapshot.untrackedSwiftRelativePaths.count

        let projectedNodes = filteredNodes.map { node in
            let degree = degreeByID[node.id, default: 0]
            let hits = liveActivity.visitedNodeHitCounts[node.id, default: 0]
            let heatLevel = min(1.0, Double(hits) / maxHits)
            let isPulsing = liveActivity.activeNodeIDs.contains(node.id)
            let hasUntracked = node.kind == .index && untrackedCount > 0
            let isTurnZero = node.treeDepth <= ContextGraphTokens.maxTurnZeroTreeDepth
                && node.kind.isTurnZeroIndexEligible
            let isInScope = scopedIDs?.contains(node.id) ?? true
            let radius = normalizedRadius(
                for: node,
                lens: lens,
                degree: degree,
                maxDegree: maxDegree,
                maxTokens: maxTokens,
                heatLevel: heatLevel,
                isPulsing: isPulsing,
                hasUntracked: hasUntracked
            )

            return ContextGraphProjectedNode(
                node: node,
                degree: degree,
                normalizedRadius: radius,
                isTurnZeroIncluded: isTurnZero,
                isInActorScope: isInScope,
                isDimmed: scopedIDs != nil && !isInScope,
                heatLevel: heatLevel,
                isPulsing: isPulsing,
                lastAccessedBy: liveActivity.lastAccessedByActor[node.id],
                hasUntrackedWarning: hasUntracked
            )
        }

        let totalIssueCount = snapshot.orderedNodes.reduce(0) { $0 + $1.validationIssues.count }
        return ContextGraphProjectedScene(
            visibleNodes: projectedNodes,
            visibleEdges: visibleEdges,
            turnZeroTokenBudget: snapshot.systemPromptIndexTokens,
            totalTokenBudget: snapshot.totalMarkdownTokens,
            untrackedFileCount: untrackedCount,
            totalIssueCount: totalIssueCount,
            shouldFadeLabelsByDefault: projectedNodes.count > Tokens.autoFadeLabelNodeThreshold
        )
    }

    // MARK: - Внутренние хелперы проекции

    private static func matchesSearch(node: ContextGraphNodeDescriptor, query: String) -> Bool {
        if node.title.lowercased().contains(query) {
            return true
        }
        if node.id.lowercased().contains(query) {
            return true
        }
        if node.fileStem.lowercased().contains(query) {
            return true
        }
        if node.summaryText.lowercased().contains(query) {
            return true
        }
        return node.tags.contains { $0.lowercased().contains(query) }
    }

    private static func buildVisibleEdges(
        from nodes: [ContextGraphNodeDescriptor],
        visibleIDSet: Set<String>,
        liveActivity: ContextGraphLiveActivityState
    ) -> [ContextGraphProjectedEdge] {
        var edges: [ContextGraphProjectedEdge] = []
        var seenIDs: Set<String> = []
        for node in nodes {
            for relation in node.relations {
                guard let targetID = relation.resolvedNodeID,
                      visibleIDSet.contains(targetID) else {
                    continue
                }
                let edgeID = "\(node.id)->\(targetID):\(relation.kind.rawValue)"
                guard seenIDs.insert(edgeID).inserted else { continue }
                let key = ContextGraphLiveActivityState.edgeKey(from: node.id, to: targetID)
                let reverseKey = ContextGraphLiveActivityState.edgeKey(from: targetID, to: node.id)
                let isPulsing = liveActivity.activeEdgeKeys.contains(key)
                    || liveActivity.activeEdgeKeys.contains(reverseKey)
                edges.append(
                    ContextGraphProjectedEdge(
                        id: edgeID,
                        sourceID: node.id,
                        targetID: targetID,
                        kind: relation.kind,
                        isTierA: relation.kind.isTierASpanningTree,
                        isBroken: relation.isBroken,
                        isPulsing: isPulsing
                    )
                )
            }
        }
        return edges
    }

    private static func computeNeighborhoodIDs(
        in snapshot: ContextGraphSnapshot,
        centerNodeID: String,
        hops: Int
    ) -> Set<String> {
        guard snapshot.nodesByID[centerNodeID] != nil else { return [] }
        var adjacency: [String: Set<String>] = [:]
        for node in snapshot.orderedNodes {
            for relation in node.relations {
                guard let targetID = relation.resolvedNodeID,
                      snapshot.nodesByID[targetID] != nil else {
                    continue
                }
                adjacency[node.id, default: []].insert(targetID)
                adjacency[targetID, default: []].insert(node.id)
            }
        }

        var visited: Set<String> = [centerNodeID]
        var frontier: Set<String> = [centerNodeID]
        for _ in 0 ..< hops {
            var nextFrontier: Set<String> = []
            for current in frontier {
                for neighbor in adjacency[current, default: []] where !visited.contains(neighbor) {
                    visited.insert(neighbor)
                    nextFrontier.insert(neighbor)
                }
            }
            frontier = nextFrontier
            if frontier.isEmpty {
                break
            }
        }
        return visited
    }

    private static func resolveScopedNodeIDs(
        snapshot: ContextGraphSnapshot,
        actorTag: AgentActorTag?,
        subagentContexts: [AgentActorTag: SubagentWorkingContextSnapshot],
        roleSpecsByTag: [AgentActorTag: SystemHarnessAgentRoleSpec]
    ) -> Set<String>? {
        guard let actorTag else { return nil }
        var scoped: Set<String> = []
        let roleSpec = roleSpecsByTag[actorTag]

        switch actorTag {
        case .mainAgent:
            let maxDepth = roleSpec?.maxContextGraphDepth ?? ContextGraphTokens.maxTurnZeroTreeDepth
            for node in snapshot.orderedNodes
                where node.treeDepth <= maxDepth && node.kind.isTurnZeroIndexEligible {
                scoped.insert(node.id)
            }
        case .subAgent:
            if let workingContext = subagentContexts[actorTag] {
                scoped.formUnion(workingContext.recommendedNodeIDs)
                scoped.formUnion(workingContext.queriedNodeIDs)
            }
            if let roleSpec, roleSpec.includesContextGraphIndex {
                for node in snapshot.orderedNodes
                    where node.treeDepth <= roleSpec.maxContextGraphDepth && node.kind.isTurnZeroIndexEligible {
                    scoped.insert(node.id)
                }
            }
        }
        return scoped
    }

    private static func normalizedRadius(
        for node: ContextGraphNodeDescriptor,
        lens: ContextGraphLensMode,
        degree: Int,
        maxDegree: Int,
        maxTokens: Int,
        heatLevel: Double,
        isPulsing: Bool,
        hasUntracked: Bool
    ) -> Double {
        switch lens {
        case .architecture:
            let base = node.kind == .index ? Tokens.architectureIndexBaseWeight : Tokens.architectureMinWeight
            let degreeRatio = Double(degree) / Double(maxDegree)
            return min(
                1.0,
                max(base, Tokens.architectureMinWeight + Tokens.architectureDegreeWeightScale * degreeRatio)
            )
        case .tokens:
            let tokenRatio = Double(node.markdownTokens) / Double(maxTokens)
            return min(1.0, max(Tokens.tokensMinWeight, tokenRatio))
        case .healthAndLive:
            if isPulsing {
                return 1.0
            }
            switch node.worstValidationStatus {
            case .error: return max(Tokens.brokenIssueWeight, heatLevel)
            case .warning: return max(Tokens.warningIssueWeight, heatLevel)
            case .none:
                if hasUntracked {
                    return max(Tokens.warningIssueWeight, heatLevel)
                }
                return max(Tokens.healthyWeight, heatLevel)
            }
        }
    }
}
