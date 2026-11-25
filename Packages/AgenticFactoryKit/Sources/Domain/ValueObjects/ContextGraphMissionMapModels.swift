// ABOUTME: Domain/ValueObjects/ContextGraphMissionMapModels.swift
// ROLE: Чистые доменные модели и детерминированный движок проекции карты контекста (линзы, фильтры, Local Focus, скоуп субагентов, живой радар).
// BOUNDARIES: Запрещены зависимости от SwiftUI, AppKit, PresentationState и дискового ввода-вывода.
// CONTEXT: Обеспечивает всю математику и проекции Context Graph Mission Map поверх ContextGraphSnapshot.

package import Foundation

// MARK: - Линзы информативности

/// Режим визуальной линзы карты контекста.
package enum ContextGraphLensMode: String, CaseIterable, Identifiable, Sendable, Equatable, Hashable {
    case architecture
    case tokens
    case healthAndLive

    package var id: String {
        rawValue
    }
}

// MARK: - Критерии фильтрации и локального фокуса

/// Критерии фильтрации узлов и скоупа агентов на карте контекста.
package struct ContextGraphFilterCriteria: Sendable, Equatable, Hashable {
    package static let defaultMaxTreeDepth = 1
    package static let `default` = ContextGraphFilterCriteria()

    package var searchQuery: String
    package var includedKinds: Set<ContextEntityKind>
    package var onlyWithIssues: Bool
    package var maxTreeDepth: Int?
    package var scopedActorTag: AgentActorTag?

    package init(
        searchQuery: String = "",
        includedKinds: Set<ContextEntityKind> = Set(ContextEntityKind.allCases),
        onlyWithIssues: Bool = false,
        maxTreeDepth: Int? = defaultMaxTreeDepth,
        scopedActorTag: AgentActorTag? = nil
    ) {
        self.searchQuery = searchQuery
        self.includedKinds = includedKinds
        self.onlyWithIssues = onlyWithIssues
        self.maxTreeDepth = maxTreeDepth.map { max(0, $0) }
        self.scopedActorTag = scopedActorTag
    }

    /// Показывает, активен ли хотя бы один фильтр, настраиваемый внутри поповера (поиск, типы сущностей, скоуп актора).
    package var hasPopoverFiltersActive: Bool {
        !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || includedKinds != Set(ContextEntityKind.allCases)
            || scopedActorTag != nil
    }

    /// Показывает, активен ли хотя бы один фильтр относительно состояния по умолчанию.
    package var isActive: Bool {
        hasPopoverFiltersActive
            || onlyWithIssues
            || maxTreeDepth != Self.defaultMaxTreeDepth
    }
}

/// Локальный фокус графа вокруг выбранного узла на `1–2` хопа.
package struct ContextGraphLocalFocus: Sendable, Equatable, Hashable {
    package let centerNodeID: String
    package let hops: Int

    package init(centerNodeID: String, hops: Int = ContextGraphTokens.defaultQueryDepth) {
        self.centerNodeID = centerNodeID
        self.hops = min(
            ContextGraphTokens.maxQueryDepth,
            max(ContextGraphTokens.minQueryDepth, hops)
        )
    }
}

// MARK: - Живой радар активности агента

/// Эфемерный сигнал живого вызова `query_context` для пульсации радара без записи в JSONL.
package struct ContextGraphQueryPulseEvent: Sendable, Equatable {
    package let sessionID: UUID
    package let actorTag: AgentActorTag
    package let nodeID: String

    package init(sessionID: UUID, actorTag: AgentActorTag, nodeID: String) {
        self.sessionID = sessionID
        self.actorTag = actorTag
        self.nodeID = nodeID
    }
}

/// Эфемерное in-memory состояние живых обращений агентов к графу (`query_context`).
package struct ContextGraphLiveActivityState: Sendable, Equatable, Hashable {
    package static let idle = ContextGraphLiveActivityState()

    package var activeNodeIDs: Set<String>
    package var activeEdgeKeys: Set<String>
    package var visitedNodeHitCounts: [String: Int]
    package var lastAccessedByActor: [String: AgentActorTag]

    package init(
        activeNodeIDs: Set<String> = [],
        activeEdgeKeys: Set<String> = [],
        visitedNodeHitCounts: [String: Int] = [:],
        lastAccessedByActor: [String: AgentActorTag] = [:]
    ) {
        self.activeNodeIDs = activeNodeIDs
        self.activeEdgeKeys = activeEdgeKeys
        self.visitedNodeHitCounts = visitedNodeHitCounts
        self.lastAccessedByActor = lastAccessedByActor
    }

    /// Формирует канонический ключ активного ребра для сопоставления с проекцией.
    package static func edgeKey(from sourceID: String, to targetID: String) -> String {
        "\(sourceID)->\(targetID)"
    }

    /// Регистрирует обращение агента к узлу, активируя импульс и увеличивая тепловой след.
    package mutating func recordAccess(
        nodeID: String,
        actorTag: AgentActorTag,
        fromSourceNodeID: String? = nil
    ) {
        activeNodeIDs.insert(nodeID)
        visitedNodeHitCounts[nodeID, default: 0] += 1
        lastAccessedByActor[nodeID] = actorTag
        if let fromSourceNodeID, fromSourceNodeID != nodeID {
            activeEdgeKeys.insert(Self.edgeKey(from: fromSourceNodeID, to: nodeID))
        }
    }

    /// Снимает активную пульсацию с узла и связанных с ним активных рёбер, сохраняя тепловой след.
    package mutating func clearActivePulse(nodeID: String) {
        activeNodeIDs.remove(nodeID)
        let suffix = "->\(nodeID)"
        activeEdgeKeys = activeEdgeKeys.filter { !$0.hasSuffix(suffix) }
    }
}

// MARK: - Проекция сцены графа

/// Спроецированный узел карты контекста с визуальными весами для активной линзы.
package struct ContextGraphProjectedNode: Sendable, Equatable, Identifiable {
    package let node: ContextGraphNodeDescriptor
    package let degree: Int
    package let normalizedRadius: Double
    package let isTurnZeroIncluded: Bool
    package let isInActorScope: Bool
    package let isDimmed: Bool
    package let heatLevel: Double
    package let isPulsing: Bool
    package let lastAccessedBy: AgentActorTag?
    package let hasUntrackedWarning: Bool

    package var id: String {
        node.id
    }

    package init(
        node: ContextGraphNodeDescriptor,
        degree: Int,
        normalizedRadius: Double,
        isTurnZeroIncluded: Bool,
        isInActorScope: Bool,
        isDimmed: Bool,
        heatLevel: Double,
        isPulsing: Bool,
        lastAccessedBy: AgentActorTag?,
        hasUntrackedWarning: Bool
    ) {
        self.node = node
        self.degree = max(0, degree)
        self.normalizedRadius = min(1.0, max(0.0, normalizedRadius))
        self.isTurnZeroIncluded = isTurnZeroIncluded
        self.isInActorScope = isInActorScope
        self.isDimmed = isDimmed
        self.heatLevel = min(1.0, max(0.0, heatLevel))
        self.isPulsing = isPulsing
        self.lastAccessedBy = lastAccessedBy
        self.hasUntrackedWarning = hasUntrackedWarning
    }
}

/// Спроецированное направленное ребро между двумя видимыми узлами.
package struct ContextGraphProjectedEdge: Sendable, Equatable, Identifiable {
    package let id: String
    package let sourceID: String
    package let targetID: String
    package let kind: ContextRelationKind
    package let isTierA: Bool
    package let isBroken: Bool
    package let isPulsing: Bool

    package init(
        id: String,
        sourceID: String,
        targetID: String,
        kind: ContextRelationKind,
        isTierA: Bool,
        isBroken: Bool,
        isPulsing: Bool
    ) {
        self.id = id
        self.sourceID = sourceID
        self.targetID = targetID
        self.kind = kind
        self.isTierA = isTierA
        self.isBroken = isBroken
        self.isPulsing = isPulsing
    }
}

/// Полная детерминированная проекция сцены графа контекста.
package struct ContextGraphProjectedScene: Sendable, Equatable {
    package static let empty = ContextGraphProjectedScene(
        visibleNodes: [],
        visibleEdges: [],
        turnZeroTokenBudget: 0,
        totalTokenBudget: 0,
        untrackedFileCount: 0,
        totalIssueCount: 0,
        hasCriticalErrors: false,
        shouldFadeLabelsByDefault: false
    )

    package let visibleNodes: [ContextGraphProjectedNode]
    package let visibleEdges: [ContextGraphProjectedEdge]
    package let turnZeroTokenBudget: Int
    package let totalTokenBudget: Int
    package let untrackedFileCount: Int
    package let totalIssueCount: Int
    package let hasCriticalErrors: Bool
    package let shouldFadeLabelsByDefault: Bool

    package init(
        visibleNodes: [ContextGraphProjectedNode],
        visibleEdges: [ContextGraphProjectedEdge],
        turnZeroTokenBudget: Int,
        totalTokenBudget: Int,
        untrackedFileCount: Int,
        totalIssueCount: Int,
        hasCriticalErrors: Bool = false,
        shouldFadeLabelsByDefault: Bool
    ) {
        self.visibleNodes = visibleNodes
        self.visibleEdges = visibleEdges
        self.turnZeroTokenBudget = max(0, turnZeroTokenBudget)
        self.totalTokenBudget = max(0, totalTokenBudget)
        self.untrackedFileCount = max(0, untrackedFileCount)
        self.totalIssueCount = max(0, totalIssueCount)
        self.hasCriticalErrors = hasCriticalErrors
        self.shouldFadeLabelsByDefault = shouldFadeLabelsByDefault
    }

    /// Мгновенно возвращает идентификаторы 1-го кольца соседей для указанного узла.
    package func highlightedNeighborIDs(for selectedNodeID: String) -> Set<String> {
        var neighbors: Set<String> = []
        for edge in visibleEdges {
            if edge.sourceID == selectedNodeID {
                neighbors.insert(edge.targetID)
            } else if edge.targetID == selectedNodeID {
                neighbors.insert(edge.sourceID)
            }
        }
        return neighbors
    }
}
