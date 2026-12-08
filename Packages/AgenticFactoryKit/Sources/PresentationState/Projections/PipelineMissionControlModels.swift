// ABOUTME: PresentationState/Projections/PipelineMissionControlModels.swift
// ROLE: Чистые доменные модели и алгоритмы раскладки сетки субагентов, живой активности и резолюции слотов Pipeline.
// BOUNDARIES: Запрещены зависимости от SwiftUI, EngineRuntime, PresentationState и дискового ввода-вывода.
// CONTEXT: Формирует детерминированную основу карты-пульта Pipeline для отображения оркестратора, сетки субагентов и когнитивных модулей.

package import Domain
package import Foundation

// MARK: - Категории харнесса и живая активность пульта

/// Категории сводных чипов харнесса на карточке главного оркестратора `[MA]`.
package enum PipelineHarnessActivityCategory: String, CaseIterable, Identifiable, Sendable, Equatable, Hashable {
    case skills
    case rules
    case hooks
    case mcp

    package var id: String {
        rawValue
    }
}

/// Лёгкое эфемерное состояние живой активности пульта Pipeline в реальном времени.
package struct PipelineLiveActivityState: Sendable, Equatable, Hashable {
    package static let idle = PipelineLiveActivityState()

    package var isMainAgentWorking: Bool
    package var activeCognitiveModules: Set<AgentModelModuleKind>
    package var activeModuleByActor: [AgentActorTag: AgentModelModuleKind]
    package var activeHarnessCategories: Set<PipelineHarnessActivityCategory>
    package var activeStepTitle: String?

    package init(
        isMainAgentWorking: Bool = false,
        activeCognitiveModules: Set<AgentModelModuleKind> = [],
        activeModuleByActor: [AgentActorTag: AgentModelModuleKind] = [:],
        activeHarnessCategories: Set<PipelineHarnessActivityCategory> = [],
        activeStepTitle: String? = nil
    ) {
        self.isMainAgentWorking = isMainAgentWorking
        self.activeModuleByActor = activeModuleByActor
        self.activeCognitiveModules = activeModuleByActor.isEmpty
            ? activeCognitiveModules
            : Set(activeModuleByActor.values)
        self.activeHarnessCategories = activeHarnessCategories
        self.activeStepTitle = activeStepTitle
    }

    /// Фиксирует текущий активный когнитивный модуль для конкретного агента, снимая его предыдущий слот.
    package mutating func setActiveModule(_ module: AgentModelModuleKind, for actor: AgentActorTag) {
        activeModuleByActor[actor] = module
        activeCognitiveModules = Set(activeModuleByActor.values)
    }

    /// Снимает активный когнитивный модуль указанного агента после завершения или остановки его шага.
    package mutating func clearActiveModule(for actor: AgentActorTag) {
        activeModuleByActor.removeValue(forKey: actor)
        activeCognitiveModules = Set(activeModuleByActor.values)
    }
}

// MARK: - Проекция резолюции когнитивного слота

/// Семантический тип деградации конвейера при пустой цепочке моделей слота (`Models (0)`).
package enum PipelineSlotDegradationKind: String, Sendable, Equatable, Hashable {
    case decisionSkipped
    case executionHandledByThinking
    case thinkingDisconnected
}

/// Чистая проекция разрешённого состояния когнитивного модуля `[THK]`, `[DEC]` или `[EXC]`.
package struct PipelineSlotResolutionSummary: Sendable, Equatable, Hashable {
    package let slot: AgentModelModuleKind
    package let resolvedModelIDs: [UUID]
    package let isSessionOverride: Bool
    package let showsDefaultFallbackBadge: Bool
    package let degradationHint: PipelineSlotDegradationKind?

    package init(
        slot: AgentModelModuleKind,
        resolvedModelIDs: [UUID],
        isSessionOverride: Bool,
        showsDefaultFallbackBadge: Bool,
        degradationHint: PipelineSlotDegradationKind?
    ) {
        self.slot = slot
        self.resolvedModelIDs = resolvedModelIDs
        self.isSessionOverride = isSessionOverride
        self.showsDefaultFallbackBadge = showsDefaultFallbackBadge
        self.degradationHint = degradationHint
    }

    package func hash(into hasher: inout Hasher) {
        hasher.combine(slot)
        hasher.combine(resolvedModelIDs)
        hasher.combine(isSessionOverride)
        hasher.combine(showsDefaultFallbackBadge)
        hasher.combine(degradationHint)
    }

    /// Детерминированно вычисляет состояние слота с учётом изоляции `[DEC]` и режима инженерии.
    package static func resolve(
        slot: AgentModelModuleKind,
        configuredChain: [UUID]?,
        catalog: LLMModelCatalogConfiguration,
        engineeringMode: AgentEngineeringMode,
        isSessionOverride: Bool
    ) -> PipelineSlotResolutionSummary {
        let registeredIDs = Set(catalog.models.map(\.id))
        let resolvedIDs: [UUID]
        if let configuredChain {
            var seen: Set<UUID> = []
            resolvedIDs = configuredChain.filter { registeredIDs.contains($0) && seen.insert($0).inserted }
        } else {
            resolvedIDs = catalog.defaultAutomaticModelIDs(for: slot)
        }

        let showsDefaultFallback: Bool = if slot == .decision || catalog.hasProfileModels(for: slot) {
            false
        } else if let defaultID = catalog.defaultModel?.id {
            resolvedIDs.contains(defaultID)
        } else {
            false
        }

        let degradationHint: PipelineSlotDegradationKind? = if resolvedIDs.isEmpty {
            switch slot {
            case .thinking:
                .thinkingDisconnected
            case .decision:
                engineeringMode == .graph ? .decisionSkipped : nil
            case .execution:
                .executionHandledByThinking
            }
        } else {
            nil
        }

        return PipelineSlotResolutionSummary(
            slot: slot,
            resolvedModelIDs: resolvedIDs,
            isSessionOverride: isSessionOverride,
            showsDefaultFallbackBadge: showsDefaultFallback,
            degradationHint: degradationHint
        )
    }
}

// MARK: - Движок раскладки и Pin / Drag & Drop сетки субагентов

/// Детерминированный алгоритм упорядочивания сетки субагентов с инвариантом `Pinned` → `Unpinned`.
package struct PipelineSubagentGridOrderEngine: Sendable {
    package init() {}

    /// Строит упорядоченный список тегов субагентов: `Pinned` → `Unpinned` → новые роли в конце `Unpinned`.
    package static func orderedTags(
        catalogTags: [AgentActorTag],
        snapshot: SessionTileListSnapshot?
    ) -> [AgentActorTag] {
        let subagentTags = deduplicatedSubagents(from: catalogTags)
        guard let snapshot else {
            return subagentTags
        }

        let tagByCode = Dictionary(uniqueKeysWithValues: subagentTags.map { ($0.code, $0) })
        var seenCodes: Set<String> = []
        var orderedKnown: [AgentActorTag] = []
        for code in snapshot.orderedTileIDs {
            if let tag = tagByCode[code], seenCodes.insert(code).inserted {
                orderedKnown.append(tag)
            }
        }

        let newTags = subagentTags.filter { !seenCodes.contains($0.code) }
        let combined = orderedKnown + newTags
        let pinnedSet = Set(snapshot.pinnedTileIDs)

        let pinned = combined.filter { pinnedSet.contains($0.code) }
        let unpinned = combined.filter { !pinnedSet.contains($0.code) }
        return pinned + unpinned
    }

    /// Переключает закрепление (`Pin`) субагента с сохранением порядка внутри обеих групп.
    package static func togglePin(
        _ tag: AgentActorTag,
        in snapshot: SessionTileListSnapshot?,
        catalogTags: [AgentActorTag]
    ) -> SessionTileListSnapshot {
        let ordered = orderedTags(catalogTags: catalogTags, snapshot: snapshot)
        var pinnedSet = Set(snapshot?.pinnedTileIDs ?? [])

        guard !tag.isDefaultRoot, ordered.contains(tag) else {
            return normalizedSnapshot(ordered: ordered, pinnedSet: pinnedSet, selectedTileID: snapshot?.selectedTileID)
        }

        if pinnedSet.contains(tag.code) {
            pinnedSet.remove(tag.code)
        } else {
            pinnedSet.insert(tag.code)
        }

        return normalizedSnapshot(ordered: ordered, pinnedSet: pinnedSet, selectedTileID: snapshot?.selectedTileID)
    }

    /// Перемещает субагент `source` перед `target` строго внутри одной группы (`Pinned` или `Unpinned`).
    package static func reorder(
        source: AgentActorTag,
        before target: AgentActorTag,
        in snapshot: SessionTileListSnapshot?,
        catalogTags: [AgentActorTag]
    ) -> SessionTileListSnapshot {
        let ordered = orderedTags(catalogTags: catalogTags, snapshot: snapshot)
        let pinnedSet = Set(snapshot?.pinnedTileIDs ?? [])

        guard source != target,
              !source.isDefaultRoot,
              !target.isDefaultRoot,
              ordered.contains(source),
              ordered.contains(target),
              pinnedSet.contains(source.code) == pinnedSet.contains(target.code) else {
            return normalizedSnapshot(ordered: ordered, pinnedSet: pinnedSet, selectedTileID: snapshot?.selectedTileID)
        }

        var pinned = ordered.filter { pinnedSet.contains($0.code) }
        var unpinned = ordered.filter { !pinnedSet.contains($0.code) }

        if pinnedSet.contains(source.code) {
            moveElement(source, before: target, in: &pinned)
        } else {
            moveElement(source, before: target, in: &unpinned)
        }

        let updatedOrder = pinned + unpinned
        return SessionTileListSnapshot(
            orderedTileIDs: updatedOrder.map(\.code),
            pinnedTileIDs: pinned.map(\.code),
            selectedTileID: snapshot?.selectedTileID
        )
    }

    private static func deduplicatedSubagents(from tags: [AgentActorTag]) -> [AgentActorTag] {
        var seen: Set<String> = []
        return tags.filter { !$0.isDefaultRoot && seen.insert($0.code).inserted }
    }

    private static func normalizedSnapshot(
        ordered: [AgentActorTag],
        pinnedSet: Set<String>,
        selectedTileID: String?
    ) -> SessionTileListSnapshot {
        let pinned = ordered.filter { pinnedSet.contains($0.code) }
        let unpinned = ordered.filter { !pinnedSet.contains($0.code) }
        return SessionTileListSnapshot(
            orderedTileIDs: (pinned + unpinned).map(\.code),
            pinnedTileIDs: pinned.map(\.code),
            selectedTileID: selectedTileID
        )
    }

    private static func moveElement(
        _ source: AgentActorTag,
        before target: AgentActorTag,
        in group: inout [AgentActorTag]
    ) {
        guard let sourceIndex = group.firstIndex(of: source) else {
            return
        }
        group.remove(at: sourceIndex)
        guard let targetIndex = group.firstIndex(of: target) else {
            group.append(source)
            return
        }
        group.insert(source, at: targetIndex)
    }
}
