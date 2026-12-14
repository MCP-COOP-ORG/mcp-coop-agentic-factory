// ABOUTME: PresentationState/OrchestrationStore+ContextGraph.swift
// ROLE: Расширение OrchestrationStore для управления проекцией Context Graph Mission Map, линзами, фильтрами, Local Focus и живым радаром.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine*; делегирует платформенные вызовы через OrchestrationActionPort.
// CONTEXT: Связывает чистый движок ContextGraphProjectionEngine с реактивным UI-слоем FeatureOrchestration и биндером событий.

package import Domain
package import Foundation

/// Кэшируемый срез харнеса и графа контекста, принадлежащий рабочей области (папке проекта).
struct WorkspaceHarnessGraphCacheEntry {
    var harnessCatalog: HarnessCatalogSnapshot?
    var contextGraph: ContextGraphSnapshot?
    var projectedContextGraph: ContextGraphProjectedScene
}

package extension OrchestrationStore {
    // MARK: - Проксируемые токены состояния карты контекста

    /// Монотонно растущий токен сброса локального состояния холста и камеры в `ContextGraphWidget`.
    internal(set) var contextGraphViewportResetToken: Int {
        get { contextGraphState.contextGraphViewportResetToken }
        set { contextGraphState.contextGraphViewportResetToken = newValue }
    }

    // MARK: - Кэшированный пересчёт проекции карты контекста

    /// Пересчитывает кэшированную детерминированную проекцию графа только при изменении входных данных.
    internal func recomputeProjectedContextGraph() {
        guard let snapshot = contextGraph, !snapshot.isEmpty else {
            if projectedContextGraph != .empty {
                projectedContextGraph = .empty
            }
            return
        }
        let next = ContextGraphProjectionEngine.project(
            snapshot: snapshot,
            lens: contextGraphLens,
            filter: contextGraphFilter,
            localFocus: contextGraphLocalFocus,
            liveActivity: contextGraphLiveActivity,
            subagentContexts: subagentWorkingContexts,
            roleSpecsByTag: roleSpecsByTag
        )
        if projectedContextGraph != next {
            projectedContextGraph = next
        }
    }

    // MARK: - Управление линзой, фильтрами и локальным фокусом

    /// Переключает активную визуальную линзу карты контекста.
    func setContextGraphLens(_ lens: ContextGraphLensMode) {
        guard contextGraphLens != lens else { return }
        contextGraphLens = lens
        recomputeProjectedContextGraph()
    }

    /// Применяет обновлённые критерии фильтрации узлов и скоупа субагентов.
    func updateContextGraphFilter(_ filter: ContextGraphFilterCriteria) {
        guard contextGraphFilter != filter else { return }
        contextGraphFilter = filter
        recomputeProjectedContextGraph()
    }

    /// Сбрасывает все фильтры карты контекста к значениям по умолчанию.
    func resetContextGraphFilters() {
        guard contextGraphFilter != .default else { return }
        contextGraphFilter = .default
        recomputeProjectedContextGraph()
    }

    /// Включает режим локального фокуса вокруг указанного узла на `1–2` хопа.
    func focusContextGraphLocally(
        on nodeID: String,
        hops: Int = ContextGraphTokens.defaultQueryDepth
    ) {
        let next = ContextGraphLocalFocus(centerNodeID: nodeID, hops: hops)
        guard contextGraphLocalFocus != next else { return }
        contextGraphLocalFocus = next
        recomputeProjectedContextGraph()
    }

    /// Выходит из режима локального фокуса, возвращая полный граф с текущими фильтрами.
    func exitContextGraphLocalFocus() {
        guard contextGraphLocalFocus != nil else { return }
        contextGraphLocalFocus = nil
        recomputeProjectedContextGraph()
    }

    /// Публикует команду масштабирования или подгонки камеры графа контекста с клавиатуры.
    func requestContextGraphCamera(_ kind: ContextGraphCameraShortcutKind) {
        let nextNonce = (contextGraphState.cameraShortcutCommand?.nonce ?? 0) &+ 1
        contextGraphState.cameraShortcutCommand = ContextGraphCameraShortcutCommand(
            nonce: nextNonce,
            kind: kind
        )
    }

    /// Атомарно сбрасывает линзу, фильтры, локальный фокус, состояние холста и запускает пересканирование графа.
    func resetAndRefreshContextGraph() async {
        contextGraphLens = .architecture
        contextGraphFilter = .default
        contextGraphLocalFocus = nil
        recomputeProjectedContextGraph()
        contextGraphViewportResetToken &+= 1
        await refreshContextGraph()
    }

    // MARK: - Интеграция с Obsidian и @-меншенами

    /// Открывает Markdown-файл узла в Obsidian (или в Finder при отсутствии Obsidian).
    func openContextNodeInObsidian(_ node: ContextGraphNodeDescriptor) {
        guard !node.canonicalFilePath.isEmpty else { return }
        port.openContextNodeInObsidian(node.canonicalFilePath)
    }

    /// Формирует дескриптор `@`-меншена для быстрой вставки узла графа в композер промпта.
    func makeAtMentionCandidate(for node: ContextGraphNodeDescriptor) -> AtMentionCandidateDescriptor {
        AtMentionCandidateDescriptor(
            id: "ctx:\(node.id)",
            category: .contextGraph,
            badge: .contextNode,
            insertionToken: node.fileStem,
            title: node.title,
            subtitle: node.relativeDisplayPath,
            target: .contextNode(nodeID: node.id, relativeFilePath: node.relativeDisplayPath),
            isPrioritySessionItem: false
        )
    }

    // MARK: - Живой радар обращений query_context

    /// Фиксирует живое обращение агента к узлу графа, запуская импульс и наращивая тепловой след сессии.
    func recordContextGraphNodeAccess(
        nodeID: String,
        actorTag: AgentActorTag,
        fromSourceNodeID: String? = nil
    ) {
        contextGraphLiveActivity.recordAccess(
            nodeID: nodeID,
            actorTag: actorTag,
            fromSourceNodeID: fromSourceNodeID
        )
        recomputeProjectedContextGraph()
    }

    /// Снимает активный импульс с узла по истечении таймера, сохраняя тепловой след за сессию.
    func clearActiveContextGraphPulse(nodeID: String) {
        contextGraphLiveActivity.clearActivePulse(nodeID: nodeID)
        recomputeProjectedContextGraph()
    }

    // MARK: - Двухуровневое LRU-кэширование и мгновенное переключение сессий (Frame 0)

    /// Синхронно переключает оркестрацию, харнес и граф контекста на целевую сессию/проект на Frame 0:
    /// сохраняет уходящую сессию в LRU, мгновенно восстанавливает кэш (Session/Workspace HIT) или очищает (MISS).
    func prepareForSessionSwitch(_ sessionID: UUID?, workspaceRootPath: String?) {
        saveCurrentStateToCaches()
        guard let sessionID else {
            harnessState.activeWorkspaceRootPath = nil
            clearActiveSession()
            return
        }
        guard activeSessionID != sessionID || harnessState.activeWorkspaceRootPath != workspaceRootPath else {
            return
        }
        resetTransientSessionSelections()
        resetTelemetrySelections(resetSessionCounters: true)
        activeSessionID = sessionID
        harnessState.activeWorkspaceRootPath = workspaceRootPath
        lastErrorMessage = nil

        if let cachedSession = harnessState.sessionSnapshotCache.get(sessionID) {
            harnessState.hasHydratedSessionSnapshot = true
            applyCachedOrchestration(cachedSession, workspaceRootPath: workspaceRootPath)
        } else if let rootPath = workspaceRootPath,
                  let cachedWorkspace = harnessState.workspaceCache.get(rootPath) {
            harnessState.hasHydratedSessionSnapshot = false
            applyOrchestrationSnapshot(.empty, cacheSnapshot: false)
            harnessState.harnessCatalog = cachedWorkspace.harnessCatalog
            contextGraphState.contextGraph = cachedWorkspace.contextGraph
            contextGraphState.projectedContextGraph = cachedWorkspace.projectedContextGraph
        } else {
            harnessState.hasHydratedSessionSnapshot = false
            applyOrchestrationSnapshot(.empty, cacheSnapshot: false)
        }
    }

    /// Возвращает кэшированный `ContextGraphSnapshot` рабочей области, если он ещё не помечен `dirty`.
    func cachedWorkspaceContextGraph(for workspaceRootPath: String?) -> ContextGraphSnapshot? {
        guard let workspaceRootPath,
              !harnessState.workspaceCache.isDirty(workspaceRootPath) else {
            return nil
        }
        return harnessState.workspaceCache.peek(workspaceRootPath)?.contextGraph
    }

    /// Помечает кэш рабочей области устаревшим (при правках файлов, MCP или смене доверия проекта).
    func invalidateWorkspaceCache(for workspaceRootPath: String?) {
        if let workspaceRootPath {
            harnessState.workspaceCache.markDirty(workspaceRootPath)
        } else {
            harnessState.workspaceCache.removeAll()
        }
    }

    /// Сохраняет текущий снимок оркестрации и графа в Session LRU и Workspace LRU.
    internal func cacheCurrentOrchestrationState() {
        if activeSessionID != nil {
            harnessState.hasHydratedSessionSnapshot = true
        }
        saveCurrentStateToCaches()
    }

    private func applyCachedOrchestration(
        _ snapshot: OrchestrationSnapshot,
        workspaceRootPath: String?
    ) {
        pipelineState.apply(snapshot: snapshot)
        harnessState.apply(snapshot: snapshot)
        contextGraphState.contextGraph = snapshot.contextGraph
        telemetryState.apply(snapshot: snapshot, selectedAgentTag: pipelineState.selectedAgentTag)
        if let rootPath = workspaceRootPath,
           let cachedWorkspace = harnessState.workspaceCache.get(rootPath),
           cachedWorkspace.contextGraph == snapshot.contextGraph {
            contextGraphState.projectedContextGraph = cachedWorkspace.projectedContextGraph
        } else {
            recomputeProjectedContextGraph()
        }
    }

    private func saveCurrentStateToCaches() {
        if let currentSessionID = activeSessionID, harnessState.hasHydratedSessionSnapshot {
            harnessState.sessionSnapshotCache.set(currentOrchestrationSnapshot(), for: currentSessionID)
        }
        if let rootPath = harnessState.activeWorkspaceRootPath,
           harnessState.harnessCatalog != nil || contextGraphState.contextGraph != nil {
            harnessState.workspaceCache.set(
                WorkspaceHarnessGraphCacheEntry(
                    harnessCatalog: harnessState.harnessCatalog,
                    contextGraph: contextGraphState.contextGraph,
                    projectedContextGraph: contextGraphState.projectedContextGraph
                ),
                for: rootPath
            )
        }
    }

    private func currentOrchestrationSnapshot() -> OrchestrationSnapshot {
        OrchestrationSnapshot(
            activeAgentManifest: pipelineState.activeAgentManifest,
            agentCatalog: pipelineState.agentCatalog,
            modelChainsByAgent: pipelineState.modelChainsByAgent,
            subagentLifecycleStates: pipelineState.subagentLifecycleStates,
            subagentWorkingContexts: pipelineState.subagentWorkingContexts,
            harnessCatalog: harnessState.harnessCatalog,
            disabledHarnessIDs: harnessState.disabledHarnessIDs,
            disabledHarnessIDsByAgent: harnessState.disabledHarnessIDsByAgent,
            roleDefaultDisabledHarnessIDsByAgent: harnessState.roleDefaultDisabledHarnessIDsByAgent,
            contextGraph: contextGraphState.contextGraph,
            mcpSnapshotsByServerID: harnessState.mcpSnapshotsByServerID,
            harnessRibbonSnapshotsByKind: harnessState.harnessRibbonSnapshotsByKind,
            mcpRibbonSnapshot: harnessState.mcpRibbonSnapshot,
            mcpConnectorPresets: harnessState.mcpConnectorPresets,
            configuredMCPSecretKeysByServerID: harnessState.configuredMCPSecretKeysByServerID,
            sessionTelemetry: telemetryState.sessionTelemetry,
            telemetryByAgent: telemetryState.telemetryByAgent,
            rateLimitsByModelKey: telemetryState.modelRateLimitsByKey,
            subagentGridSnapshot: pipelineState.subagentGridSnapshot,
            sessionOverriddenSlots: pipelineState.sessionOverriddenSlots,
            roleSpecsByTag: pipelineState.roleSpecsByTag,
            hiredAgents: Array(pipelineState.hiredAgentsByID.values)
        )
    }
}
