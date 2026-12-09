// ABOUTME: PresentationState/Projections/PipelineAgentTreeProjection.swift
// ROLE: Чистая Sendable/Equatable проекция рекурсивного дерева нанятых агентов и дочерних хэндоффов для пульта Pipeline.
// BOUNDARIES: Запрещены импорты SwiftUI, AppKit и Engine*; строит дерево строго из живых активных агентов без ролей-призраков.
// CONTEXT: Изолирует вычисление иерархии parent -> children и привязку чипов #H-N от @Observable сторов.

package import Domain

/// Узел рекурсивного дерева отчётности нанятых агентов сессии.
package struct PipelineAgentTreeNode: Identifiable, Sendable, Equatable {
    package let descriptor: AgentInstanceDescriptor
    package let children: [PipelineAgentTreeNode]
    package let inboundHandoffs: [HandoffChipProjection]
    package let outboundHandoffs: [HandoffChipProjection]

    package var id: AgentInstanceID {
        descriptor.id
    }

    package init(
        descriptor: AgentInstanceDescriptor,
        children: [PipelineAgentTreeNode] = [],
        inboundHandoffs: [HandoffChipProjection] = [],
        outboundHandoffs: [HandoffChipProjection] = []
    ) {
        self.descriptor = descriptor
        self.children = children
        self.inboundHandoffs = inboundHandoffs
        self.outboundHandoffs = outboundHandoffs
    }
}

/// Проекция живого отряда нанятых агентов пульта Pipeline.
package struct PipelineAgentTreeProjection: Sendable, Equatable {
    package let roots: [PipelineAgentTreeNode]
    package let hasNonRootHiredAgents: Bool

    package static let empty = Self(roots: [], hasNonRootHiredAgents: false)

    package init(
        roots: [PipelineAgentTreeNode],
        hasNonRootHiredAgents: Bool
    ) {
        self.roots = roots
        self.hasNonRootHiredAgents = hasNonRootHiredAgents
    }

    /// Строит рекурсивное дерево строго из активных нанятых экземпляров (`lifecycleState.isActiveInSession`).
    package static func build(
        hiredAgents: [AgentInstanceDescriptor],
        handoffChips: [HandoffChipProjection] = []
    ) -> PipelineAgentTreeProjection {
        let activeByID = Dictionary(
            hiredAgents
                .filter(\.lifecycleState.isActiveInSession)
                .map { ($0.id, $0) },
            uniquingKeysWith: { _, latest in latest }
        )
        guard !activeByID.isEmpty else {
            return .empty
        }

        let sortedChips = handoffChips.sorted { $0.id.sequenceNumber < $1.id.sequenceNumber }
        let inboundByAgent = Dictionary(grouping: sortedChips.filter { $0.recipientAgentID != nil }) {
            $0.recipientAgentID ?? .defaultRoot
        }
        let outboundByAgent = Dictionary(grouping: sortedChips, by: \.authorAgentID)

        let childrenByParent = buildChildrenMap(from: activeByID)
        let rootDescriptors = activeByID.values
            .filter { descriptor in
                guard let parentID = descriptor.parentAgentID else { return true }
                return activeByID[parentID] == nil
            }
            .sorted(by: compareDescriptors)

        var visited: Set<AgentInstanceID> = []
        let roots = rootDescriptors.map { descriptor in
            buildNode(
                for: descriptor,
                childrenByParent: childrenByParent,
                inboundByAgent: inboundByAgent,
                outboundByAgent: outboundByAgent,
                visited: &visited
            )
        }
        let hasNonRoot = activeByID.values.contains { !$0.isRoot }
        return PipelineAgentTreeProjection(roots: roots, hasNonRootHiredAgents: hasNonRoot)
    }

    private static func buildChildrenMap(
        from activeByID: [AgentInstanceID: AgentInstanceDescriptor]
    ) -> [AgentInstanceID: [AgentInstanceDescriptor]] {
        var grouped: [AgentInstanceID: [AgentInstanceDescriptor]] = [:]
        for descriptor in activeByID.values {
            guard let parentID = descriptor.parentAgentID, activeByID[parentID] != nil else {
                continue
            }
            grouped[parentID, default: []].append(descriptor)
        }
        for (parentID, children) in grouped {
            grouped[parentID] = children.sorted(by: compareDescriptors)
        }
        return grouped
    }

    private static func buildNode(
        for descriptor: AgentInstanceDescriptor,
        childrenByParent: [AgentInstanceID: [AgentInstanceDescriptor]],
        inboundByAgent: [AgentInstanceID: [HandoffChipProjection]],
        outboundByAgent: [AgentInstanceID: [HandoffChipProjection]],
        visited: inout Set<AgentInstanceID>
    ) -> PipelineAgentTreeNode {
        guard visited.insert(descriptor.id).inserted else {
            return PipelineAgentTreeNode(descriptor: descriptor)
        }
        let childNodes = (childrenByParent[descriptor.id] ?? []).map { child in
            buildNode(
                for: child,
                childrenByParent: childrenByParent,
                inboundByAgent: inboundByAgent,
                outboundByAgent: outboundByAgent,
                visited: &visited
            )
        }
        return PipelineAgentTreeNode(
            descriptor: descriptor,
            children: childNodes,
            inboundHandoffs: inboundByAgent[descriptor.id] ?? [],
            outboundHandoffs: outboundByAgent[descriptor.id] ?? []
        )
    }

    private static func compareDescriptors(
        _ lhs: AgentInstanceDescriptor,
        _ rhs: AgentInstanceDescriptor
    ) -> Bool {
        if lhs.createdAt != rhs.createdAt {
            return lhs.createdAt < rhs.createdAt
        }
        if lhs.id.roleSlug != rhs.id.roleSlug {
            return lhs.id.roleSlug < rhs.id.roleSlug
        }
        return lhs.id.ordinal < rhs.id.ordinal
    }
}
