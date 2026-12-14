// ABOUTME: PresentationState/OrchestrationStore+Pipeline.swift
// ROLE: Проекции и мутации интерактивной карты-пульта Pipeline в расширении OrchestrationStore.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine* и прямое обращение к файловой системе.
// CONTEXT: Изолирует логику сетки субагентов, харнесса [MA], когнитивных слотов и живой активности от базового стора.

package import Domain
package import Foundation

private enum PipelineLiveActivityTokens {
    static let maxCachedSessions = 24
}

/// Элемент 3-колоночной сетки субагентов на пульте Pipeline.
package struct PipelineSubagentGridEntry: Identifiable, Sendable, Equatable {
    package let actorTag: AgentActorTag
    package let displayName: String
    package let isPinned: Bool
    package let lifecycleState: SubagentLifecycleState
    package let roleSpec: SystemHarnessAgentRoleSpec?
    package let workingContext: SubagentWorkingContextSnapshot

    package var id: String {
        actorTag.code
    }

    package init(
        actorTag: AgentActorTag,
        displayName: String,
        isPinned: Bool,
        lifecycleState: SubagentLifecycleState,
        roleSpec: SystemHarnessAgentRoleSpec?,
        workingContext: SubagentWorkingContextSnapshot
    ) {
        self.actorTag = actorTag
        self.displayName = displayName
        self.isPinned = isPinned
        self.lifecycleState = lifecycleState
        self.roleSpec = roleSpec
        self.workingContext = workingContext
    }
}

package extension OrchestrationStore {
    // MARK: - Проекции карты Pipeline

    /// Живые нанятые экземпляры агентов текущей сессии (без каталожных заглушек).
    var hiredAgentsByID: [AgentInstanceID: AgentInstanceDescriptor] {
        get { pipelineState.hiredAgentsByID }
        set { pipelineState.hiredAgentsByID = newValue }
    }

    /// Строит рекурсивное дерево живых нанятых агентов сессии и их хэндофф-связей.
    func pipelineAgentTree(handoffChips: [HandoffChipProjection] = []) -> PipelineAgentTreeProjection {
        PipelineAgentTreeProjection.build(
            hiredAgents: Array(pipelineState.hiredAgentsByID.values),
            handoffChips: handoffChips
        )
    }

    /// Доступные теги субагентов в каноническом порядке отряда.
    private var availableSubagentTags: [AgentActorTag] {
        var tags = Set(roleSpecsByTag.keys.filter { !$0.isDefaultRoot })
        tags.formUnion(agentCatalog.agents.map(\.actorTag).filter { !$0.isDefaultRoot })
        tags.formUnion(subagentLifecycleStates.keys.filter { !$0.isDefaultRoot })
        return tags.sorted { lhs, rhs in
            if lhs.roleSlug != rhs.roleSlug {
                return lhs.roleSlug < rhs.roleSlug
            }
            return lhs.ordinal < rhs.ordinal
        }
    }

    /// Упорядоченный список субагентов (`Pinned` → `Unpinned`) для сетки Pipeline.
    var orderedSubagentEntries: [PipelineSubagentGridEntry] {
        let ordered = PipelineSubagentGridOrderEngine.orderedTags(
            catalogTags: availableSubagentTags,
            snapshot: subagentGridSnapshot
        )
        let pinnedSet = Set(subagentGridSnapshot?.pinnedTileIDs ?? [])
        return ordered.map { tag in
            let roleSpec = roleSpecsByTag[tag]
            let displayName = roleSpec?.displayName
                ?? agentCatalog.manifest(for: tag)?.name
                ?? tag.defaultRoleTitle
            return PipelineSubagentGridEntry(
                actorTag: tag,
                displayName: displayName,
                isPinned: pinnedSet.contains(tag.code),
                lifecycleState: lifecycleState(for: tag),
                roleSpec: roleSpec,
                workingContext: subagentWorkingContexts[tag] ?? .empty
            )
        }
    }

    /// Число субагентов, находящихся в состоянии `.working`.
    var activeWorkingSubagentCount: Int {
        orderedSubagentEntries.filter { $0.lifecycleState == .working }.count
    }

    /// Показывает, активен ли оркестратор `[MA]` или хотя бы один субагент.
    var isPipelineActive: Bool {
        liveActivity.isMainAgentWorking || activeWorkingSubagentCount > 0
    }

    /// Возвращает включённые элементы харнесса указанной категории для поповеров карточки `[MA]`.
    func activeHarnessItems(for category: PipelineHarnessActivityCategory) -> [HarnessEntityDescriptor] {
        let targetKind: HarnessEntityKind = switch category {
        case .skills:
            .skill
        case .rules:
            .rule
        case .hooks:
            .hookEvent
        case .mcp:
            .mcpServer
        }
        return (harnessCatalog?.items ?? [])
            .filter { $0.kind == targetKind && isHarnessEntityEnabled($0.id) }
    }

    /// Вычисляет состояние резолюции когнитивного слота `[THK]`, `[DEC]` или `[EXC]`.
    func slotSummary(
        for slot: AgentModelModuleKind,
        models: [LLMModelDescriptor],
        engineeringMode: AgentEngineeringMode
    ) -> PipelineSlotResolutionSummary {
        let catalog = makeCatalogConfiguration(models: models)
        let configuredChain = modelChainsByAgent[.defaultRoot]?[slot]
        return PipelineSlotResolutionSummary.resolve(
            slot: slot,
            configuredChain: configuredChain,
            catalog: catalog,
            engineeringMode: engineeringMode,
            isSessionOverride: sessionOverriddenSlots.contains(slot)
        )
    }

    /// Возвращает предварительно сгруппированные и хронологически отсортированные шаги всех агентов по `modelKey`.
    func pipelineStepsByModelKey() -> [String: [AgentTelemetryStepRecord]] {
        PipelineModelQuickMetrics.stepsByModelKey(in: telemetryByAgent)
    }

    /// Возвращает быстрые числовые метрики и статус кулдауна/фолбэка модели для ряда Pipeline и поповера цепочки.
    func pipelineModelQuickMetrics(
        for model: LLMModelDescriptor,
        referenceDate: Date = Date()
    ) -> PipelineModelQuickMetrics {
        PipelineModelQuickMetrics.build(
            for: model,
            telemetryByAgent: telemetryByAgent,
            rateLimitsByModelKey: modelRateLimitsByKey,
            referenceDate: referenceDate
        )
    }

    /// Возвращает быстрые метрики модели по предварительно сгруппированным шагам `pregroupedSteps` за `O(1)`.
    func pipelineModelQuickMetrics(
        for model: LLMModelDescriptor,
        pregroupedSteps: [String: [AgentTelemetryStepRecord]],
        referenceDate: Date = Date()
    ) -> PipelineModelQuickMetrics {
        PipelineModelQuickMetrics.build(
            for: model,
            pregroupedSteps: pregroupedSteps,
            rateLimitsByModelKey: modelRateLimitsByKey,
            referenceDate: referenceDate
        )
    }

    /// Истина, если последний шаг оркестратора для указанного когнитивного слота выполнен через резервный фолбэк.
    func isSlotLatestStepFailover(for slot: AgentModelModuleKind) -> Bool {
        let steps = telemetryByAgent[.defaultRoot]?.turns.flatMap(\.steps) ?? []
        let latestForSlot = steps
            .filter { $0.moduleKind == slot }
            .max { lhs, rhs in
                if lhs.timestamp != rhs.timestamp {
                    return lhs.timestamp < rhs.timestamp
                }
                return lhs.stepIndex < rhs.stepIndex
            }
        return latestForSlot?.wasFailoverAttempt == true
    }

    /// Возвращает отсортированный список моделей для поповера слота с изоляцией `[DEC]`.
    func sortedPopoverModels(
        for slot: AgentModelModuleKind,
        models: [LLMModelDescriptor]
    ) -> [LLMModelDescriptor] {
        let catalog = makeCatalogConfiguration(models: models)
        let sorted = catalog.sortedModelsForModulePopover(for: .defaultRoot, module: slot)
        if slot == .decision {
            return sorted.filter { $0.recommendedTag == .decision }
        }
        return sorted
    }

    // MARK: - Мутации пульта Pipeline

    /// Переключает закрепление (`Pin`) субагента и сохраняет раскладку на сессию.
    func toggleSubagentPin(_ actorTag: AgentActorTag) async {
        let capturedSessionID = activeSessionID
        lastErrorMessage = nil
        let updated = PipelineSubagentGridOrderEngine.togglePin(
            actorTag,
            in: subagentGridSnapshot,
            catalogTags: availableSubagentTags
        )
        await performIfSessionActive(
            capturedSessionID,
            operation: { try await self.port.saveSubagentGridSnapshot(capturedSessionID, updated) },
            onSuccess: { _ in self.subagentGridSnapshot = updated },
            onError: { self.lastErrorMessage = self.formatError($0) }
        )
    }

    /// Перемещает субагент `source` перед `target` внутри его группы (`Pinned` / `Unpinned`).
    func moveSubagent(_ source: AgentActorTag, before target: AgentActorTag) async {
        let capturedSessionID = activeSessionID
        lastErrorMessage = nil
        let updated = PipelineSubagentGridOrderEngine.reorder(
            source: source,
            before: target,
            in: subagentGridSnapshot,
            catalogTags: availableSubagentTags
        )
        guard updated != subagentGridSnapshot else { return }
        await performIfSessionActive(
            capturedSessionID,
            operation: { try await self.port.saveSubagentGridSnapshot(capturedSessionID, updated) },
            onSuccess: { _ in self.subagentGridSnapshot = updated },
            onError: { self.lastErrorMessage = self.formatError($0) }
        )
    }

    /// Включает или отключает модель в цепочке когнитивного слота (включая честный `[]`).
    func toggleModelInSlot(
        slot: AgentModelModuleKind,
        modelID: UUID,
        catalogModels: [LLMModelDescriptor],
        engineeringMode: AgentEngineeringMode
    ) async {
        var chain = slotSummary(for: slot, models: catalogModels, engineeringMode: engineeringMode).resolvedModelIDs
        if let index = chain.firstIndex(of: modelID) {
            chain.remove(at: index)
        } else {
            chain.append(modelID)
        }
        await persistSlotChain(chain, slot: slot)
    }

    /// Меняет приоритет фолбэка модели в цепочке когнитивного слота.
    func moveModelInSlot(
        slot: AgentModelModuleKind,
        fromIndex: Int,
        toIndex: Int,
        catalogModels: [LLMModelDescriptor],
        engineeringMode: AgentEngineeringMode
    ) async {
        var chain = slotSummary(for: slot, models: catalogModels, engineeringMode: engineeringMode).resolvedModelIDs
        guard chain.indices.contains(fromIndex),
              chain.indices.contains(toIndex),
              fromIndex != toIndex else {
            return
        }
        let item = chain.remove(at: fromIndex)
        chain.insert(item, at: toIndex)
        await persistSlotChain(chain, slot: slot)
    }

    /// Сбрасывает локальное сессионное переопределение слота к глобальному профилю каталога.
    func resetSlotToCatalogDefault(slot: AgentModelModuleKind) async {
        let capturedSessionID = activeSessionID
        lastErrorMessage = nil
        await performIfSessionActive(
            capturedSessionID,
            operation: { try await self.port.resetSlotToCatalogDefault(capturedSessionID, .defaultRoot, slot) },
            onSuccess: { _ in
                var agentSlots = self.modelChainsByAgent[.defaultRoot] ?? [:]
                agentSlots.removeValue(forKey: slot)
                if agentSlots.isEmpty {
                    self.modelChainsByAgent.removeValue(forKey: .defaultRoot)
                } else {
                    self.modelChainsByAgent[.defaultRoot] = agentSlots
                }
                self.sessionOverriddenSlots.remove(slot)
            },
            onError: { self.lastErrorMessage = self.formatError($0) }
        )
    }

    /// Каскадно останавливает оркестратор `[MA]` и все работающие субагенты.
    func requestCascadeStop() async {
        let capturedSessionID = activeSessionID
        lastErrorMessage = nil
        await performIfSessionActive(
            capturedSessionID,
            operation: {
                try await self.port.stopMainAgentCascade(capturedSessionID)
                self.resetLiveActivity(for: capturedSessionID)
            },
            onSuccess: { _ in
                for (tag, state) in self.subagentLifecycleStates where state == .working {
                    self.subagentLifecycleStates[tag] = .stopped
                }
            },
            onError: { self.lastErrorMessage = self.formatError($0) }
        )
    }

    /// Регистрирует нанятого агента в дереве живого отряда сессии.
    func applyAgentSpawned(_ agent: AgentInstanceDescriptor, for sessionID: UUID? = nil) {
        if let sessionID, sessionID != activeSessionID {
            return
        }
        if agent.lifecycleState.isActiveInSession {
            pipelineState.hiredAgentsByID[agent.id] = agent
        } else {
            pipelineState.hiredAgentsByID.removeValue(forKey: agent.id)
        }
    }

    /// Удаляет уволенного агента из дерева живого отряда сессии.
    func applyAgentDismissed(_ agentID: AgentInstanceID, for sessionID: UUID? = nil) {
        if let sessionID, sessionID != activeSessionID {
            return
        }
        pipelineState.hiredAgentsByID.removeValue(forKey: agentID)
        if selectedAgentTag == agentID {
            selectAgent(.defaultRoot)
        }
    }

    /// Увольняет нанятого агента оптимистично с откатом при ошибке порта.
    func dismissAgent(_ agentID: AgentInstanceID) async {
        let capturedSessionID = activeSessionID
        let previousDescriptor = pipelineState.hiredAgentsByID[agentID]
        lastErrorMessage = nil
        pipelineState.hiredAgentsByID.removeValue(forKey: agentID)
        if selectedAgentTag == agentID {
            selectAgent(.defaultRoot)
        }

        await performIfSessionActive(
            capturedSessionID,
            operation: { try await self.port.dismissAgent(capturedSessionID, agentID) },
            onError: { error in
                if let previousDescriptor {
                    self.pipelineState.hiredAgentsByID[agentID] = previousDescriptor
                }
                self.lastErrorMessage = self.formatError(error)
            }
        )
    }

    /// Обновляет эфемерное состояние живой активности пульта Pipeline для указанной (или активной) сессии.
    func applyLiveActivity(_ state: PipelineLiveActivityState, for sessionID: UUID? = nil) {
        guard let targetSessionID = sessionID ?? activeSessionID else { return }
        liveActivityBySessionID[targetSessionID] = state
        trimExcessLiveActivityIfNeeded(preserving: targetSessionID)
    }

    /// Гарантированно сбрасывает живые индикаторы активности пульта в `.idle` для указанной (или активной) сессии.
    func resetLiveActivity(for sessionID: UUID? = nil) {
        guard let targetSessionID = sessionID ?? activeSessionID else { return }
        liveActivityBySessionID[targetSessionID] = .idle
        trimExcessLiveActivityIfNeeded(preserving: targetSessionID)
    }

    var liveActivity: PipelineLiveActivityState {
        liveActivity(for: activeSessionID)
    }

    func liveActivity(for sessionID: UUID?) -> PipelineLiveActivityState {
        guard let sessionID else { return .idle }
        return pipelineState.liveActivityBySessionID[sessionID] ?? .idle
    }

    func lifecycleState(for actorTag: AgentActorTag) -> SubagentLifecycleState {
        pipelineState.subagentLifecycleStates[actorTag] ?? .sleeping
    }

    func setSubagentOverride(_ state: SubagentLifecycleState, for actorTag: AgentActorTag) async {
        await runSessionPortAction(
            operation: { try await self.port.setSubagentOverride($0, actorTag, state) },
            onSuccess: { _ in self.applySubagentLifecycle(state, for: actorTag, resetMemory: state == .stopped) }
        )
    }

    func applySubagentLifecycle(
        _ state: SubagentLifecycleState,
        for actorTag: AgentActorTag,
        resetMemory: Bool = false
    ) {
        pipelineState.subagentLifecycleStates[actorTag] = state
        if resetMemory {
            pipelineState.subagentWorkingContexts.removeValue(forKey: actorTag)
            recomputeProjectedContextGraph()
        }
    }

    func applySubagentContext(
        _ context: SubagentWorkingContextSnapshot,
        for actorTag: AgentActorTag
    ) {
        pipelineState.subagentWorkingContexts[actorTag] = context
        recomputeProjectedContextGraph()
    }

    private func trimExcessLiveActivityIfNeeded(preserving pinnedSessionID: UUID) {
        let maxCachedLiveActivitySessions = PipelineLiveActivityTokens.maxCachedSessions
        guard liveActivityBySessionID.count > maxCachedLiveActivitySessions else { return }
        let idleCandidates = liveActivityBySessionID.compactMap { id, state -> UUID? in
            guard id != pinnedSessionID,
                  id != activeSessionID,
                  !state.isMainAgentWorking,
                  state.activeModuleByActor.isEmpty else {
                return nil
            }
            return id
        }
        var remainingToRemove = liveActivityBySessionID.count - maxCachedLiveActivitySessions
        for candidateID in idleCandidates where remainingToRemove > 0 {
            liveActivityBySessionID.removeValue(forKey: candidateID)
            remainingToRemove -= 1
        }
    }

    // MARK: - Приватные хелперы

    private func persistSlotChain(_ chain: [UUID], slot: AgentModelModuleKind) async {
        let capturedSessionID = activeSessionID
        lastErrorMessage = nil
        await performIfSessionActive(
            capturedSessionID,
            operation: { try await self.port.setSlotModelChain(capturedSessionID, .defaultRoot, slot, chain) },
            onSuccess: { _ in
                var agentSlots = self.modelChainsByAgent[.defaultRoot] ?? [:]
                agentSlots[slot] = chain
                self.modelChainsByAgent[.defaultRoot] = agentSlots
                self.sessionOverriddenSlots.insert(slot)
            },
            onError: { self.lastErrorMessage = self.formatError($0) }
        )
    }

    private func makeCatalogConfiguration(models: [LLMModelDescriptor]) -> LLMModelCatalogConfiguration {
        var rawChains: [String: [String: [UUID]]] = [:]
        for (tag, slots) in modelChainsByAgent {
            var slotMap: [String: [UUID]] = [:]
            for (slot, ids) in slots {
                slotMap[slot.rawValue] = ids
            }
            rawChains[tag.code] = slotMap
        }
        return LLMModelCatalogConfiguration(models: models, moduleChainsByAgent: rawChains)
    }
}
