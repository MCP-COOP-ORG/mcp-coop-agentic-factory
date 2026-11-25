// ABOUTME: PresentationState/Projections/ContextGraphProjectionEngine.swift
// ROLE: Чистый детерминированный движок проекции ContextGraphSnapshot в сцену Mission Map.
// BOUNDARIES: Запрещены зависимости от SwiftUI, AppKit, PresentationState и дискового ввода-вывода.
// CONTEXT: Вычисляет видимые узлы, рёбра, веса 3 линз, Local Focus и скоуп субагентов.

package import Domain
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

    private struct RadiusMetrics {
        let degree: Int
        let maxDegree: Int
        let maxTokens: Int
        let heatLevel: Double
        let isPulsing: Bool
        let hasUntracked: Bool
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

        let filteredNodes = filterNodes(in: snapshot, filter: filter, localFocus: localFocus)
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

        let projectedNodes = buildProjectedNodes(
            NodeProjectionContext(
                filteredNodes: filteredNodes,
                snapshot: snapshot,
                lens: lens,
                filter: filter,
                degreeByID: degreeByID,
                liveActivity: liveActivity,
                subagentContexts: subagentContexts,
                roleSpecsByTag: roleSpecsByTag
            )
        )

        let totalIssueCount = snapshot.orderedNodes.reduce(0) { $0 + $1.validationIssues.count }
        return ContextGraphProjectedScene(
            visibleNodes: projectedNodes,
            visibleEdges: visibleEdges,
            turnZeroTokenBudget: snapshot.systemPromptIndexTokens,
            totalTokenBudget: snapshot.totalMarkdownTokens,
            untrackedFileCount: snapshot.untrackedSwiftRelativePaths.count,
            totalIssueCount: totalIssueCount,
            shouldFadeLabelsByDefault: projectedNodes.count > Tokens.autoFadeLabelNodeThreshold
        )
    }

    private struct NodeProjectionContext {
        let filteredNodes: [ContextGraphNodeDescriptor]
        let snapshot: ContextGraphSnapshot
        let lens: ContextGraphLensMode
        let filter: ContextGraphFilterCriteria
        let degreeByID: [String: Int]
        let liveActivity: ContextGraphLiveActivityState
        let subagentContexts: [AgentActorTag: SubagentWorkingContextSnapshot]
        let roleSpecsByTag: [AgentActorTag: SystemHarnessAgentRoleSpec]
    }

    private static func buildProjectedNodes(_ context: NodeProjectionContext) -> [ContextGraphProjectedNode] {
        let maxDegree = max(1, context.degreeByID.values.max() ?? 1)
        let maxTokens = max(1, context.filteredNodes.map(\.markdownTokens).max() ?? 1)
        let maxHits = max(
            Tokens.heatSaturationHits,
            Double(context.liveActivity.visitedNodeHitCounts.values.max() ?? 0)
        )
        let scopedIDs = resolveScopedNodeIDs(
            snapshot: context.snapshot,
            actorTag: context.filter.scopedActorTag,
            subagentContexts: context.subagentContexts,
            roleSpecsByTag: context.roleSpecsByTag
        )
        let untrackedCount = context.snapshot.untrackedSwiftRelativePaths.count

        return context.filteredNodes.map { node in
            let degree = context.degreeByID[node.id, default: 0]
            let hits = context.liveActivity.visitedNodeHitCounts[node.id, default: 0]
            let heatLevel = min(1.0, Double(hits) / maxHits)
            let isPulsing = context.liveActivity.activeNodeIDs.contains(node.id)
            let hasUntracked = node.kind == .index && untrackedCount > 0
            let isTurnZero = node.treeDepth <= ContextGraphTokens.maxTurnZeroTreeDepth
                && node.kind.isTurnZeroIndexEligible
            let isInScope = scopedIDs?.contains(node.id) ?? true
            let metrics = RadiusMetrics(
                degree: degree,
                maxDegree: maxDegree,
                maxTokens: maxTokens,
                heatLevel: heatLevel,
                isPulsing: isPulsing,
                hasUntracked: hasUntracked
            )
            let radius = normalizedRadius(for: node, lens: context.lens, metrics: metrics)

            return ContextGraphProjectedNode(
                node: node,
                degree: degree,
                normalizedRadius: radius,
                isTurnZeroIncluded: isTurnZero,
                isInActorScope: isInScope,
                isDimmed: scopedIDs != nil && !isInScope,
                heatLevel: heatLevel,
                isPulsing: isPulsing,
                lastAccessedBy: context.liveActivity.lastAccessedByActor[node.id],
                hasUntrackedWarning: hasUntracked
            )
        }
    }

    private static func filterNodes(
        in snapshot: ContextGraphSnapshot,
        filter: ContextGraphFilterCriteria,
        localFocus: ContextGraphLocalFocus?
    ) -> [ContextGraphNodeDescriptor] {
        let neighborhoodIDs = localFocus.map {
            computeNeighborhoodIDs(in: snapshot, centerNodeID: $0.centerNodeID, hops: $0.hops)
        }
        let normalizedQuery = filter.searchQuery
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()

        return snapshot.orderedNodes.filter { node in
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
        metrics: RadiusMetrics
    ) -> Double {
        switch lens {
        case .architecture:
            let base = node.kind == .index ? Tokens.architectureIndexBaseWeight : Tokens.architectureMinWeight
            let degreeRatio = Double(metrics.degree) / Double(metrics.maxDegree)
            return min(
                1.0,
                max(base, Tokens.architectureMinWeight + Tokens.architectureDegreeWeightScale * degreeRatio)
            )
        case .tokens:
            let tokenRatio = Double(node.markdownTokens) / Double(metrics.maxTokens)
            return min(1.0, max(Tokens.tokensMinWeight, tokenRatio))
        case .healthAndLive:
            if metrics.isPulsing {
                return 1.0
            }
            switch node.worstValidationStatus {
            case .error: return max(Tokens.brokenIssueWeight, metrics.heatLevel)
            case .warning: return max(Tokens.warningIssueWeight, metrics.heatLevel)
            case .none:
                if metrics.hasUntracked {
                    return max(Tokens.warningIssueWeight, metrics.heatLevel)
                }
                return max(Tokens.healthyWeight, metrics.heatLevel)
            }
        }
    }
}
