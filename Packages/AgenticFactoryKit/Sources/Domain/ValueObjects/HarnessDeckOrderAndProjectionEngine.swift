// ABOUTME: Domain/ValueObjects/HarnessDeckOrderAndProjectionEngine.swift
// ROLE: Чистые детерминированные движки наследования поагентного харнесса и 3-группового порядка лент (Rules/Skills/Hooks/MCP).
// BOUNDARIES: Pure Foundation без SwiftUI, состояния UI и дискового ввода-вывода.
// CONTEXT: Единый источник правды для Domain, EngineRuntime и PresentationState по фильтрации и сортировке харнесса.

import Foundation

/// Чистый резолвер эффективного состояния харнесса с приоритетом: Session Override → Role Default → Role Baseline.
package enum HarnessEffectiveStateResolver {
    /// Возвращает базовый (без сессионных правок) набор отключённых ID для агента.
    package static func baselineDisabledIDs(
        for actorTag: AgentActorTag,
        catalog: HarnessCatalogSnapshot?,
        roleDefaultDisabledByAgent: [AgentActorTag: Set<String>]
    ) -> Set<String> {
        if let roleDefault = roleDefaultDisabledByAgent[actorTag] {
            return roleDefault
        }
        if actorTag == .mainAgent {
            return []
        }
        return Set((catalog?.items ?? []).map(\.id))
    }

    /// Вычисляет эффективный набор отключённых сущностей харнесса для указанного агента.
    package static func effectiveDisabledIDs(
        for actorTag: AgentActorTag,
        catalog: HarnessCatalogSnapshot?,
        sessionDisabledByAgent: [AgentActorTag: Set<String>],
        roleDefaultDisabledByAgent: [AgentActorTag: Set<String>]
    ) -> Set<String> {
        if let sessionOverride = sessionDisabledByAgent[actorTag] {
            return sessionOverride
        }
        return baselineDisabledIDs(
            for: actorTag,
            catalog: catalog,
            roleDefaultDisabledByAgent: roleDefaultDisabledByAgent
        )
    }

    /// Проверяет, отличается ли сессионный профиль агента от его базового (`Role Default` / baseline).
    package static func hasSessionOverride(
        for actorTag: AgentActorTag,
        catalog: HarnessCatalogSnapshot?,
        sessionDisabledByAgent: [AgentActorTag: Set<String>],
        roleDefaultDisabledByAgent: [AgentActorTag: Set<String>]
    ) -> Bool {
        guard let sessionOverride = sessionDisabledByAgent[actorTag] else {
            return false
        }
        let baseline = baselineDisabledIDs(
            for: actorTag,
            catalog: catalog,
            roleDefaultDisabledByAgent: roleDefaultDisabledByAgent
        )
        return sessionOverride != baseline
    }

    /// Строит детерминированную сводку конфигурации харнесса и бюджета контекста для агента.
    package static func makeSummary(
        for actorTag: AgentActorTag,
        catalog: HarnessCatalogSnapshot?,
        mcpSnapshotsByServerID: [String: MCPServerSessionSnapshot],
        sessionDisabledByAgent: [AgentActorTag: Set<String>],
        roleDefaultDisabledByAgent: [AgentActorTag: Set<String>]
    ) -> HarnessAgentConfigurationSummary {
        let disabledIDs = effectiveDisabledIDs(
            for: actorTag,
            catalog: catalog,
            sessionDisabledByAgent: sessionDisabledByAgent,
            roleDefaultDisabledByAgent: roleDefaultDisabledByAgent
        )
        let overrideActive = hasSessionOverride(
            for: actorTag,
            catalog: catalog,
            sessionDisabledByAgent: sessionDisabledByAgent,
            roleDefaultDisabledByAgent: roleDefaultDisabledByAgent
        )

        let rules = catalog?.rules ?? []
        let skills = catalog?.skills ?? []
        let hooks = catalog?.hooks ?? []
        let catalogMCPs = catalog?.mcpServers ?? []

        let enabledRules = rules.filter { !disabledIDs.contains($0.id) }
        let enabledSkills = skills.filter { !disabledIDs.contains($0.id) }
        let enabledHooks = hooks.filter { !disabledIDs.contains($0.id) }

        let allMCPIDs = Set(catalogMCPs.map(\.id)).union(mcpSnapshotsByServerID.keys)
        let enabledMCPIDs = allMCPIDs.filter { !disabledIDs.contains($0) }

        let estimatedRuleTokens = enabledRules.reduce(0) { sum, entity in
            guard case let .rule(_, estimatedTokens, _) = entity.payload else { return sum }
            return sum + max(0, estimatedTokens)
        }

        let activeMCPToolsCount = enabledMCPIDs.reduce(0) { sum, serverID in
            sum + (mcpSnapshotsByServerID[serverID]?.discoveredTools.count ?? 0)
        }

        return HarnessAgentConfigurationSummary(
            actorTag: actorTag,
            enabledRulesCount: enabledRules.count,
            totalRulesCount: rules.count,
            enabledSkillsCount: enabledSkills.count,
            totalSkillsCount: skills.count,
            enabledHooksCount: enabledHooks.count,
            totalHooksCount: hooks.count,
            enabledMCPCount: enabledMCPIDs.count,
            totalMCPCount: allMCPIDs.count,
            estimatedRuleTokens: estimatedRuleTokens,
            activeMCPToolsCount: activeMCPToolsCount,
            isMCPLazyDisclosureActive: activeMCPToolsCount > HarnessControlDeckTokens.mcpEagerToolsLimit,
            hasSessionOverride: overrideActive
        )
    }
}

/// Единый параметризованный движок 3-группового порядка (`Pinned → Active → Inactive`) для лент харнесса и MCP.
package enum HarnessThreeGroupOrderEngine {
    package static func orderedItems<Item>(
        from items: [Item],
        ribbonSnapshot: SessionTileListSnapshot?,
        id: (Item) -> String,
        title: (Item) -> String,
        isActive: (Item) -> Bool
    ) -> [Item] {
        let pinnedIDs = Set(ribbonSnapshot?.pinnedTileIDs ?? [])
        let orderedIDs = ribbonSnapshot?.orderedTileIDs ?? []
        var orderIndexByID: [String: Int] = [:]
        for (index, itemID) in orderedIDs.enumerated() where orderIndexByID[itemID] == nil {
            orderIndexByID[itemID] = index
        }

        return items.sorted { lhs, rhs in
            let lhsGroup = orderingGroup(isPinned: pinnedIDs.contains(id(lhs)), isActive: isActive(lhs))
            let rhsGroup = orderingGroup(isPinned: pinnedIDs.contains(id(rhs)), isActive: isActive(rhs))
            if lhsGroup != rhsGroup {
                return lhsGroup < rhsGroup
            }
            let lhsOrder = orderIndexByID[id(lhs)]
            let rhsOrder = orderIndexByID[id(rhs)]
            switch (lhsOrder, rhsOrder) {
            case let (.some(leftIndex), .some(rightIndex)) where leftIndex != rightIndex:
                return leftIndex < rightIndex
            case (.some, .none):
                return true
            case (.none, .some):
                return false
            default:
                let titleCompare = title(lhs).localizedStandardCompare(title(rhs))
                if titleCompare != .orderedSame {
                    return titleCompare == .orderedAscending
                }
                return id(lhs) < id(rhs)
            }
        }
    }

    package static func togglePin<Item>(
        itemID: String,
        in ribbonSnapshot: SessionTileListSnapshot?,
        items: [Item],
        id: (Item) -> String,
        title: (Item) -> String,
        isActive: (Item) -> Bool
    ) -> SessionTileListSnapshot {
        var pinnedSet = Set(ribbonSnapshot?.pinnedTileIDs ?? [])
        let currentOrdered = orderedItems(
            from: items,
            ribbonSnapshot: ribbonSnapshot,
            id: id,
            title: title,
            isActive: isActive
        )
        guard currentOrdered.contains(where: { id($0) == itemID }) else {
            return normalizedSnapshot(
                orderedIDs: currentOrdered.map(id),
                pinnedSet: pinnedSet,
                selectedTileID: ribbonSnapshot?.selectedTileID
            )
        }
        if pinnedSet.contains(itemID) {
            pinnedSet.remove(itemID)
        } else {
            pinnedSet.insert(itemID)
        }
        let updatedOrder = SessionTileListSnapshot(
            orderedTileIDs: currentOrdered.map(id),
            pinnedTileIDs: Array(pinnedSet),
            selectedTileID: ribbonSnapshot?.selectedTileID
        )
        let reordered = orderedItems(
            from: items,
            ribbonSnapshot: updatedOrder,
            id: id,
            title: title,
            isActive: isActive
        )
        return normalizedSnapshot(
            orderedIDs: reordered.map(id),
            pinnedSet: pinnedSet,
            selectedTileID: ribbonSnapshot?.selectedTileID
        )
    }

    package static func reorder<Item>(
        sourceID: String,
        before targetID: String,
        in ribbonSnapshot: SessionTileListSnapshot?,
        items: [Item],
        id: (Item) -> String,
        title: (Item) -> String,
        isActive: (Item) -> Bool
    ) -> SessionTileListSnapshot {
        let pinnedSet = Set(ribbonSnapshot?.pinnedTileIDs ?? [])
        let currentOrdered = orderedItems(
            from: items,
            ribbonSnapshot: ribbonSnapshot,
            id: id,
            title: title,
            isActive: isActive
        )
        guard sourceID != targetID,
              let sourceItem = currentOrdered.first(where: { id($0) == sourceID }),
              let targetItem = currentOrdered.first(where: { id($0) == targetID }) else {
            return normalizedSnapshot(
                orderedIDs: currentOrdered.map(id),
                pinnedSet: pinnedSet,
                selectedTileID: ribbonSnapshot?.selectedTileID
            )
        }

        let sourceGroup = orderingGroup(isPinned: pinnedSet.contains(sourceID), isActive: isActive(sourceItem))
        let targetGroup = orderingGroup(isPinned: pinnedSet.contains(targetID), isActive: isActive(targetItem))
        guard sourceGroup == targetGroup else {
            return normalizedSnapshot(
                orderedIDs: currentOrdered.map(id),
                pinnedSet: pinnedSet,
                selectedTileID: ribbonSnapshot?.selectedTileID
            )
        }

        var orderedIDs = currentOrdered.map(id)
        if let sourceIndex = orderedIDs.firstIndex(of: sourceID) {
            let movedID = orderedIDs.remove(at: sourceIndex)
            if let targetIndex = orderedIDs.firstIndex(of: targetID) {
                orderedIDs.insert(movedID, at: targetIndex)
            } else {
                orderedIDs.append(movedID)
            }
        }

        let updatedOrder = SessionTileListSnapshot(
            orderedTileIDs: orderedIDs,
            pinnedTileIDs: orderedIDs.filter { pinnedSet.contains($0) },
            selectedTileID: ribbonSnapshot?.selectedTileID
        )
        let reordered = orderedItems(
            from: items,
            ribbonSnapshot: updatedOrder,
            id: id,
            title: title,
            isActive: isActive
        )
        return normalizedSnapshot(
            orderedIDs: reordered.map(id),
            pinnedSet: pinnedSet,
            selectedTileID: ribbonSnapshot?.selectedTileID
        )
    }

    private static func orderingGroup(isPinned: Bool, isActive: Bool) -> HarnessMCPOrderingGroup {
        if isPinned {
            return .pinned
        }
        return isActive ? .active : .inactive
    }

    private static func normalizedSnapshot(
        orderedIDs: [String],
        pinnedSet: Set<String>,
        selectedTileID: String?
    ) -> SessionTileListSnapshot {
        SessionTileListSnapshot(
            orderedTileIDs: orderedIDs,
            pinnedTileIDs: orderedIDs.filter { pinnedSet.contains($0) },
            selectedTileID: selectedTileID
        )
    }
}

/// Чистый движок 3-группового порядка MCP-серверов: `Pinned → Active → Inactive` с перестановкой строго внутри группы.
package enum HarnessMCPOrderEngine {
    package static func orderingGroup(
        for snapshot: MCPServerSessionSnapshot,
        pinnedIDs: Set<String>,
        enabledServerIDs: Set<String>
    ) -> HarnessMCPOrderingGroup {
        if pinnedIDs.contains(snapshot.serverID) {
            return .pinned
        }
        if enabledServerIDs.contains(snapshot.serverID) || snapshot.status.isConnected {
            return .active
        }
        return .inactive
    }

    package static func orderedSnapshots(
        from snapshots: [MCPServerSessionSnapshot],
        enabledServerIDs: Set<String>,
        ribbonSnapshot: SessionTileListSnapshot?
    ) -> [MCPServerSessionSnapshot] {
        HarnessThreeGroupOrderEngine.orderedItems(
            from: snapshots,
            ribbonSnapshot: ribbonSnapshot,
            id: \.serverID,
            title: \.serverTitle,
            isActive: { enabledServerIDs.contains($0.serverID) || $0.status.isConnected }
        )
    }

    package static func togglePin(
        serverID: String,
        in ribbonSnapshot: SessionTileListSnapshot?,
        snapshots: [MCPServerSessionSnapshot],
        enabledServerIDs: Set<String>
    ) -> SessionTileListSnapshot {
        HarnessThreeGroupOrderEngine.togglePin(
            itemID: serverID,
            in: ribbonSnapshot,
            items: snapshots,
            id: \.serverID,
            title: \.serverTitle,
            isActive: { enabledServerIDs.contains($0.serverID) || $0.status.isConnected }
        )
    }

    package static func reorder(
        sourceID: String,
        before targetID: String,
        in ribbonSnapshot: SessionTileListSnapshot?,
        snapshots: [MCPServerSessionSnapshot],
        enabledServerIDs: Set<String>
    ) -> SessionTileListSnapshot {
        HarnessThreeGroupOrderEngine.reorder(
            sourceID: sourceID,
            before: targetID,
            in: ribbonSnapshot,
            items: snapshots,
            id: \.serverID,
            title: \.serverTitle,
            isActive: { enabledServerIDs.contains($0.serverID) || $0.status.isConnected }
        )
    }
}

/// Чистый движок 3-группового порядка сущностей харнесса (`Rules`, `Skills`, `Hooks`): `Pinned → Active → Inactive`.
package enum HarnessEntityOrderEngine {
    package static func orderedEntities(
        from entities: [HarnessEntityDescriptor],
        enabledIDs: Set<String>,
        ribbonSnapshot: SessionTileListSnapshot?
    ) -> [HarnessEntityDescriptor] {
        if entities.allSatisfy({ $0.kind == .hookEvent }) {
            return entities.sorted { lhs, rhs in
                let lhsOrder = hookLifecycleOrder(for: lhs)
                let rhsOrder = hookLifecycleOrder(for: rhs)
                if lhsOrder != rhsOrder {
                    return lhsOrder < rhsOrder
                }
                let titleCompare = lhs.title.localizedStandardCompare(rhs.title)
                if titleCompare != .orderedSame {
                    return titleCompare == .orderedAscending
                }
                return lhs.id < rhs.id
            }
        }
        return HarnessThreeGroupOrderEngine.orderedItems(
            from: entities,
            ribbonSnapshot: ribbonSnapshot,
            id: \.id,
            title: \.title,
            isActive: { _ in false }
        )
    }

    private static func hookLifecycleOrder(for entity: HarnessEntityDescriptor) -> Int {
        guard case let .hookEvent(event, _, _, _, _) = entity.payload else {
            return Int.max
        }
        return event.lifecycleSortOrder
    }

    package static func togglePin(
        entityID: String,
        in ribbonSnapshot: SessionTileListSnapshot?,
        entities: [HarnessEntityDescriptor],
        enabledIDs: Set<String> = []
    ) -> SessionTileListSnapshot {
        HarnessThreeGroupOrderEngine.togglePin(
            itemID: entityID,
            in: ribbonSnapshot,
            items: entities,
            id: \.id,
            title: \.title,
            isActive: { _ in false }
        )
    }

    package static func reorder(
        sourceID: String,
        before targetID: String,
        in ribbonSnapshot: SessionTileListSnapshot?,
        entities: [HarnessEntityDescriptor],
        enabledIDs: Set<String> = []
    ) -> SessionTileListSnapshot {
        HarnessThreeGroupOrderEngine.reorder(
            sourceID: sourceID,
            before: targetID,
            in: ribbonSnapshot,
            items: entities,
            id: \.id,
            title: \.title,
            isActive: { _ in false }
        )
    }
}
